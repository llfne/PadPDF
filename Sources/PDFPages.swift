import Foundation

extension PDFFile {
    /// 按顺序取出所有页面对象号
    func pageNumbers() throws -> [Int] {
        guard let rootRef = trailer["Root"]?.asRef else {
            throw PDFParseError.unsupported("缺少 /Root")
        }
        let catalog = try dictionary(rootRef)
        guard let pagesRef = catalog["Pages"]?.asRef else {
            throw PDFParseError.unsupported("缺少 /Pages")
        }
        var out: [Int] = []
        var visited = Set<Int>()
        try walk(pagesRef, &out, &visited)
        return out
    }

    private func walk(_ num: Int, _ out: inout [Int], _ visited: inout Set<Int>) throws {
        if visited.contains(num) { return }
        visited.insert(num)
        let node = try dictionary(num)
        let type = node["Type"]?.asName
        if type == "Pages" {
            guard let kids = node["Kids"]?.asArray else { return }
            for kid in kids {
                if let ref = kid.asRef {
                    try walk(ref, &out, &visited)
                }
            }
        } else {
            out.append(num)
        }
    }

    /// 页面显示尺寸（pt，已考虑 /Rotate 与继承的 /MediaBox）
    func pageSize(_ num: Int) throws -> (w: Double, h: Double, rotate: Int) {
        var box = try inheritedBox(num, key: "MediaBox")
        if box == nil { box = [0, 0, 612, 792] }
        let r = box!
        var w = abs(r[2] - r[0])
        var h = abs(r[3] - r[1])
        var rotate = 0
        var cursor = num
        var hops = 0
        while hops < 32 {
            let d = try dictionary(cursor)
            if let rot = d["Rotate"]?.asInt {
                rotate = ((rot % 360) + 360) % 360
                break
            }
            if let parent = d["Parent"]?.asRef {
                cursor = parent
                hops += 1
            } else {
                break
            }
        }
        if rotate == 90 || rotate == 270 {
            swap(&w, &h)
        }
        return (w, h, rotate)
    }

    func inheritedBox(_ num: Int, key: String) throws -> [Double]? {
        var cursor = num
        var hops = 0
        while hops < 32 {
            let d = try dictionary(cursor)
            if let arr = d[key]?.asArray, arr.count == 4 {
                return arr.map { $0.asDouble ?? 0 }
            }
            if let parent = d["Parent"]?.asRef {
                cursor = parent
                hops += 1
            } else {
                return nil
            }
        }
        return nil
    }
}
