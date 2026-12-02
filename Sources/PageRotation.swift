import Foundation

/// 页面旋转 (/Rotate，顺时针) 与视觉方向的映射。
/// 用户看到的「上/下/左/右」是屏幕方向，不是未旋转坐标系的方向。
///
/// 实测对应（未旋转时四边分别为 上红/下绿/左蓝/右黄）：
///   rot=  0  视觉上=未旋上  下=未旋下  左=未旋左  右=未旋右
///   rot= 90  视觉上=未旋左  下=未旋右  左=未旋下  右=未旋上
///   rot=180  视觉上=未旋下  下=未旋上  左=未旋右  右=未旋左
///   rot=270  视觉上=未旋右  下=未旋左  左=未旋上  右=未旋下
enum PageRotation {
    static func toPDFSpace(_ spec: CropSpec, rotate: Int) -> CropSpec {
        let r = ((rotate % 360) + 360) % 360
        switch r {
        case 90:
            // 视觉左→未旋下, 视觉右→未旋上, 视觉上→未旋左, 视觉下→未旋右
            return CropSpec(top: spec.right, right: spec.bottom,
                            bottom: spec.left, left: spec.top)
        case 180:
            // 视觉上→未旋下, 视觉下→未旋上, 视觉左→未旋右, 视觉右→未旋左
            return CropSpec(top: spec.bottom, right: spec.left,
                            bottom: spec.top, left: spec.right)
        case 270:
            // 视觉左→未旋上, 视觉右→未旋下, 视觉上→未旋右, 视觉下→未旋左
            return CropSpec(top: spec.left, right: spec.top,
                            bottom: spec.right, left: spec.bottom)
        default:
            return spec
        }
    }
}
