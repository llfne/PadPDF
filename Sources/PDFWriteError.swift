import Foundation

enum PDFWriteError: LocalizedError {
    case encrypted
    /// xref 空洞：某个对象号既没有新偏移，也不在旧 xref 里。
    /// 这种情况继续写必然产出坏文件，因此明确失败。
    case xrefGap(Int)

    var errorDescription: String? {
        switch self {
        case .encrypted:
            return "这个 PDF 带加密或权限密码，PadPDF 不支持改写。请先用预览导出无密码副本。"
        case .xrefGap(let num):
            return "内部错误：对象 \(num) 缺少交叉引用条目，已中止写入以免损坏文件。"
        }
    }
}
