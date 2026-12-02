import Foundation

enum PDFWriteError: LocalizedError {
    case encrypted

    var errorDescription: String? {
        switch self {
        case .encrypted:
            return "这个 PDF 带加密或权限密码，PadPDF 不支持改写。请先用预览导出无密码副本。"
        }
    }
}
