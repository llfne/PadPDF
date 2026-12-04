import Foundation

func isPDFDelimiter(_ c: UInt8) -> Bool {
    switch c {
    case 0x28, 0x29, 0x3C, 0x3E, 0x5B, 0x5D, 0x7B, 0x7D, 0x2F, 0x25:
        return true
    default:
        return false
    }
}

func pdfSerialize(_ obj: PDFObj) -> [UInt8] {
    var out: [UInt8] = []
    pdfWrite(obj, into: &out)
    return out
}

func formatReal(_ v: Double) -> String {
    var s = String(format: "%.4f", v)
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    if s == "-0" { s = "0" }
    return s
}

func pdfWrite(_ obj: PDFObj, into out: inout [UInt8]) {
    switch obj {
    case .null:
        out.append(contentsOf: Array("null".utf8))
    case .bool(let b):
        out.append(contentsOf: Array((b ? "true" : "false").utf8))
    case .int(let v):
        out.append(contentsOf: Array(String(v).utf8))
    case .real(let value, let literal):
        // Preserve input precision in font matrices, transforms and page boxes.
        out.append(contentsOf: (literal ?? formatReal(value)).utf8)
    case .str(let d):
        out.append(0x3C)
        for b in d { out.append(contentsOf: Array(String(format: "%02X", b).utf8)) }
        out.append(0x3E)
    case .name(let n):
        out.append(0x2F)
        for scalar in n.unicodeScalars {
            let v = scalar.value
            if v > 0x20 && v < 0x7F && !isPDFDelimiter(UInt8(v)) && v != 0x23 {
                out.append(UInt8(v))
            } else {
                out.append(contentsOf: Array(String(format: "#%02X", v & 0xFF).utf8))
            }
        }
    case .arr(let a):
        out.append(0x5B)
        for (idx, e) in a.enumerated() {
            if idx > 0 { out.append(0x20) }
            pdfWrite(e, into: &out)
        }
        out.append(0x5D)
    case .dict(let d):
        out.append(contentsOf: Array("<<".utf8))
        for k in d.keys.sorted() {
            pdfWrite(.name(k), into: &out)
            out.append(0x20)
            pdfWrite(d[k]!, into: &out)
            out.append(0x20)
        }
        out.append(contentsOf: Array(">>".utf8))
    case .ref(let n, let generation):
        out.append(contentsOf: Array("\(n) \(generation) R".utf8))
    }
}
