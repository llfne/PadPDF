import SwiftUI
import PDFKit
import UniformTypeIdentifiers

/// iOS 端的文档队列。
/// 与 macOS 的 DocumentStore 不同：这里管理的是 App 自己 Documents 目录里的文件
/// （C1 方案），所以没有 NSOpenPanel、也没有「输出到任意文件夹」的概念。
@MainActor
final class IOSDocumentStore: ObservableObject {
    @Published var docs: [PDFDoc] = []
    @Published var status = ""
    @Published var statusIsError = false
    @Published var isBusy = false

    /// App 的 Documents 目录。开启 UIFileSharingEnabled 后会出现在「文件」App 里。
    static var documentsFolder: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    init() {
        reload()
    }

    // MARK: 载入

    func reload() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(
            at: Self.documentsFolder,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles])) ?? []

        let loaded = urls
            .filter { $0.pathExtension.lowercased() == "pdf" }
            .sorted { $0.lastModified > $1.lastModified }
            .compactMap { PDFDoc(url: $0) }

        var locked: [String] = []
        docs = loaded.filter { doc in
            if doc.isLocked { locked.append(doc.name); return false }
            return true
        }
        if !locked.isEmpty {
            setStatus("\(locked.joined(separator: "、")) 有密码保护，已跳过", error: true)
        }
    }

    /// fileImporter / onOpenURL 拿到的是沙箱外的 URL，
    /// 必须在读取前申请安全作用域权限，并且每个文件单独申请。
    func importFiles(_ urls: [URL]) {
        var copied = 0
        var failed = 0
        for url in urls where url.pathExtension.lowercased() == "pdf" {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            let dst = Self.uniqueURL(in: Self.documentsFolder,
                                     base: url.deletingPathExtension().lastPathComponent)
            do {
                // 已经在自己的 Documents 里就跳过复制
                if url.deletingLastPathComponent().standardizedFileURL == Self.documentsFolder.standardizedFileURL {
                    continue
                }
                try FileManager.default.copyItem(at: url, to: dst)
                copied += 1
            } catch {
                failed += 1
            }
        }
        reload()
        if copied > 0 { setStatus("已导入 \(copied) 个文件") }
        if failed > 0 { setStatus("有 \(failed) 个文件导入失败", error: true) }
    }

    func open(_ url: URL) {
        if url.deletingLastPathComponent().standardizedFileURL == Self.documentsFolder.standardizedFileURL {
            reload()
        } else {
            importFiles([url])
        }
    }

    func remove(at offsets: IndexSet) {
        for i in offsets {
            let doc = docs[i]
            try? FileManager.default.removeItem(at: doc.url)
        }
        docs.remove(atOffsets: offsets)
    }

    func setStatus(_ text: String, error: Bool = false) {
        status = text
        statusIsError = error
    }

    // MARK: 导出

    nonisolated static func cloneOrCopy(src: URL, dst: URL) throws {
        if FileManager.default.fileExists(atPath: dst.path) {
            try FileManager.default.removeItem(at: dst)
        }
        try PDFWriter.cloneOrCopy(src: src, dst: dst)
    }

    /// 在指定目录里找一个不冲突的文件名（后台线程可用，不依赖 MainActor）
    nonisolated static func uniqueURL(in folder: URL, base: String, suffix: String = "") -> URL {
        var candidate = folder.appendingPathComponent(base + suffix + ".pdf")
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base)\(suffix)-\(n).pdf")
            n += 1
        }
        return candidate
    }

    static let presets: [(String, Double, Double)] = [
        ("A4", 210, 297), ("A3", 297, 420), ("A5", 148, 210),
        ("B5", 176, 250), ("Letter", 215.9, 279.4),
    ]

    nonisolated static func parseRange(_ spec: String, total: Int) -> [Int] {
        let trimmed = spec.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return Array(0..<total) }
        var out = Set<Int>()
        for part in trimmed.split(whereSeparator: { $0 == "," || $0 == "，" || $0 == "、" || $0 == " " }) {
            let p = part.trimmingCharacters(in: .whitespaces)
            if p.contains("-") || p.contains("~") {
                let sep: Character = p.contains("-") ? "-" : "~"
                let bits = p.split(separator: sep, maxSplits: 1)
                if bits.count == 2, let a = Int(bits[0]), let b = Int(bits[1]) {
                    for v in min(a, b)...max(a, b) where v >= 1 && v <= total {
                        out.insert(v - 1)
                    }
                }
            } else if let v = Int(p), v >= 1, v <= total {
                out.insert(v - 1)
            }
        }
        return out.sorted()
    }
}

enum ExportScope: String, CaseIterable, Identifiable {
    case all = "所有页"
    case current = "当前页"
    case range = "指定页"
    var id: String { rawValue }
}

extension URL {
    var lastModified: Date {
        (try? resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }
}
