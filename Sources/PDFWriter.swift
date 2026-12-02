import Foundation


enum PDFWriter {
    /// 纯追加写入：先把源文件复制/克隆到目标位置，再在副本末尾追加改动过的页面字典和新 xref。
    /// 全程用 FileHandle 流式写入，常驻内存与文件大小无关。
    @discardableResult
    static func writeIncremental(src: URL, dst: URL,
                                 specs: [Int: CropSpec]) throws -> Int {
        let data = try Data(contentsOf: src, options: .mappedIfSafe)
        let pdf = try PDFFile(data: data)
        let pageNumbers = try pdf.pageNumbers()

        // 加密文档：内容流是密文，但我们只追加页面字典，理论可行；
        // 然而 /Encrypt 的对象编号语义要求追加时重写加密字典，风险过大——直接拒绝。
        if pdf.isEncrypted() {
            throw PDFWriteError.encrypted
        }

        var jobs: [(num: Int, spec: CropSpec)] = []
        for (idx, num) in pageNumbers.enumerated() {
            if let s = specs[idx], !s.isIdentity { jobs.append((num, s)) }
        }

        if FileManager.default.fileExists(atPath: dst.path) {
            try FileManager.default.removeItem(at: dst)
        }
        try cloneOrCopy(src: src, dst: dst)
        guard !jobs.isEmpty else { return 0 }

        let handle = try FileHandle(forWritingTo: dst)
        defer { try? handle.close() }
        var offset = UInt64(try handle.seekToEnd())
        if let last = data.last, last != 0x0A && last != 0x0D {
            try handle.write(contentsOf: Data([0x0A]))
            offset += 1
        }

        var lastSkipped: Int? = nil
        var offsets: [Int: Int] = [:]
        for job in jobs {
            var dict = try pdf.dictionary(job.num)
            let media = try pdf.inheritedBox(job.num, key: "MediaBox") ?? [0, 0, 612, 792]
            let crop = try pdf.inheritedBox(job.num, key: "CropBox") ?? media

            let rotate = try pdf.pageRotation(job.num)
            let vis = PageRotation.toPDFSpace(job.spec, rotate: rotate)
            let x0 = crop[0] - vis.left
            let y0 = crop[1] - vis.bottom
            let x1 = crop[2] + vis.right
            let y1 = crop[3] + vis.top
            guard x1 - x0 > 1, y1 - y0 > 1 else {
                lastSkipped = job.num
                continue
            }

            // CropBox 不能超出 MediaBox；外扩时 MediaBox 跟着长大
            let nx0 = min(x0, media[0]), ny0 = min(y0, media[1])
            let nx1 = max(x1, media[2]), ny1 = max(y1, media[3])

            dict["MediaBox"] = .arr([.real(nx0), .real(ny0), .real(nx1), .real(ny1)])
            dict["CropBox"] = .arr([.real(x0), .real(y0), .real(x1), .real(y1)])

            var payload: [UInt8] = []
            payload.append(contentsOf: Array("\(job.num) 0 obj\n".utf8))
            payload.append(contentsOf: pdfSerialize(.dict(dict)))
            payload.append(contentsOf: Array("\nendobj\n".utf8))

            offsets[job.num] = Int(offset)
            try handle.write(contentsOf: Data(payload))
            offset += UInt64(payload.count)
        }

        guard !offsets.isEmpty else { return 0 }

        let xrefPos = offset
        var tail: [UInt8] = []
        tail.append(contentsOf: Array("xref\n".utf8))
        let nums = offsets.keys.sorted()
        var i = 0
        while i < nums.count {
            var j = i
            while j + 1 < nums.count && nums[j + 1] == nums[j] + 1 { j += 1 }
            tail.append(contentsOf: Array("\(nums[i]) \(j - i + 1)\n".utf8))
            for k in i...j {
                tail.append(contentsOf: Array(String(format: "%010d 00000 n \n", offsets[nums[k]]!).utf8))
            }
            i = j + 1
        }

        var trailer: [String: PDFObj] = [:]
        let maxObj = max(nums.max() ?? 0, pdf.xref.keys.max() ?? 0)
        trailer["Size"] = .int(maxObj + 1)
        if let root = pdf.trailer["Root"] { trailer["Root"] = root }
        if let info = pdf.trailer["Info"] { trailer["Info"] = info }
        if let id = pdf.trailer["ID"] { trailer["ID"] = id }
        trailer["Prev"] = .int(pdf.startxref)

        tail.append(contentsOf: Array("trailer\n".utf8))
        tail.append(contentsOf: pdfSerialize(.dict(trailer)))
        tail.append(contentsOf: Array("\nstartxref\n\(xrefPos)\n%%EOF\n".utf8))
        try handle.write(contentsOf: Data(tail))
        return offsets.count
    }

    /// APFS 克隆优先（瞬间、不占额外空间），失败退回复制
    static func cloneOrCopy(src: URL, dst: URL) throws {
        let rc = src.path.withCString { s in
            dst.path.withCString { d in clonefile(s, d, 0) }
        }
        if rc != 0 {
            try FileManager.default.copyItem(at: src, to: dst)
        }
    }
}
