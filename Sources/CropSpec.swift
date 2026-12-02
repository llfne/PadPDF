import Foundation

/// 每页的调整量，单位 pt。正数 = 往外加白边，负数 = 往里裁。
/// 这是「视觉方向」的边距，写入时会按页面 /Rotate 做映射。
struct CropSpec: Equatable {
    var top: Double = 0
    var right: Double = 0
    var bottom: Double = 0
    var left: Double = 0

    var isIdentity: Bool {
        top == 0 && right == 0 && bottom == 0 && left == 0
    }

    static func uniform(_ v: Double) -> CropSpec {
        CropSpec(top: v, right: v, bottom: v, left: v)
    }
}

/// 统一页面尺寸的目标
struct TargetSize: Equatable {
    var width: Double     // pt
    var height: Double    // pt
    var scaleContent: Bool = false   // true = 等比缩放内容，false = 只改页面框
}
