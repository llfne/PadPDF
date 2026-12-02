import Foundation

extension PDFWriter {
    /// 统一页面尺寸。inPlace = true 时直接往 dst 追加（dst 已经有内容）。
    @discardableResult
    static func unifySizes(src: URL, dst: URL, target: TargetSize,
                           inPlace: Bool = false) throws -> Int {
        let readURL = inPlace ? dst : src
        let data = try Data(contentsOf: readURL, options: .mappedIfSafe)
        let pdf = try PDFFile(data: data)
        if pdf.isEncrypted() { throw PDFWriteError.encrypted }
        let pageNumbers = try pdf.pageNumbers()

        if !inPlace {
            if FileManager.default.fileExists(atPath: dst.path) {
                try FileManager.default.removeItem(at: dst)
            }
            try cloneOrCopy(src: src, dst: dst)
        }

        let handle = try FileHandle(forWritingTo: dst)
        defer { try? handle.close() }
        var offset = UInt64(try handle.seekToEnd())
        if let last = data.last, last != 0x0A && last != 0x0D {
            try handle.write(contentsOf: Data([0x0A]))
            offset += 1
        }

        var offsets: [Int: Int] = [:]
        var nextFree = (pdf.xref.keys.max() ?? 0) + 1000

        for num in pageNumbers {
            var dict = try pdf.dictionary(num)
            let media = try pdf.inheritedBox(num, key: "MediaBox") ?? [0, 0, 612, 792]
            let crop = try pdf.inheritedBox(num, key: "CropBox") ?? media
            let srcW = crop[2] - crop[0], srcH = crop[3] - crop[1]
            guard srcW > 1, srcH > 1 else { continue }

            let newBox: [Double] = [0, 0, target.width, target.height]

            if target.scaleContent, dict["Contents"] != nil {
                let s = min(target.width / srcW, target.height / srcH)
                let dx = (target.width - srcW * s) / 2 - crop[0] * s
                let dy = (target.height - srcH * s) / 2 - crop[1] * s
                let body = try wrappedContent(pdf: pdf, contents: dict["Contents"],
                                              matrix: [s, 0, 0, s, dx, dy])
                let newNum = nextFree
                nextFree += 1
                var payload = Data()
                payload.append(Data("\(newNum) 0 obj\n<< /Length \(body.count) >>\nstream\n".utf8))
                payload.append(body)
                payload.append(Data("\nendstream\nendobj\n".utf8))
                offsets[newNum] = Int(offset)
                try handle.write(contentsOf: payload)
                offset += UInt64(payload.count)
                dict["Contents"] = .ref(newNum)
            }

            dict["MediaBox"] = .arr(newBox.map { .real($0) })
            dict["CropBox"] = .arr(newBox.map { .real($0) })

            var payload: [UInt8] = []
            payload.append(contentsOf: Array("\(num) 0 obj\n".utf8))
            payload.append(contentsOf: pdfSerialize(.dict(dict)))
            payload.append(contentsOf: Array("\nendobj\n".utf8))
            offsets[num] = Int(offset)
            try handle.write(contentsOf: Data(payload))
            offset += UInt64(payload.count)
        }

        guard !offsets.isEmpty else { return 0 }
        try writeTail(pdf: pdf, offsets: offsets, at: offset, handle: handle)
        return offsets.count
    }

    /// 把原有内容流包成 q <matrix> cm ... Q
    static func wrappedContent(pdf: PDFFile, contents: PDFObj?,
                               matrix: [Double]) throws -> Data {
        var parts: [Data] = []
        if let ref = contents?.asRef, let stream = try pdf.stream(of: ref) {
            parts.append(Data(stream.raw))
        } else if let arr = contents?.asArray {
            for item in arr {
                if let ref = item.asRef, let stream = try pdf.stream(of: ref) {
                    parts.append(Data(stream.raw))
                    parts.append(Data([0x0A]))
                }
            }
        }
        let m = matrix.map { formatReal($0) }.joined(separator: " ")
        var body = Data("q \(m) cm\n".utf8)
        for p in parts { body.append(p) }
        body.append(Data("\nQ\n".utf8))
        return body
    }
}
