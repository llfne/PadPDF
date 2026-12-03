import Foundation

/// iOS 端的输出设置
struct IOSExportOptions {
    enum OutputMode: String, CaseIterable, Identifiable {
        case saveToFiles = "存到「文件」"
        case shareSheet = "用其他 App 打开"
        var id: String { rawValue }
    }

    var mode: OutputMode = .saveToFiles
    var suffix: String = "_cropped"
}
