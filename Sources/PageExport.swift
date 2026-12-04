import Foundation

enum PageOperation: String, CaseIterable, Identifiable {
    case adjust = "调整页面"
    case extract = "提取页面"
    var id: Self { self }
    var suffix: String { self == .adjust ? "_cropped" : "_pages" }
}

enum ExportScope: String, CaseIterable, Identifiable {
    case all = "所有页"
    case current = "当前页"
    case range = "指定页"
    case odd = "奇数页"
    case even = "偶数页"
    var id: Self { self }

    func indices(total: Int, current: Int, range: String) throws -> IndexSet {
        guard total > 0 else { throw PDFParseError.unsupported("文档没有可处理的页面") }
        switch self {
        case .all: return IndexSet(integersIn: 0..<total)
        case .current:
            guard (0..<total).contains(current) else { throw PDFParseError.unsupported("当前页已超出文档范围") }
            return IndexSet(integer: current)
        case .odd, .even:
            let start = self == .odd ? 0 : 1
            guard start < total else { throw PDFParseError.unsupported("文档中没有偶数页") }
            return IndexSet(stride(from: start, to: total, by: 2))
        case .range:
            let invalid = PDFParseError.unsupported("请输入 1 至 \(total) 的有效页码，例如 1-3,7")
            let groups = range.components(separatedBy: CharacterSet(charactersIn: ",，、"))
            var result = IndexSet()
            for group in groups {
                let parts = group.split(whereSeparator: { $0.isWhitespace })
                guard !parts.isEmpty else { throw invalid }
                for part in parts {
                    let ends = part.components(separatedBy: CharacterSet(charactersIn: "-~"))
                    guard ends.count <= 2, let first = Int(ends[0]), let last = Int(ends.last!),
                          (1...total).contains(first), (1...total).contains(last) else { throw invalid }
                    result.insert(integersIn: (min(first, last)-1)..<max(first, last))
                }
            }
            return result
        }
    }
}

struct PageExport {
    var operation: PageOperation = .adjust
    var indices: IndexSet
    var margins = CropSpec()
    var paper: TargetSize?

    /// Write to a private sibling first. Only a complete file becomes visible at the destination.
    @discardableResult
    func write(from source: URL, to destination: URL, replace: Bool = false) throws -> Int {
        let fm = FileManager.default
        let src = source.resolvingSymlinksInPath().standardizedFileURL
        let dst = destination.resolvingSymlinksInPath().standardizedFileURL
        var sourceInfo = stat()
        var outputInfo = stat()
        let sameFile = stat(src.path, &sourceInfo) == 0 && stat(dst.path, &outputInfo) == 0 &&
            sourceInfo.st_dev == outputInfo.st_dev && sourceInfo.st_ino == outputInfo.st_ino
        if src == dst || sameFile {
            throw PDFParseError.unsupported("输出必须另存为副本，请选择不同的文件名")
        }
        let folder = destination.deletingLastPathComponent()
        let staging = folder.appendingPathComponent(".padpdf-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: staging) }
        let temporary = staging.appendingPathComponent("output.pdf")
        let changed: Int
        switch operation {
        case .adjust:
            try PDFWriter.cloneOrCopy(src: source, dst: temporary)
            if let paper {
                try PDFWriter.unifySizes(at: temporary, target: paper, indices: indices)
            }
            let specs = Dictionary(uniqueKeysWithValues: indices.map { ($0, margins) })
            let count = try PDFWriter.applyMargins(at: temporary, specs: specs)
            changed = paper == nil ? count : indices.count
        case .extract:
            try PDFExtractor.write(from: source, to: temporary, indices: indices)
            changed = indices.count
        }
        let result = replace ? rename(temporary.path, destination.path)
                             : renamex_np(temporary.path, destination.path, UInt32(RENAME_EXCL))
        guard result == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        return changed
    }
}
