import Foundation

/// 命令行模式：PadPDF --crop <输入> <输出> [--top mm] [--right mm] [--bottom mm] [--left mm]
/// 也支持 PadPDF --info <文件> 查看页数尺寸。
enum CLI {
    static func runIfNeeded() -> Bool {
        let args = CommandLine.arguments
        guard args.count >= 2,
              ["--crop", "--info", "--extract"].contains(args[1]) else { return false }

        if args[1] == "--info" {
            guard args.count >= 3 else {
                FileHandle.standardError.write(Data("用法：PadPDF --info <文件.pdf>\n".utf8))
                exit(2)
            }
            do {
                let url = URL(fileURLWithPath: args[2])
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                let pdf = try PDFFile(data: data)
                let pages = try pdf.pageNumbers()
                print("文件：\(url.lastPathComponent)")
                print("页数：\(pages.count)")
                for (i, p) in pages.enumerated().prefix(5) {
                    let s = try pdf.pageSize(p)
                    let box = try pdf.inheritedBox(p, key: "CropBox")
                        ?? pdf.inheritedBox(p, key: "MediaBox")
                    print(String(format: "  第 %d 页  %.1f × %.1f pt%@", i + 1, s.w, s.h,
                                 box.map { "  box=" + $0.map { String(format: "%.1f", $0) }.joined(separator: ",") } ?? ""))
                }
            } catch {
                FileHandle.standardError.write(Data("读取失败：\(error.localizedDescription)\n".utf8))
                exit(1)
            }
            exit(0)
        }

        let extracting = args[1] == "--extract"
        func usageError(_ message: String) -> Never {
            FileHandle.standardError.write(Data((message + "\n").utf8))
            exit(2)
        }
        guard args.count >= 4 else {
            usageError("用法：PadPDF --crop|--extract 输入.pdf 输出.pdf [--pages 1-3,7|odd|even]")
        }
        let src = URL(fileURLWithPath: args[2])
        let dst = URL(fileURLWithPath: args[3])
        var spec = CropSpec()
        var scope = ExportScope.all
        var range = ""
        for i in stride(from: 4, to: args.count, by: 2) {
            guard i + 1 < args.count else { usageError("缺少参数值：\(args[i])") }
            let value = args[i + 1]
            if args[i] == "--pages" {
                range = value
                switch value {
                case "odd": scope = .odd
                case "even": scope = .even
                case "all": scope = .all
                default: scope = .range
                }
                continue
            }
            guard !extracting, let mm = Double(value), (mm / 25.4 * 72).isFinite else {
                usageError("无效参数：\(args[i]) \(value)")
            }
            let pt = mm / 25.4 * 72
            switch args[i] {
            case "--top": spec.top = pt
            case "--right": spec.right = pt
            case "--bottom": spec.bottom = pt
            case "--left": spec.left = pt
            default: usageError("未知参数：\(args[i])")
            }
        }
        do {
            let data = try Data(contentsOf: src, options: .mappedIfSafe)
            let pdf = try PDFFile(data: data)
            if pdf.isEncrypted() { throw PDFWriteError.encrypted }
            let count = try pdf.pageNumbers().count
            let indices = try scope.indices(total: count, current: 0, range: range)
            let export = PageExport(operation: extracting ? .extract : .adjust, indices: indices, margins: spec)
            let t0 = Date()
            let changed = try export.write(from: src, to: dst, replace: true)
            print(String(format: "已写入 %@，处理 %d 页，耗时 %.2fs",
                         dst.lastPathComponent, changed, Date().timeIntervalSince(t0)))
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("写入失败：\(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
