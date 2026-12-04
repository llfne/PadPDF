import Foundation

struct NeedMoreData: Error {}

struct Lexer {
    let buf: Data
    var i: Int

    init(_ buf: Data, _ start: Int) {
        self.buf = buf
        self.i = start
    }

    static func isWS(_ c: UInt8) -> Bool {
        c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x0C || c == 0x00
    }

    mutating func skipWS() {
        while i < buf.count {
            let c = buf[i]
            if Lexer.isWS(c) {
                i += 1
            } else if c == 0x25 {
                while i < buf.count && buf[i] != 0x0A && buf[i] != 0x0D { i += 1 }
            } else {
                break
            }
        }
    }

    private func hexVal(_ c: UInt8) -> UInt8? {
        if c >= 0x30 && c <= 0x39 { return c - 0x30 }
        if c >= 0x41 && c <= 0x46 { return c - 0x37 }
        if c >= 0x61 && c <= 0x66 { return c - 0x57 }
        return nil
    }

    mutating func readName() -> String {
        i += 1
        var bytes: [UInt8] = []
        while i < buf.count {
            let c = buf[i]
            if Lexer.isWS(c) || isPDFDelimiter(c) { break }
            if c == 0x23 && i + 2 < buf.count {
                let h = String(bytes: buf[(i + 1)...(i + 2)], encoding: .ascii) ?? ""
                if let v = UInt8(h, radix: 16) {
                    bytes.append(v)
                    i += 3
                    continue
                }
            }
            bytes.append(c)
            i += 1
        }
        return String(String.UnicodeScalarView(bytes.map { UnicodeScalar($0) }))
    }

    mutating func readHexString() throws -> Data {
        i += 1
        var out = Data()
        var hi: UInt8? = nil
        while i < buf.count {
            let c = buf[i]
            i += 1
            if c == 0x3E {
                if let hi { out.append(hi << 4) }
                return out
            }
            guard let d = hexVal(c) else { continue }
            if let h = hi {
                out.append(h << 4 | d)
                hi = nil
            } else {
                hi = d
            }
        }
        throw NeedMoreData()
    }

    mutating func readLiteralString() throws -> Data {
        i += 1
        var out = Data()
        var depth = 1
        while i < buf.count {
            let c = buf[i]
            i += 1
            if c == 0x5C {
                if i >= buf.count { throw NeedMoreData() }
                let n = buf[i]
                i += 1
                switch n {
                case 0x6E: out.append(0x0A)
                case 0x72: out.append(0x0D)
                case 0x74: out.append(0x09)
                case 0x62: out.append(8)
                case 0x66: out.append(12)
                case 0x0A: break
                case 0x0D:
                    if i < buf.count, buf[i] == 0x0A { i += 1 }
                case 0x30...0x37:
                    var octal = n - 0x30
                    for _ in 0..<2 {
                        guard i < buf.count, (0x30...0x37).contains(buf[i]) else { break }
                        octal = (octal << 3) | (buf[i] - 0x30)
                        i += 1
                    }
                    out.append(octal)
                default: out.append(n)
                }
            } else if c == 0x28 {
                depth += 1
                out.append(c)
            } else if c == 0x29 {
                depth -= 1
                if depth == 0 { return out }
                out.append(c)
            } else {
                out.append(c)
            }
        }
        throw NeedMoreData()
    }
}
