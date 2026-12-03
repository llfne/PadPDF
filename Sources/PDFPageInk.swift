import Foundation
import PDFKit
import CoreGraphics

extension PDFPage {
    /// 内容外接框（PDF 坐标，y 向上）。150dpi 渲染后找非白像素。
    /// macOS 的「本页内容 / 全书内容」与 iOS 的取墨迹共用这一份实现。
    func inkBounds() -> CGRect? {
        let box = bounds(for: .cropBox)
        guard box.width > 1, box.height > 1 else { return nil }
        let scale: CGFloat = 150.0 / 72.0
        let w = Int(box.width * scale), h = Int(box.height * scale)
        guard w > 0, h > 0, w < 8000, h < 8000 else { return nil }

        let cs = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(data: nil, width: w, height: h,
                                  bitsPerComponent: 8, bytesPerRow: w,
                                  space: cs, bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
            return nil
        }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -box.minX, y: -box.minY)
        draw(with: .cropBox, to: ctx)

        guard let data = ctx.data else { return nil }
        let ptr = data.bindMemory(to: UInt8.self, capacity: w * h)
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            let row = y * w
            for x in 0..<w where ptr[row + x] < 245 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }

        let x0 = box.minX + CGFloat(minX) / scale
        let x1 = box.minX + CGFloat(maxX + 1) / scale
        let y0 = box.minY + CGFloat(h - maxY - 1) / scale
        let y1 = box.minY + CGFloat(h - minY) / scale
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }
}
