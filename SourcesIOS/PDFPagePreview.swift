import SwiftUI
import PDFKit

/// 单页预览：画「整张新纸」——新增白边画成白纸，原页面用虚线标出，裁掉部分压暗。
struct PDFPagePreview: UIViewRepresentable {
    let url: URL
    @Binding var pageIndex: Int
    let spec: CropSpec

    func makeUIView(context: Context) -> PagePreviewView {
        let view = PagePreviewView()
        view.configure(url: url)
        return view
    }

    func updateUIView(_ view: PagePreviewView, context: Context) {
        view.setPage(pageIndex, spec: spec)
    }
}

final class PagePreviewView: UIView {
    private var document: PDFDocument?
    private var pageIndex = 0
    private var spec = CropSpec()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(url: URL) {
        document = PDFDocument(url: url)
        setNeedsDisplay()
    }

    func setPage(_ index: Int, spec: CropSpec) {
        self.pageIndex = index
        self.spec = spec
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(UIColor.systemBackground.cgColor)
        ctx.fill(bounds)

        guard let page = document?.page(at: pageIndex) else { return }
        let box = page.bounds(for: .cropBox)
        guard box.width > 1, box.height > 1 else { return }

        // 目标框：原框 ± 边距（PDFKit 的 bounds 已按显示方向给出，边距即视觉方向）
        let target = CGRect(x: box.minX - CGFloat(spec.left),
                            y: box.minY - CGFloat(spec.bottom),
                            width: box.width + CGFloat(spec.left + spec.right),
                            height: box.height + CGFloat(spec.top + spec.bottom))
        guard target.width > 1, target.height > 1 else { return }

        let inset: CGFloat = 16
        let scale = min((bounds.width - inset * 2) / target.width,
                        (bounds.height - inset * 2) / target.height)
        guard scale > 0 else { return }

        // UIKit 的坐标系原点在左上、y 向下；PDF/PDFKit 的内容绘制在原点左下、y 向上。
        // 这里统一做一次 CTM 翻转，之后所有坐标都按 PDF 空间思考。
        ctx.saveGState()
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)

        ctx.translateBy(x: bounds.midX, y: bounds.midY)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -target.midX, y: -target.midY)

        // 新纸
        let paper = UIBezierPath(rect: target)
        UIColor.systemBackground.setFill()
        paper.fill()
        UIColor.separator.setStroke()
        paper.lineWidth = 1 / scale
        paper.stroke()

        // 原页面内容（PDFKit 在 PDF 空间里绘制，此时 CTM 已翻转，方向正确）
        ctx.saveGState()
        ctx.clip(to: target)
        page.draw(with: .cropBox, to: ctx)
        ctx.restoreGState()

        // 原页面边界（虚线）
        let dash = UIBezierPath(rect: box)
        UIColor.systemBlue.withAlphaComponent(0.55).setStroke()
        dash.lineWidth = 1 / scale
        let pattern: [CGFloat] = [4 / scale, 3 / scale]
        dash.setLineDash(pattern, count: 2, phase: 0)
        dash.stroke()

        // 裁掉的部分压暗。注意这里的坐标系已经是 PDF 空间（y 向上），
        // 所以 box.maxY 在视觉上是"上边"，box.minY 是"下边"。
        UIColor.black.withAlphaComponent(0.28).setFill()
        let cutAbove = UIBezierPath(rect: CGRect(x: target.minX, y: box.maxY,
                                                 width: target.width, height: max(0, target.maxY - box.maxY)))
        let cutBelow = UIBezierPath(rect: CGRect(x: target.minX, y: target.minY,
                                                 width: target.width, height: max(0, box.minY - target.minY)))
        let cutLeft = UIBezierPath(rect: CGRect(x: target.minX, y: box.minY,
                                                width: max(0, box.minX - target.minX), height: box.height))
        let cutRight = UIBezierPath(rect: CGRect(x: box.maxX, y: box.minY,
                                                 width: max(0, target.maxX - box.maxX), height: box.height))
        [cutAbove, cutBelow, cutLeft, cutRight].forEach { $0.fill() }

        ctx.restoreGState()
    }
}