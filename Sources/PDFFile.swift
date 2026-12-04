import Foundation
import Compression

enum XRefEntry {
    case inUse(offset: Int, gen: Int)
    case compressed(stream: Int, index: Int)
    case free
}

struct StreamObj {
    let dict: [String: PDFObj]
    let raw: [UInt8]
    let start: Int
    let end: Int
}

final class PDFFile {
    let data: Data
    var bytes: Data { data }
    var xref: [Int: XRefEntry] = [:]
    var trailer: [String: PDFObj] = [:]
    var startxref: Int = 0
    var cache: [Int: PDFObj] = [:]
    var objStmCache: [Int: [Int: PDFObj]] = [:]

    init(data: Data) throws {
        self.data = data
        try loadXRefChain()
    }

    // MARK: 尾部定位

    /// 文档是否带 /Encrypt（我们自己不支持解密，必须明确拒绝或原样透传）
    func isEncrypted() -> Bool {
        trailer["Encrypt"] != nil
    }

    func findStartXRef() throws -> Int {
        let n = bytes.count
        guard n > 32 else { throw PDFParseError.unsupported("文件过小") }
        let window = 4096
        let from = max(0, n - window)
        var idx: Int? = nil
        var k = n - 9
        while k >= from {
            if bytes[k] == 0x73, bytes[k + 1] == 0x74, bytes[k + 2] == 0x61,
               bytes[k + 3] == 0x72, bytes[k + 4] == 0x74,
               bytes[k + 5] == 0x78, bytes[k + 6] == 0x72,
               bytes[k + 7] == 0x65, bytes[k + 8] == 0x66 {
                idx = k
                break
            }
            k -= 1
        }
        guard let start = idx else { throw PDFParseError.unsupported("找不到 startxref") }
        var lex = Lexer(bytes, start + 9)
        lex.skipWS()
        var value = 0
        while lex.i < bytes.count && bytes[lex.i] >= 0x30 && bytes[lex.i] <= 0x39 {
            value = value * 10 + Int(bytes[lex.i] - 0x30)
            lex.i += 1
        }
        return value
    }

    func loadXRefChain() throws {
        var offset = try findStartXRef()
        startxref = offset
        var seen = Set<Int>()
        var first = true
        while offset > 0 && !seen.contains(offset) && seen.count < 64 {
            seen.insert(offset)
            let trailerDict = try loadXRefSection(at: offset)
            if first {
                trailer = trailerDict
                first = false
            } else {
                for (k, v) in trailerDict where trailer[k] == nil {
                    trailer[k] = v
                }
            }
            // 混合引用文件：/XRefStm 指向的 xref 流也要读
            if let stm = trailerDict["XRefStm"]?.asInt, !seen.contains(stm) {
                seen.insert(stm)
                _ = try? loadXRefSection(at: stm)
            }
            if let prev = trailerDict["Prev"]?.asInt, prev > 0 {
                offset = prev
            } else {
                break
            }
        }
        guard trailer["Root"] != nil else {
            throw PDFParseError.unsupported("缺少 /Root，无法处理")
        }
    }

    @discardableResult
    func loadXRefSection(at offset: Int) throws -> [String: PDFObj] {
        guard offset >= 0 && offset < bytes.count else {
            throw PDFParseError.unsupported("xref 偏移越界")
        }
        var lex = Lexer(bytes, offset)
        lex.skipWS()
        if lex.i + 4 <= bytes.count,
           bytes[lex.i] == 0x78, bytes[lex.i + 1] == 0x72,
           bytes[lex.i + 2] == 0x65, bytes[lex.i + 3] == 0x66 {
            lex.i += 4
            return try parseClassicXRef(&lex)
        }
        let obj = try parseIndirectObject(at: offset)
        guard let stream = obj as? StreamObj else {
            throw PDFParseError.unsupported("xref 处不是合法对象")
        }
        let dict = stream.dict
        if dict["Type"]?.asName == "XRef" {
            try parseXRefStream(dict: dict, raw: try decode(stream))
            return dict
        }
        throw PDFParseError.unsupported("不支持的 xref 结构")
    }

    func parseClassicXRef(_ lex: inout Lexer) throws -> [String: PDFObj] {
        var trailer: [String: PDFObj] = [:]
        var pending: [(Int, Int, Int, Character)] = []
        while true {
            lex.skipWS()
            guard lex.i < bytes.count else { break }
            if bytes[lex.i] == 0x74 { // trailer
                lex.i += 7
                let o = try lex.parseObject()
                if let d = o.asDict { trailer = d }
                break
            }
            guard bytes[lex.i] >= 0x30 && bytes[lex.i] <= 0x39 else { break }
            var start = 0
            while lex.i < bytes.count && bytes[lex.i] >= 0x30 && bytes[lex.i] <= 0x39 {
                start = start * 10 + Int(bytes[lex.i] - 0x30)
                lex.i += 1
            }
            lex.skipWS()
            var count = 0
            while lex.i < bytes.count && bytes[lex.i] >= 0x30 && bytes[lex.i] <= 0x39 {
                count = count * 10 + Int(bytes[lex.i] - 0x30)
                lex.i += 1
            }
            for j in 0..<count {
                lex.skipWS()
                guard lex.i + 17 < bytes.count else { break }
                var off = 0
                var p = lex.i
                while p < bytes.count && bytes[p] >= 0x30 && bytes[p] <= 0x39 {
                    off = off * 10 + Int(bytes[p] - 0x30)
                    p += 1
                }
                while p < bytes.count && Lexer.isWS(bytes[p]) { p += 1 }
                var gen = 0
                while p < bytes.count && bytes[p] >= 0x30 && bytes[p] <= 0x39 {
                    gen = gen * 10 + Int(bytes[p] - 0x30)
                    p += 1
                }
                while p < bytes.count && Lexer.isWS(bytes[p]) { p += 1 }
                var kind: Character = "f"
                if p < bytes.count {
                    kind = bytes[p] == 0x6E ? "n" : "f"
                    p += 1
                }
                lex.i = p
                pending.append((start + j, off, gen, kind))
            }
        }
        for (num, off, gen, kind) in pending where xref[num] == nil {
            if kind == "n" {
                xref[num] = .inUse(offset: off, gen: gen)
            } else {
                xref[num] = .free
            }
        }
        return trailer
    }

    func parseXRefStream(dict: [String: PDFObj], raw: [UInt8]) throws {
        guard let w = dict["W"]?.asArray, w.count >= 3 else {
            throw PDFParseError.unsupported("xref 流缺少 /W")
        }
        let widths = w.map { $0.asInt ?? 0 }
        let size = dict["Size"]?.asInt ?? 0
        let indexArr = dict["Index"]?.asArray
        var pairs: [(Int, Int)] = []
        if let idx = indexArr {
            var k = 0
            while k + 1 < idx.count {
                pairs.append((idx[k].asInt ?? 0, idx[k + 1].asInt ?? 0))
                k += 2
            }
        } else {
            pairs = [(0, size)]
        }
        var pos = 0
        func readField(_ width: Int) -> Int {
            var v = 0
            for _ in 0..<width {
                guard pos < raw.count else { return v }
                v = v << 8 | Int(raw[pos])
                pos += 1
            }
            return v
        }
        for (start, count) in pairs {
            for j in 0..<count {
                let num = start + j
                let t = widths[0] == 0 ? 1 : Int(readField(widths[0]))
                let f2 = readField(widths[1])
                let f3 = readField(widths[2])
                if xref[num] != nil { continue }
                switch t {
                case 0:
                    xref[num] = .free
                case 1:
                    xref[num] = .inUse(offset: f2, gen: f3)
                case 2:
                    xref[num] = .compressed(stream: f2, index: f3)
                default:
                    break
                }
            }
        }
    }

    // MARK: 解码

    func decode(_ stream: StreamObj) throws -> [UInt8] {
        var filters: [String] = []
        if let f = stream.dict["Filter"] {
            if let n = f.asName {
                filters = [n]
            } else if let a = f.asArray {
                filters = a.compactMap { $0.asName }
            }
        }
        let parms = stream.dict["DecodeParms"]
        var parmIndex = 0
        var data = stream.raw
        for filt in filters {
            switch filt {
            case "FlateDecode", "Fl":
                data = try inflate(data)
                var parm: PDFObj? = nil
                if let arr = parms?.asArray {
                    if parmIndex < arr.count { parm = arr[parmIndex] }
                } else if parmIndex == 0 {
                    parm = parms
                }
                data = applyPredictor(data, parms: parm)
                parmIndex += 1
            case "ASCIIHexDecode", "AHx":
                data = decodeASCIIHex(data)
            case "ASCII85Decode", "A85":
                data = decodeASCII85(data)
            default:
                throw PDFParseError.unsupported("不支持的压缩方式：" + filt)
            }
        }
        return data
    }

    func inflate(_ input: [UInt8]) throws -> [UInt8] {
        // Apple 的 COMPRESSION_ZLIB 吃的是裸 deflate，不带 zlib 头
        if Self.hasZlibHeader(input), let out = Self.zlibInflate(Array(input[2...])) {
            return out
        }
        if let out = Self.zlibInflate(input) { return out }
        if input.count > 6, let out = Self.zlibInflate(Array(input[2...])) { return out }
        throw PDFParseError.unsupported("FlateDecode 解压失败")
    }

    static func hasZlibHeader(_ b: [UInt8]) -> Bool {
        guard b.count > 2 else { return false }
        guard b[0] & 0x0F == 8 else { return false }
        let check = (Int(b[0]) << 8 | Int(b[1])) % 31
        return check == 0
    }

    static func zlibInflate(_ input: [UInt8]) -> [UInt8]? {
        guard !input.isEmpty else { return nil }
        var capacity = max(input.count * 4, 65536)
        let src = UnsafeMutablePointer<UInt8>.allocate(capacity: input.count)
        defer { src.deallocate() }
        input.withUnsafeBufferPointer { buf in
            if let base = buf.baseAddress {
                src.update(from: base, count: input.count)
            }
        }
        for _ in 0..<6 {
            let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
            let written = compression_decode_buffer(dst, capacity, src, input.count, nil, COMPRESSION_ZLIB)
            if written > 0 && written < capacity {
                let out = Array(UnsafeBufferPointer(start: dst, count: written))
                dst.deallocate()
                return out
            }
            dst.deallocate()
            capacity *= 4
            if capacity > 512 * 1024 * 1024 { return nil }
        }
        return nil
    }

    func decodeASCIIHex(_ input: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        var hi: UInt8? = nil
        for c in input {
            if c == 0x3E { break }
            let v: UInt8?
            if c >= 0x30 && c <= 0x39 { v = c - 0x30 }
            else if c >= 0x41 && c <= 0x46 { v = c - 0x37 }
            else if c >= 0x61 && c <= 0x66 { v = c - 0x57 }
            else { v = nil }
            guard let d = v else { continue }
            if let h = hi {
                out.append(h << 4 | d)
                hi = nil
            } else {
                hi = d
            }
        }
        return out
    }

    func decodeASCII85(_ input: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        var tuple: [Int] = []
        var idx = 0
        let data = input
        if data.count >= 2, data[0] == 0x3C, data[1] == 0x7E { idx = 2 }
        while idx < data.count {
            let c = data[idx]
            idx += 1
            if c == 0x7E { break }
            if c == 0x7A && tuple.isEmpty {
                out.append(contentsOf: [0, 0, 0, 0])
                continue
            }
            guard c >= 0x21 && c <= 0x75 else { continue }
            tuple.append(Int(c) - 33)
            if tuple.count == 5 {
                var v = 0
                for t in tuple { v = v * 85 + t }
                out.append(UInt8((v >> 24) & 0xFF))
                out.append(UInt8((v >> 16) & 0xFF))
                out.append(UInt8((v >> 8) & 0xFF))
                out.append(UInt8(v & 0xFF))
                tuple.removeAll()
            }
        }
        if !tuple.isEmpty {
            let n = tuple.count
            while tuple.count < 5 { tuple.append(84) }
            var v = 0
            for t in tuple { v = v * 85 + t }
            let b = [UInt8((v >> 24) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)]
            out.append(contentsOf: b.prefix(max(0, n - 1)))
        }
        _ = data
        return out
    }
}
