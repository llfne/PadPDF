import Foundation

extension PDFFile {
    /// 在 xref 记录的偏移处读一个间接对象（对象或带 stream 的对象）
    func parseIndirectObject(at offset: Int) throws -> Any {
        guard offset >= 0 && offset < bytes.count else {
            throw PDFParseError.unsupported("对象偏移越界")
        }
        var lex = Lexer(bytes, offset)
        lex.skipWS()
        try lex.skipIndirectHeader()
        let obj = try lex.parseObject()
        lex.skipWS()

        guard lex.i + 6 <= bytes.count else { return obj }
        if bytes[lex.i] == 0x73, bytes[lex.i + 1] == 0x74, bytes[lex.i + 2] == 0x72,
           bytes[lex.i + 3] == 0x65, bytes[lex.i + 4] == 0x61, bytes[lex.i + 5] == 0x6D {
            var rawStart = lex.i + 6
            // Only the EOL belongs to the stream header. Other whitespace can be binary payload.
            if rawStart < bytes.count, bytes[rawStart] == 13 { rawStart += 1 }
            if rawStart < bytes.count, bytes[rawStart] == 10 { rawStart += 1 }
            guard rawStart < bytes.count else { throw PDFParseError.badToken }
            let declared = obj.asDict?["Length"]
            var length = declared?.asInt
            if let ref = declared?.asRef, let entry = xref[ref], case .inUse(let at, _) = entry,
               bytes.indices.contains(at), at != offset {
                var lexer = Lexer(bytes, at)
                if (try? lexer.skipIndirectHeader()) != nil {
                    length = (try? lexer.parseObject())?.asInt
                }
            }
            let rawEnd: Int
            if let length, length >= 0, length <= bytes.count - rawStart, looksLikeEndstream(rawStart + length) {
                rawEnd = rawStart + length
            } else {
                rawEnd = findEndstream(from: rawStart)
            }
            let raw = Array(bytes[rawStart..<min(rawEnd, bytes.count)])
            let dict = obj.asDict ?? [:]
            return StreamObj(dict: dict, raw: raw, start: rawStart, end: rawEnd)
        }
        return obj
    }

    func looksLikeEndstream(_ p: Int) -> Bool {
        var q = p
        while q < bytes.count && Lexer.isWS(bytes[q]) && bytes[q] != 0x65 { q += 1 }
        guard q + 9 <= bytes.count else { return false }
        return bytes[q] == 0x65 && bytes[q + 1] == 0x6E && bytes[q + 2] == 0x64
            && bytes[q + 3] == 0x73 && bytes[q + 4] == 0x74 && bytes[q + 5] == 0x72
            && bytes[q + 6] == 0x65 && bytes[q + 7] == 0x61 && bytes[q + 8] == 0x6D
    }

    func findEndstream(from p: Int) -> Int {
        var q = p
        while q + 9 <= bytes.count {
            if bytes[q] == 0x65, bytes[q + 1] == 0x6E, bytes[q + 2] == 0x64,
               bytes[q + 3] == 0x73, bytes[q + 4] == 0x74, bytes[q + 5] == 0x72,
               bytes[q + 6] == 0x65, bytes[q + 7] == 0x61, bytes[q + 8] == 0x6D {
                var end = q
                while end > p && (bytes[end - 1] == 0x0A || bytes[end - 1] == 0x0D) { end -= 1 }
                return end
            }
            q += 1
        }
        return bytes.count
    }

    // MARK: 对象解析（含对象流）

    func object(_ num: Int) throws -> PDFObj {
        if let cached = cache[num] { return cached }
        guard let entry = xref[num] else { return .null }
        var result: PDFObj = .null
        switch entry {
        case .inUse(let offset, _):
            let parsed = try parseIndirectObject(at: offset)
            if let stream = parsed as? StreamObj {
                result = .dict(stream.dict)
            } else if let value = parsed as? PDFObj {
                result = value
            } else {
                throw PDFParseError.badToken
            }
        case .compressed(let streamNum, _):
            // 对象流里的表按“对象号”索引，index 只是流内序号
            let table = try objectStreamObjects(streamNum)
            result = table[num] ?? .null
        case .free:
            result = .null
        }
        cache[num] = result
        return result
    }

    func objectStreamObjects(_ streamNum: Int) throws -> [Int: PDFObj] {
        if let cached = objStmCache[streamNum] { return cached }
        guard let entry = xref[streamNum], case .inUse(let offset, _) = entry else {
            throw PDFParseError.unsupported("对象流不存在")
        }
        guard let stream = try parseIndirectObject(at: offset) as? StreamObj else {
            throw PDFParseError.unsupported("对象流不是 stream")
        }
        let n = stream.dict["N"]?.asInt ?? 0
        let first = stream.dict["First"]?.asInt ?? 0
        let decoded = try decode(stream)
        let data = Data(decoded)
        var lex = Lexer(data, 0)
        var pairs: [(Int, Int)] = []
        for _ in 0..<n {
            lex.skipWS()
            guard lex.i < decoded.count else { break }
            var onum = 0
            while lex.i < decoded.count && decoded[lex.i] >= 0x30 && decoded[lex.i] <= 0x39 {
                onum = onum * 10 + Int(decoded[lex.i] - 0x30)
                lex.i += 1
            }
            lex.skipWS()
            var off = 0
            while lex.i < decoded.count && decoded[lex.i] >= 0x30 && decoded[lex.i] <= 0x39 {
                off = off * 10 + Int(decoded[lex.i] - 0x30)
                lex.i += 1
            }
            pairs.append((onum, off))
        }
        var table: [Int: PDFObj] = [:]
        for (onum, off) in pairs {
            guard first >= 0, first <= data.count, off <= data.count - first else { throw PDFParseError.badToken }
            var l2 = Lexer(data, first + off)
            if let obj = try? l2.parseObject() {
                table[onum] = obj
            }
        }
        objStmCache[streamNum] = table
        return table
    }

    func resolve(_ obj: PDFObj) throws -> PDFObj {
        var current = obj
        var guardCount = 0
        while case .ref(let n, _) = current, guardCount < 32 {
            current = try object(n)
            guardCount += 1
        }
        return current
    }

    func dictionary(_ num: Int) throws -> [String: PDFObj] {
        try object(num).asDict ?? [:]
    }

    func stream(of num: Int) throws -> StreamObj? {
        guard let entry = xref[num], case .inUse(let offset, _) = entry else { return nil }
        return try parseIndirectObject(at: offset) as? StreamObj
    }
}

private extension Lexer {
    mutating func skipIndirectHeader() throws {
        for _ in 0..<2 {
            skipWS()
            let start = i
            while i < buf.count, (0x30...0x39).contains(buf[i]) { i += 1 }
            guard i > start else { throw PDFParseError.badToken }
        }
        skipWS()
        try expectAscii("obj")
    }
}
