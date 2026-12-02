import Foundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers
import PDFKit

/// 导出进度，供批量面板显示
struct ExportProgress: Equatable {
    var done = 0
    var total = 0
    var currentName = ""
    var finished = false
    var succeeded: [String] = []
    var failed: [String] = []
    var outputDir: URL?

    var fraction: Double {
        total > 0 ? Double(done) / Double(total) : 0
    }
}

@MainActor
final class DocumentStore: ObservableObject {
    static weak var shared: DocumentStore?

    @Published var docs: [PDFDoc] = []
    @Published var selection: UUID?
    @Published var status: String = ""
    @Published var statusIsError = false
    @Published var isBusy = false
    @Published var progress: ExportProgress?
    @Published var showBatchSheet = false

    @Published var scope: ExportScope = .all
    @Published var pageRange: String = ""
    @Published var unifyEnabled = false
    @Published var unifySizeIndex = 0
    @Published var suffix = "_cropped"
    /// 批量导出时是否统一用当前文件的边距（相对修改模式）
    @Published var syncMarginsFromCurrent = true
    @Published var outputFolder: URL = DocumentStore.exportFolder()

    init() { DocumentStore.shared = self }

    var current: PDFDoc? {
        guard let id = selection else { return docs.first }
        return docs.first { $0.id == id } ?? docs.first
    }

    var selectedDocs: [PDFDoc] { docs.filter { $0.selected && !$0.isLocked } }

    static let presets: [(String, Double, Double)] = [
        ("A4", 210, 297), ("A3", 297, 420), ("A5", 148, 210),
        ("B5", 176, 250), ("Letter", 215.9, 279.4),
    ]

    // MARK: 打开

    func presentOpenPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [UTType.pdf]
        panel.message = "选择 PDF 文件"
        if panel.runModal() == .OK { add(urls: panel.urls) }
    }

    func add(urls: [URL]) {
        var added = 0
        var locked: [String] = []
        for url in urls where url.pathExtension.lowercased() == "pdf" {
            if docs.contains(where: { $0.url == url }) { continue }
            if let doc = PDFDoc(url: url) {
                if doc.isLocked { locked.append(doc.name); continue }
                docs.append(doc)
                added += 1
            }
        }
        if selection == nil, let first = docs.first { selection = first.id }
        if !locked.isEmpty {
            setStatus("\(locked.joined(separator: "、")) 有密码保护，已跳过", error: true)
        } else if added > 0 {
            setStatus(added == 1 ? "已载入 1 个文件"
                                 : "已载入 \(added) 个文件，共 \(docs.count) 个")
        } else if !urls.isEmpty {
            setStatus("无法打开所选文件", error: true)
        }
    }

    func remove(_ doc: PDFDoc) {
        docs.removeAll { $0.id == doc.id }
        if selection == doc.id { selection = docs.first?.id }
    }

    func removeSelected() {
        let ids = Set(selectedDocs.map { $0.id })
        docs.removeAll { ids.contains($0.id) }
        if let sel = selection, ids.contains(sel) { selection = docs.first?.id }
    }

    func selectAll(_ value: Bool) {
        for d in docs { d.selected = value }
    }

    func setStatus(_ text: String, error: Bool = false) {
        status = text
        statusIsError = error
    }

    // MARK: 页范围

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

    // MARK: 导出

    nonisolated static func exportFolder() -> URL {
        let base = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return base.appendingPathComponent("PadPDF", isDirectory: true)
    }

    nonisolated static func uniqueURL(in dir: URL, base: String, suffix: String) -> URL {
        var candidate = dir.appendingPathComponent(base + suffix + ".pdf")
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent(base + suffix + "-\(n).pdf")
            n += 1
        }
        return candidate
    }

    func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = "选择输出文件夹"
        panel.directoryURL = outputFolder
        if panel.runModal() == .OK, let url = panel.url { outputFolder = url }
    }

    func revealOutputFolder() {
        let dir = progress?.outputDir ?? outputFolder
        if FileManager.default.fileExists(atPath: dir.path) {
            NSWorkspace.shared.activateFileViewerSelecting([dir])
        }
    }

    func applyMarginsToAll() {
        guard let cur = current else { return }
        for d in docs where d.id != cur.id && d.selected { d.spec = cur.spec }
        setStatus("已把当前边距套用到其他选中文件")
    }

    func exportCurrent() {
        guard let doc = current else { setStatus("没有可导出的文件", error: true); return }
        startExport(docs: [doc])
    }

    func exportSelected() {
        let targets = selectedDocs
        guard !targets.isEmpty else {
            setStatus("没有选中任何文件", error: true)
            return
        }
        startExport(docs: targets)
    }

    private func startExport(docs targets: [PDFDoc]) {
        guard !isBusy else { return }
        isBusy = true

        let folder = outputFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let scope = self.scope
        let range = self.pageRange
        let unify = unifyEnabled
        let preset = Self.presets[min(unifySizeIndex, Self.presets.count - 1)]
        let sfx = suffix
        // 以「当前文件」为基准：批量导出时，所有选中文件都用当前文件的边距
        let reference = current?.spec ?? CropSpec()
        let useReference = syncMarginsFromCurrent
        let jobs = targets.map { ($0.url, useReference ? reference : $0.spec, $0.pageCount) }

        progress = ExportProgress(done: 0, total: jobs.count,
                                  currentName: jobs.first.map { $0.0.lastPathComponent } ?? "",
                                  outputDir: folder)

        Task.detached(priority: .userInitiated) {
            var ok: [String] = []
            var bad: [String] = []

            for (idx, job) in jobs.enumerated() {
                let (url, spec, count) = job
                let base = url.deletingPathExtension().lastPathComponent
                let dst = Self.uniqueURL(in: folder, base: base, suffix: sfx)

                await MainActor.run {
                    self.progress?.currentName = url.lastPathComponent
                    self.progress?.done = idx
                }

                do {
                    try Self.cloneOrCopy(src: url, dst: dst)

                    var indices: [Int]
                    switch scope {
                    case .all: indices = Array(0..<count)
                    case .current: indices = [0]
                    case .range: indices = Self.parseRange(range, total: count)
                    }
                    if indices.isEmpty { indices = Array(0..<count) }

                    if unify {
                        let target = TargetSize(width: preset.1 / 25.4 * 72,
                                                height: preset.2 / 25.4 * 72)
                        try PDFWriter.unifySizes(src: dst, dst: dst, target: target, inPlace: true)
                    }

                    if !spec.isIdentity {
                        var perPage: [Int: CropSpec] = [:]
                        for i in indices { perPage[i] = spec }
                        try PDFWriter.applyMargins(src: dst, dst: dst, specs: perPage)
                    }
                    ok.append(dst.lastPathComponent)
                } catch {
                    try? FileManager.default.removeItem(at: dst)
                    bad.append("\(url.lastPathComponent)：\(error.localizedDescription)")
                }
            }

            let succeeded = ok
            let failed = bad
            await MainActor.run {
                self.isBusy = false
                self.progress?.done = jobs.count
                self.progress?.finished = true
                self.progress?.succeeded = succeeded
                self.progress?.failed = failed
                for d in targets { d.applied = true }
                if failed.isEmpty {
                    self.setStatus("已导出 \(succeeded.count) 个文件")
                } else {
                    self.setStatus("\(succeeded.count) 个成功，\(failed.count) 个失败", error: true)
                }
            }
        }
    }

    nonisolated static func cloneOrCopy(src: URL, dst: URL) throws {
        if FileManager.default.fileExists(atPath: dst.path) {
            try FileManager.default.removeItem(at: dst)
        }
        try PDFWriter.cloneOrCopy(src: src, dst: dst)
    }
}

enum ExportScope: String, CaseIterable, Identifiable {
    case all = "所有页"
    case current = "当前页"
    case range = "指定页"
    var id: String { rawValue }
}
