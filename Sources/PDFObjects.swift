import Foundation

indirect enum PDFObj {
    case null
    case bool(Bool)
    case int(Int)
    case real(Double, literal: String? = nil)
    case str(Data)
    case name(String)
    case arr([PDFObj])
    case dict([String: PDFObj])
    case ref(Int, Int = 0)
}

extension PDFObj {
    var asDict: [String: PDFObj]? { if case .dict(let d) = self { return d }; return nil }
    var asArray: [PDFObj]? { if case .arr(let a) = self { return a }; return nil }
    var asRef: Int? { if case .ref(let n, _) = self { return n }; return nil }
    var asName: String? { if case .name(let n) = self { return n }; return nil }
    var asInt: Int? {
        switch self { case .int(let v): return v; case .real(let v, _): return Int(exactly: v.rounded(.towardZero)); default: return nil }
    }
    var asDouble: Double? {
        switch self { case .int(let v): return Double(v); case .real(let v, _): return v; default: return nil }
    }
    var asString: Data? { if case .str(let s) = self { return s }; return nil }
}

enum PDFParseError: Error, LocalizedError {
    case badToken
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .badToken: return "PDF 结构解析失败"
        case .unsupported(let s): return s
        }
    }
}
