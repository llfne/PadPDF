import Foundation

extension PDFWriter {
    static func generation(of number: Int, in pdf: PDFFile) -> Int {
        if case .inUse(_, let generation) = pdf.xref[number] { return generation }
        return 0
    }

    /// 写 xref：未改动的对象必须沿用原文件的条目（不能标 free），
    /// 否则会把页面树里的对象“删掉”。
    static func writeTail(pdf: PDFFile, offsets: [Int: Int],
                          at pos: UInt64, handle: FileHandle) throws {
        var tail: [UInt8] = []
        tail.append(contentsOf: Array("xref\n".utf8))

        // Only revised objects need entries; readers obtain all others via /Prev.
        let entries = try offsets.sorted { $0.key < $1.key }.map { number, offset in
            guard offset <= 9_999_999_999 else {
                throw PDFParseError.unsupported("文件超过传统交叉引用表的偏移上限")
            }
            let entry = String(format: "%010lld %05d n \n", Int64(offset), generation(of: number, in: pdf))
            return (number, entry)
        }
        // 把连续编号合并成子段
        var i = 0
        while i < entries.count {
            var j = i
            while j + 1 < entries.count && entries[j + 1].0 == entries[j].0 + 1 { j += 1 }
            tail.append(contentsOf: Array("\(entries[i].0) \(j - i + 1)\n".utf8))
            for k in i...j {
                tail.append(contentsOf: Array(entries[k].1.utf8))
            }
            i = j + 1
        }

        var trailer: [String: PDFObj] = [:]
        let maxNum = entries.last?.0 ?? 0
        let oldSize = pdf.trailer["Size"]?.asInt ?? 0
        trailer["Size"] = .int(max(maxNum + 1, oldSize))
        if let root = pdf.trailer["Root"] { trailer["Root"] = root }
        if let info = pdf.trailer["Info"] { trailer["Info"] = info }
        if let id = pdf.trailer["ID"] { trailer["ID"] = id }
        trailer["Prev"] = .int(pdf.startxref)

        tail.append(contentsOf: Array("trailer\n".utf8))
        tail.append(contentsOf: pdfSerialize(.dict(trailer)))
        tail.append(contentsOf: Array("\nstartxref\n\(pos)\n%%EOF\n".utf8))
        try handle.write(contentsOf: Data(tail))
    }
}
