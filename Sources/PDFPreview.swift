import AppKit
import PDFKit

/// PDFKit 视图 + 可拖动的裁剪框叠层。
/// 关键行为：预览按「页面 + 新增白边」的整体尺寸自动缩放，
/// 这样加白边时能直接看到纸张变大，而不是框跑出可视区。
final class OverlayPDFView: PDFView {
    var onSpecChange: ((CropSpec) -> Void)?
    var onPageChange: ((Int) -> Void)?

    private(set) var spec = CropSpec()
    private var overlay: CropOverlayView?
    private var observing = false
    private var adjustingScale = false
    private var lastReportedPage = -1

    /// 缩放基准：让「页面 ∪ 裁剪框」整体刚好放得下
    private let fitPadding: CGFloat = 28

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: 生命周期

    func configure() {
        autoScales = false
        displayMode = .singlePageContinuous
        displayDirection = .vertical
        displaysPageBreaks = true
        pageBreakMargins = NSEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)
        backgroundColor = .underPageBackgroundColor
        minScaleFactor = 0.02
        maxScaleFactor = 12
        startObservingScroll()
    }

    private func startObservingScroll() {
        guard !observing, let scrollView = documentView?.enclosingScrollView else { return }
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(scrollDidChange),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
        observing = true
    }

    @objc private func scrollDidChange() {
        if let idx = currentPageIfVisible, idx != lastReportedPage {
            lastReportedPage = idx
            onPageChange?(idx)
        }
        updateOverlayGeometry()
    }

    // MARK: 页码

    /// 连续滚动模式下取视口中心所在的页
    var currentPageIfVisible: Int? {
        guard let doc = document else { return nil }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let r = convert(page.bounds(for: .cropBox), from: page)
            if r.contains(center) { return i }
        }
        return currentPageIndex
    }

    var currentPageIndex: Int {
        guard let doc = document, let page = currentPage else { return 0 }
        return doc.index(for: page)
    }

    func go(to index: Int) {
        guard let doc = document, index >= 0, index < doc.pageCount,
              let page = doc.page(at: index) else { return }
        go(to: page)
        refreshOverlay(spec: spec, refit: true)
        lastReportedPage = index
        onPageChange?(index)
    }

    // MARK: 缩放

    /// 当前页「加上边距之后」的视觉尺寸（pt）
    private func unionSize(for page: PDFPage) -> CGSize {
        let b = page.bounds(for: .cropBox)
        let rotated = page.rotation % 180 != 0
        let vw = rotated ? b.height : b.width
        let vh = rotated ? b.width : b.height
        return CGSize(width: max(vw + CGFloat(spec.left + spec.right), 1),
                      height: max(vh + CGFloat(spec.top + spec.bottom), 1))
    }

    /// 按整体尺寸算出该用的缩放比例
    private func targetScale() -> CGFloat? {
        guard let page = currentPage else { return nil }
        let u = unionSize(for: page)
        let avail = bounds.insetBy(dx: fitPadding, dy: fitPadding)
        guard avail.width > 20, avail.height > 20 else { return nil }
        let s = min(avail.width / u.width, avail.height / u.height)
        return max(min(s, maxScaleFactor), minScaleFactor)
    }

    /// 重新取景：只有松手、翻页、窗口变化时才调用，拖动过程中不动，避免抖动
    private func refitScale() {
        guard !adjustingScale, let target = targetScale() else { return }
        if abs(target - scaleFactor) / max(scaleFactor, 0.001) > 0.01 {
            adjustingScale = true
            scaleFactor = target
            adjustingScale = false
        }
    }

    // MARK: 叠层

    func refreshOverlay(spec: CropSpec, refit: Bool = false) {
        self.spec = spec
        startObservingScroll()
        refitScale()

        guard let page = currentPage else {
            overlay?.isHidden = true
            return
        }

        if overlay == nil {
            let v = CropOverlayView(frame: bounds)
            v.autoresizingMask = [.width, .height]
            v.onDrag = { [weak self] newSpec, live in
                guard let self else { return }
                self.spec = newSpec
                self.onSpecChange?(newSpec)
                self.overlay?.spec = newSpec
                self.overlay?.needsDisplay = true
                _ = live
            }
            addSubview(v, positioned: .above, relativeTo: nil)
            overlay = v
        }

        overlay?.isHidden = false
        overlay?.frame = bounds
        applyGeometry(page)

        if refit { refitScale() }
    }

    private func applyGeometry(_ page: PDFPage) {
        overlay?.spec = spec
        overlay?.pageBounds = page.bounds(for: .cropBox)
        overlay?.pageViewRect = convert(page.bounds(for: .cropBox), from: page)
        overlay?.rotation = page.rotation
        overlay?.needsDisplay = true
    }

    private func updateOverlayGeometry() {
        guard let overlay, !overlay.isHidden, let page = currentPage else { return }
        overlay.frame = bounds
        applyGeometry(page)
    }

    override func layout() {
        super.layout()
        refitScale()
        updateOverlayGeometry()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        refitScale()
        updateOverlayGeometry()
    }
}

/// 叠在页面上的裁剪框：四边可拖，拖动即更新 CropSpec
final class CropOverlayView: NSView {
    var spec = CropSpec() { didSet { needsDisplay = true } }
    var pageBounds: CGRect = .zero
    var pageViewRect: CGRect = .zero
    var rotation: Int = 0

    var onDrag: ((CropSpec, Bool) -> Void)?

    private enum Handle { case left, right, top, bottom, move, none }
    private var active: Handle = .none
    private var dragStart: NSPoint = .zero
    private var specAtStart = CropSpec()

    private var visualSize: CGSize {
        let b = pageBounds
        return rotation % 180 == 0 ? b.size : CGSize(width: b.height, height: b.width)
    }

    override var isFlipped: Bool { false }

    // MARK: 命中

    private func edges(for rect: NSRect) -> Handle {
        let t: CGFloat = 9
        let p = convert(window?.mouseLocationOutsideOfEventStream ?? .zero, from: nil)
        guard rect.insetBy(dx: -t, dy: -t).contains(p) else { return .none }
        if abs(p.x - rect.minX) < t { return .left }
        if abs(p.x - rect.maxX) < t { return .right }
        if abs(p.y - rect.minY) < t { return .bottom }
        if abs(p.y - rect.maxY) < t { return .top }
        return rect.contains(p) ? .move : .none
    }

    private func currentViewRect() -> NSRect {
        let v = visualSize
        guard v.width > 1, v.height > 1 else { return pageViewRect }
        let sx = pageViewRect.width / v.width
        let sy = pageViewRect.height / v.height
        return NSRect(x: pageViewRect.minX - CGFloat(spec.left) * sx,
                      y: pageViewRect.minY - CGFloat(spec.bottom) * sy,
                      width: pageViewRect.width + CGFloat(spec.left + spec.right) * sx,
                      height: pageViewRect.height + CGFloat(spec.top + spec.bottom) * sy)
    }

    // MARK: 绘制

    override func draw(_ dirtyRect: NSRect) {
        guard pageViewRect.width > 1, pageViewRect.height > 1 else { return }
        let page = pageViewRect
        let crop = currentViewRect()

        // 1) 新增的白边：画成「纸」
        let annex = annexRects(sheet: crop, page: page)
        if !annex.isEmpty {
            NSColor.white.setFill()
            for r in annex { r.fill() }
            NSColor.separatorColor.withAlphaComponent(0.45).setStroke()
            for r in annex {
                let p = NSBezierPath(rect: r)
                p.lineWidth = 0.5
                p.stroke()
            }
        }

        // 2) 页面内被裁掉的部分：压暗
        NSColor.black.withAlphaComponent(0.42).setFill()
        for r in cropRects(sheet: crop, page: page) { r.fill() }

        // 3) 原页面边界
        let dash = NSBezierPath(rect: page)
        dash.lineWidth = 1
        dash.setLineDash([4, 3], count: 2, phase: 0)
        NSColor.secondaryLabelColor.withAlphaComponent(0.55).setStroke()
        dash.stroke()

        // 4) 最终纸张：外圈亮边
        let sheet = NSBezierPath(rect: crop)
        sheet.lineWidth = 1.5
        NSColor.controlAccentColor.setStroke()
        sheet.stroke()

        // 5) 四角抓手
        NSColor.white.setFill()
        NSColor.controlAccentColor.setStroke()
        for p in [NSRect(x: crop.minX - 4, y: crop.minY - 4, width: 8, height: 8),
                  NSRect(x: crop.maxX - 4, y: crop.minY - 4, width: 8, height: 8),
                  NSRect(x: crop.minX - 4, y: crop.maxY - 4, width: 8, height: 8),
                  NSRect(x: crop.maxX - 4, y: crop.maxY - 4, width: 8, height: 8)] {
            let path = NSBezierPath(ovalIn: p)
            path.fill()
            path.stroke()
        }
    }

    /// 纸张超出原页面的部分（新增白边）
    private func annexRects(sheet: NSRect, page: NSRect) -> [NSRect] {
        guard sheet.width > page.width + 0.5 || sheet.height > page.height + 0.5 else { return [] }
        let top = NSRect(x: sheet.minX, y: page.maxY,
                         width: sheet.width, height: max(0, sheet.maxY - page.maxY))
        let bottom = NSRect(x: sheet.minX, y: sheet.minY,
                            width: sheet.width, height: max(0, page.minY - sheet.minY))
        let left = NSRect(x: sheet.minX, y: page.minY,
                          width: max(0, page.minX - sheet.minX), height: page.height)
        let right = NSRect(x: page.maxX, y: page.minY,
                           width: max(0, sheet.maxX - page.maxX), height: page.height)
        return [top, bottom, left, right].filter { $0.width > 0.5 && $0.height > 0.5 }
    }

    /// 页面内被裁掉的部分（负边距）
    private func cropRects(sheet: NSRect, page: NSRect) -> [NSRect] {
        let x0 = max(sheet.minX, page.minX), x1 = min(sheet.maxX, page.maxX)
        let y0 = max(sheet.minY, page.minY), y1 = min(sheet.maxY, page.maxY)
        guard x1 > x0, y1 > y0 else { return [] }
        let top = NSRect(x: page.minX, y: y1, width: page.width, height: max(0, page.maxY - y1))
        let bottom = NSRect(x: page.minX, y: page.minY, width: page.width, height: max(0, y0 - page.minY))
        let left = NSRect(x: page.minX, y: y0, width: max(0, x0 - page.minX), height: y1 - y0)
        let right = NSRect(x: x1, y: y0, width: max(0, page.maxX - x1), height: y1 - y0)
        return [top, bottom, left, right].filter { $0.width > 0.5 && $0.height > 0.5 }
    }

    // MARK: 鼠标

    override func resetCursorRects() {
        addCursorRect(currentViewRect(), cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        active = edges(for: currentViewRect())
        guard active != .none else { return }
        dragStart = p
        specAtStart = spec
    }

    override func mouseDragged(with event: NSEvent) {
        guard active != .none else { return }
        let p = convert(event.locationInWindow, from: nil)
        let dx = p.x - dragStart.x
        let dy = p.y - dragStart.y
        let v = visualSize
        guard v.width > 1, v.height > 1 else { return }
        let sx = v.width / max(pageViewRect.width, 1)
        let sy = v.height / max(pageViewRect.height, 1)

        var s = specAtStart
        switch active {
        case .left:   s.left = specAtStart.left - Double(dx * sx)
        case .right:  s.right = specAtStart.right + Double(dx * sx)
        case .bottom: s.bottom = specAtStart.bottom - Double(dy * sy)
        case .top:    s.top = specAtStart.top + Double(dy * sy)
        case .move:
            s.left = specAtStart.left - Double(dx * sx)
            s.right = specAtStart.right + Double(dx * sx)
            s.bottom = specAtStart.bottom - Double(dy * sy)
            s.top = specAtStart.top + Double(dy * sy)
        case .none: break
        }

        let minSize = 12.0
        if v.width + s.left + s.right < minSize {
            s.left = specAtStart.left; s.right = specAtStart.right
        }
        if v.height + s.bottom + s.top < minSize {
            s.bottom = specAtStart.bottom; s.top = specAtStart.top
        }

        spec = s
        onDrag?(s, true)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if active != .none {
            onDrag?(spec, false)
            active = .none
        }
    }
}
