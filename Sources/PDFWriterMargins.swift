import Foundation

extension PDFWriter {
    /// 在已有文件上就地施加边距（不重新克隆、不重写内容流）。
    /// 规则：CropBox = 原 CropBox ± 边距；MediaBox 至少要包住 CropBox。
    @discardableResult
    static func applyMargins(at dst: URL,
                             specs: [Int: CropSpec]) throws -> Int {
        let data = try Data(contentsOf: dst, options: .mappedIfSafe)
        let pdf = try PDFFile(data: data)
        if pdf.isEncrypted() { throw PDFWriteError.encrypted }
        let pageNumbers = try pdf.pageNumbers()

        guard !specs.isEmpty, specs.keys.allSatisfy(pageNumbers.indices.contains) else {
            throw PDFParseError.unsupported("选定的页码已超出文档范围")
        }
        var jobs: [(num: Int, spec: CropSpec)] = []
        for (idx, num) in pageNumbers.enumerated() {
            if let s = specs[idx], !s.isIdentity { jobs.append((num, s)) }
        }
        guard !jobs.isEmpty else { return 0 }

        let handle = try FileHandle(forWritingTo: dst)
        defer { try? handle.close() }
        var offset = UInt64(try handle.seekToEnd())
        if let last = data.last, last != 0x0A && last != 0x0D {
            try handle.write(contentsOf: Data([0x0A]))
            offset += 1
        }

        var offsets: [Int: Int] = [:]
        for job in jobs {
            var dict = try pdf.dictionary(job.num)
            let media = try pdf.inheritedBox(job.num, key: "MediaBox") ?? [0, 0, 612, 792]
            let crop = try pdf.inheritedBox(job.num, key: "CropBox") ?? media
            let rotate = try pdf.pageRotation(job.num)
            let vis = PageRotation.toPDFSpace(job.spec, rotate: rotate)

            // 目标 CropBox
            let cx0 = crop[0] - vis.left
            let cy0 = crop[1] - vis.bottom
            let cx1 = crop[2] + vis.right
            let cy1 = crop[3] + vis.top
            guard [cx0, cy0, cx1, cy1].allSatisfy({ $0.isFinite }), cx1 - cx0 > 1, cy1 - cy0 > 1 else {
                throw PDFParseError.unsupported("边距超出页面尺寸，请减小裁切量")
            }

            // MediaBox 必须包住 CropBox（外扩时跟着长大，绝不缩小）
            let mx0 = min(cx0, media[0])
            let my0 = min(cy0, media[1])
            let mx1 = max(cx1, media[2])
            let my1 = max(cy1, media[3])

            dict["MediaBox"] = .arr([.real(mx0), .real(my0), .real(mx1), .real(my1)])
            dict["CropBox"] = .arr([.real(cx0), .real(cy0), .real(cx1), .real(cy1)])

            var payload: [UInt8] = []
            payload.append(contentsOf: Array("\(job.num) \(generation(of: job.num, in: pdf)) obj\n".utf8))
            payload.append(contentsOf: pdfSerialize(.dict(dict)))
            payload.append(contentsOf: Array("\nendobj\n".utf8))

            offsets[job.num] = Int(offset)
            try handle.write(contentsOf: Data(payload))
            offset += UInt64(payload.count)
        }
        guard !offsets.isEmpty else { return 0 }
        try writeTail(pdf: pdf, offsets: offsets, at: offset, handle: handle)
        return offsets.count
    }
}
