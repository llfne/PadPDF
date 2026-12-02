import Foundation

extension PDFWriter {
    /// 写 xref：未改动的对象必须沿用原文件的条目（不能标 free），
    /// 否则会把页面树里的对象“删掉”。
    static func writeTail(pdf: PDFFile, offsets: [Int: Int],
                          at pos: UInt64, handle: FileHandle) throws {
        var tail: [UInt8] = []
        tail.append(contentsOf: Array("xref\n".utf8))

        let nums = offsets.keys.sorted()
        guard let first = nums.first, let last = nums.last else { return }

        // 组装区间：改动对象用新偏移，其余沿用原 xref 的条目
        var entries: [(Int, String)] = []
        for n in first...last {
            if let off = offsets[n] {
                entries.append((n, String(format: "%010d 00000 n \n", off)))
            } else if let old = pdf.xref[n] {
                switch old {
                case .inUse(let off, let gen):
                    entries.append((n, String(format: "%010d %05d n \n", off, gen)))
                case .compressed:
                    // 只存在于对象流里的对象，本 xref 段里不能声明为 free；
                    // 用一个指向对象流的合法写法做不到（那是 xref 流的语义），
                    // 因此直接把该号留给旧 xref：这里写 free 会破坏它，
                    // 所以跳过，让读取器继续沿用旧表。
                    continue
                case .free:
                    entries.append((n, "0000000000 65535 f \n"))
                }
            }
            // 旧表里没有这个号：说明是新增对象（如统一尺寸时的内容流）
            // 这类对象一定在 offsets 里，不会走到这里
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
        let maxNum = max(entries.map { $0.0 }.max() ?? 0, offsets.keys.max() ?? 0)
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
