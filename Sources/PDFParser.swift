import Foundation

extension Lexer {
    mutating func parseObject() throws -> PDFObj {
        skipWS()
        guard i < buf.count else { throw NeedMoreData() }
        let c = buf[i]
        switch c {
        case 0x2F:
            return .name(readName())
        case 0x3C:
            if i + 1 < buf.count && buf[i + 1] == 0x3C { return try readDict() }
            return .str(try readHexString())
        case 0x5B:
            i += 1
            var items: [PDFObj] = []
            while true {
                skipWS()
                guard i < buf.count else { throw NeedMoreData() }
                if buf[i] == 0x5D {
                    i += 1
                    break
                }
                items.append(try parseObject())
            }
            return .arr(items)
        case 0x28:
            return .str(try readLiteralString())
        case 0x74:
            try expectAscii("true")
            return .bool(true)
        case 0x66:
            try expectAscii("false")
            return .bool(false)
        case 0x6E:
            try expectAscii("null")
            return .null
        default:
            if (c >= 0x30 && c <= 0x39) || c == 0x2B || c == 0x2D || c == 0x2E {
                return try readNumberOrRef()
            }
            throw PDFParseError.badToken
        }
    }

    mutating func expectAscii(_ word: String) throws {
        let bytes = Array(word.utf8)
        guard i + bytes.count <= buf.count else { throw NeedMoreData() }
        for k in 0..<bytes.count where buf[i + k] != bytes[k] {
            throw PDFParseError.badToken
        }
        i += bytes.count
    }

    mutating func readDict() throws -> PDFObj {
        i += 2
        var d: [String: PDFObj] = [:]
        while true {
            skipWS()
            guard i < buf.count else { throw NeedMoreData() }
            if buf[i] == 0x3E {
                guard i + 1 < buf.count else { throw NeedMoreData() }
                i += 2
                break
            }
            guard buf[i] == 0x2F else { throw PDFParseError.badToken }
            let key = readName()
            let val = try parseObject()
            d[key] = val
        }
        return .dict(d)
    }

    mutating func readNumberOrRef() throws -> PDFObj {
        let start = i
        while i < buf.count {
            let c = buf[i]
            if Lexer.isWS(c) || isPDFDelimiter(c) { break }
            i += 1
        }
        guard i < buf.count else { throw NeedMoreData() }
        let text = String(bytes: buf[start..<i], encoding: .ascii) ?? ""
        guard let value = Double(text), value.isFinite else { throw PDFParseError.badToken }
        let isInteger = !text.contains(".") && !text.contains("e") && !text.contains("E")

        if isInteger {
            guard let integer = Int(text) else { throw PDFParseError.badToken }
            let save = i
            skipWS()
            if i < buf.count && buf[i] >= 0x30 && buf[i] <= 0x39 {
                let generationStart = i
                while i < buf.count && buf[i] >= 0x30 && buf[i] <= 0x39 { i += 1 }
                if i < buf.count {
                    let afterGen = i
                    skipWS()
                    if i < buf.count && buf[i] == 0x52 {
                        i += 1
                        guard let generation = Int(String(decoding: buf[generationStart..<afterGen], as: UTF8.self)) else {
                            throw PDFParseError.badToken
                        }
                        return .ref(integer, generation)
                    }
                    i = afterGen
                }
            }
            i = save
            return .int(integer)
        }
        return .real(value, literal: text)
    }
}
