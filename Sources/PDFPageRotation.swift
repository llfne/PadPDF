import Foundation

extension PDFFile {
    /// 页面自身的 /Rotate（含继承），返回 0/90/180/270
    func pageRotation(_ num: Int) throws -> Int {
        var cursor = num
        var hops = 0
        while hops < 32 {
            let d = try dictionary(cursor)
            if let rot = d["Rotate"]?.asInt {
                return ((rot % 360) + 360) % 360
            }
            if let parent = d["Parent"]?.asRef {
                cursor = parent
                hops += 1
            } else {
                break
            }
        }
        return 0
    }
}
