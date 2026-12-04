import Foundation
import PDFKit

final class PDFDoc: Identifiable, ObservableObject {
    let id = UUID()
    let url: URL
    let name: String
    let pageCount: Int
    let pageSizes: [CGSize]
    let pageBoxes: [CGRect]

    @Published var pageIndex = 0
    @Published var spec = CropSpec()
    @Published var applied = false
    /// 批量模式下是否选中
    @Published var selected = true

    /// 加密的 PDF 会打开失败，此时记录原因
    let isLocked: Bool

    init?(url: URL) {
        guard let doc = PDFDocument(url: url) else { return nil }
        self.url = url
        self.name = url.lastPathComponent
        self.isLocked = doc.isEncrypted
        guard isLocked || doc.pageCount > 0 else { return nil }
        self.pageCount = doc.pageCount
        var sizes: [CGSize] = []
        var boxes: [CGRect] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { return nil }
            var b = page.bounds(for: .cropBox)
            if b.width < 1 || b.height < 1 { b = page.bounds(for: .mediaBox) }
            boxes.append(b)
            let rotated = page.rotation % 180 != 0
            sizes.append(rotated ? CGSize(width: b.height, height: b.width)
                                 : CGSize(width: b.width, height: b.height))
        }
        self.pageSizes = sizes
        self.pageBoxes = boxes
    }

    /// 只在「显示尺寸」层面算，供列表与摘要使用
    func displaySize(after spec: CropSpec) -> CGSize {
        guard let first = pageSizes.first else { return .zero }
        return CGSize(width: first.width + spec.left + spec.right,
                      height: first.height + spec.top + spec.bottom)
    }
}
