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

        // 组装区间：改动对象用新偏移，其余沿用原 xref 的条目。
        //
        // 关于“洞”：传统 xref 段由若干子段组成，每个子段头写着「起始号 + 条数」。
        // 编号不连续的地方会被下面的分组逻辑切成两个独立子段，所以中间跳过某个号
        // 是合法写法，读取器会沿 /Prev 到旧表里找它。
        // 因此压缩对象（只在 xref 流里有条目）必须跳过，绝不能在这里写 free——
        // 写 free 会在新版本里把它声明成「已删除」，等于把页面树里的对象抹掉，
        // 正是 HANDOFF 5.4 踩过的坑。
        var entries: [(Int, String)] = []
        for n in first...last {
            if let off = offsets[n] {
                entries.append((n, String(format: "%010d 00000 n \n", off)))
            } else if let old = pdf.xref[n] {
                switch old {
                case .inUse(let off, let gen):
                    entries.append((n, String(format: "%010d %05d n \n", off, gen)))
                case .compressed:
                    // 对象流里的对象：传统 xref 段无法表达压缩条目。
                    // 跳过它，编号断点会被切成新的子段，旧条目由 /Prev 继续生效。
                    continue
                case .free:
                    entries.append((n, "0000000000 65535 f \n"))
                }
            } else {
                // 旧 xref 里根本没有这个号（有些 PDF 的编号有空洞）。
                // 同样跳过即可：子段会在断点处分开，文件仍然合法。
                continue
            }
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
