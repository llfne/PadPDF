import Foundation


enum PDFWriter {
    /// APFS 克隆优先（瞬间、不占额外空间），失败退回复制
    static func cloneOrCopy(src: URL, dst: URL) throws {
        let rc = src.path.withCString { s in
            dst.path.withCString { d in clonefile(s, d, 0) }
        }
        if rc != 0 {
            try FileManager.default.copyItem(at: src, to: dst)
        }
    }
}
