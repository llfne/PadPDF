import Foundation

/// Build a standalone page tree. Copy the selected pages' drawing instructions and
/// their resources verbatim, including embedded font programs and ToUnicode maps.
final class PDFExtractor {
    private let pdf: PDFFile
    private var numbers: [Int: Int] = [:]
    private var pending: [Int] = []
    private let firstResource: Int
    private let pageTreeObjects: Set<Int>

    private init(pdf: PDFFile, pages: [Int], selected: [Int]) throws {
        self.pdf = pdf
        firstResource = 3 + selected.count
        var tree = Set(pages)
        for page in pages {
            var parent = try pdf.dictionary(page)["Parent"]?.asRef
            while let number = parent, tree.insert(number).inserted {
                parent = try pdf.dictionary(number)["Parent"]?.asRef
            }
        }
        if let root = pdf.trailer["Root"]?.asRef { tree.insert(root) }
        pageTreeObjects = tree
        for (index, page) in selected.enumerated() { numbers[page] = 3 + index }
    }

    static func write(from source: URL, to output: URL, indices: IndexSet) throws {
        let pdf = try PDFFile(data: Data(contentsOf: source, options: .mappedIfSafe))
        if pdf.isEncrypted() { throw PDFWriteError.encrypted }
        let pages = try pdf.pageNumbers()
        guard let last = indices.last, last < pages.count else {
            throw PDFParseError.unsupported("所选页码超出文档范围")
        }
        let selected = indices.map { pages[$0] }
        let writer = try PDFExtractor(pdf: pdf, pages: pages, selected: selected)
        try writer.write(selected, to: output)
    }

    private func remap(_ value: PDFObj) -> PDFObj {
        switch value {
        case .ref(let old, _):
            if let assigned = numbers[old] { return .ref(assigned) }
            if pageTreeObjects.contains(old) { return .null }
            let assigned = firstResource + pending.count
            numbers[old] = assigned
            pending.append(old)
            return .ref(assigned)
        case .arr(let items): return .arr(items.map(remap))
        case .dict(let dict): return .dict(dict.mapValues(remap))
        default: return value
        }
    }

    private func pageDictionary(_ number: Int) throws -> [String: PDFObj] {
        let original = try pdf.dictionary(number)
        let keys = ["Contents", "Resources", "MediaBox", "CropBox", "Rotate",
                    "TrimBox", "BleedBox", "ArtBox", "UserUnit", "Group"]
        var page = original.filter { keys.contains($0.key) }
        var parent = original["Parent"]?.asRef
        var seen = Set<Int>()
        while let n = parent, seen.insert(n).inserted {
            let ancestor = try pdf.dictionary(n)
            for key in ["Resources", "MediaBox", "CropBox", "Rotate"] where page[key] == nil {
                page[key] = ancestor[key]
            }
            parent = ancestor["Parent"]?.asRef
        }
        page = page.mapValues(remap)
        page["Type"] = .name("Page")
        page["Parent"] = .ref(2)
        return page
    }

    private func write(_ pages: [Int], to output: URL) throws {
        try Data("%PDF-1.7\n".utf8).write(to: output)
        let file = try FileHandle(forWritingTo: output)
        defer { try? file.close() }
        try file.seekToEnd()
        var offsets = [UInt64]()
        func object(_ value: PDFObj, stream: [UInt8]? = nil) throws {
            offsets.append(try file.offset())
            try file.write(contentsOf: Data("\(offsets.count) 0 obj\n".utf8))
            try file.write(contentsOf: Data(pdfSerialize(value)))
            if let stream {
                try file.write(contentsOf: Data("\nstream\n".utf8))
                try file.write(contentsOf: Data(stream))
                try file.write(contentsOf: Data("\nendstream".utf8))
            }
            try file.write(contentsOf: Data("\nendobj\n".utf8))
        }
        var catalog: [String: PDFObj] = ["Type": .name("Catalog"), "Pages": .ref(2)]
        if let root = pdf.trailer["Root"]?.asRef {
            let original = try pdf.dictionary(root)
            for key in ["Version", "OCProperties", "OutputIntents"] {
                catalog[key] = original[key].map(remap)
            }
        }
        try object(.dict(catalog))
        try object(.dict(["Type": .name("Pages"), "Count": .int(pages.count),
                          "Kids": .arr(pages.indices.map { .ref(3 + $0) })]))
        for page in pages { try object(.dict(pageDictionary(page))) }

        var index = 0
        while index < pending.count {
            let number = pending[index]
            if let stream = try pdf.stream(of: number) {
                var dict = stream.dict
                dict["Length"] = .int(stream.raw.count)
                try object(remap(.dict(dict)), stream: stream.raw)
            } else {
                try object(remap(pdf.object(number)))
            }
            index += 1
        }
        let xref = try file.offset()
        guard xref <= 9_999_999_999 else { throw PDFParseError.unsupported("提取的文件超过 PDF 偏移上限") }
        var tail = "xref\n0 \(offsets.count + 1)\n0000000000 65535 f \n"
        for offset in offsets { tail += String(format: "%010llu 00000 n \n", offset) }
        tail += "trailer\n<< /Root 1 0 R /Size \(offsets.count + 1) >>\nstartxref\n\(xref)\n%%EOF\n"
        try file.write(contentsOf: Data(tail.utf8))
    }
}
