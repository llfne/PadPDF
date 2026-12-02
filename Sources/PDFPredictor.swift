import Foundation

extension PDFFile {
    /// 应用 /DecodeParms 里的 Predictor（PNG 10-15 / TIFF 2）
    func applyPredictor(_ data: [UInt8], parms: PDFObj?) -> [UInt8] {
        guard let dict = parms?.asDict else { return data }
        let predictor = dict["Predictor"]?.asInt ?? 1
        if predictor <= 1 { return data }
        let colors = dict["Colors"]?.asInt ?? 1
        let bpc = dict["BitsPerComponent"]?.asInt ?? 8
        let columns = dict["Columns"]?.asInt ?? 1
        let bpp = max(1, (colors * bpc + 7) / 8)
        let rowLen = (columns * colors * bpc + 7) / 8

        if predictor == 2 {
            guard bpc == 8 else { return data }
            var out = data
            var rowStart = 0
            while rowStart + rowLen <= out.count {
                for k in bpp..<rowLen {
                    out[rowStart + k] = out[rowStart + k] &+ out[rowStart + k - bpp]
                }
                rowStart += rowLen
            }
            return out
        }

        guard predictor >= 10 else { return data }
        var out: [UInt8] = []
        out.reserveCapacity(data.count)
        var prev = [UInt8](repeating: 0, count: rowLen)
        var pos = 0
        while pos < data.count {
            let tag = data[pos]
            pos += 1
            var row = Array(data[pos..<min(pos + rowLen, data.count)])
            pos += rowLen
            if row.count < rowLen {
                row.append(contentsOf: [UInt8](repeating: 0, count: rowLen - row.count))
            }
            switch tag {
            case 1: // Sub
                for k in bpp..<rowLen {
                    row[k] = row[k] &+ row[k - bpp]
                }
            case 2: // Up
                for k in 0..<rowLen {
                    row[k] = row[k] &+ prev[k]
                }
            case 3: // Average
                for k in 0..<rowLen {
                    let left = k >= bpp ? Int(row[k - bpp]) : 0
                    row[k] = row[k] &+ UInt8((left + Int(prev[k])) / 2)
                }
            case 4: // Paeth
                for k in 0..<rowLen {
                    let a = k >= bpp ? Int(row[k - bpp]) : 0
                    let b = Int(prev[k])
                    let c = k >= bpp ? Int(prev[k - bpp]) : 0
                    let p = a + b - c
                    let pa = abs(p - a), pb = abs(p - b), pc = abs(p - c)
                    let pred = (pa <= pb && pa <= pc) ? a : (pb <= pc ? b : c)
                    row[k] = row[k] &+ UInt8(pred)
                }
            default:
                break
            }
            out.append(contentsOf: row)
            prev = row
        }
        return out
    }
}
