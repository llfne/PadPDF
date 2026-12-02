import Foundation

/// 命令行模式：PadPDF --crop <输入> <输出> [--top mm] [--right mm] [--bottom mm] [--left mm]
/// 也支持 PadPDF --info <文件> 查看页数尺寸。
enum CLI {
    static func runIfNeeded() -> Bool {
        let args = CommandLine.arguments
        guard args.count >= 2,
              args[1] == "--crop" || args[1] == "--info" else { return false }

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

        guard args.count >= 4 else {
            FileHandle.standardError.write(Data("用法：PadPDF --crop <输入.pdf> <输出.pdf> [--top mm] [--right mm] [--bottom mm] [--left mm]\n".utf8))
            exit(2)
        }
        let src = URL(fileURLWithPath: args[2])
        let dst = URL(fileURLWithPath: args[3])
        var spec = CropSpec()
        var i = 4
        while i + 1 < args.count {
            let value = Double(args[i + 1]) ?? 0
            switch args[i] {
            case "--top": spec.top = value * 72 / 25.4
            case "--right": spec.right = value * 72 / 25.4
            case "--bottom": spec.bottom = value * 72 / 25.4
            case "--left": spec.left = value * 72 / 25.4
            default: break
            }
            i += 2
        }

        do {
            let data = try Data(contentsOf: src, options: .mappedIfSafe)
            let pdf = try PDFFile(data: data)
            let count = try pdf.pageNumbers().count
            var specs: [Int: CropSpec] = [:]
            for n in 0..<count { specs[n] = spec }
            let t0 = Date()
            let changed = try PDFWriter.writeIncremental(src: src, dst: dst, specs: specs)
            print(String(format: "已写入 %@，改动 %d 页，耗时 %.2fs",
                         dst.lastPathComponent, changed, Date().timeIntervalSince(t0)))
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("写入失败：\(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
