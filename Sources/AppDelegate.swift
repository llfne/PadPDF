import AppKit
import SwiftUI

/// 处理 Finder「打开方式」、拖到 Dock 图标、命令行 open -a 等文件事件。
/// 注意：openFiles 会被系统多次调用（每次一个文件），必须累积后再统一派发。
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var pending: [URL] = []
    private var flushScheduled = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        let urls = filenames.map { URL(fileURLWithPath: $0) }
        accumulate(urls)
        sender.reply(toOpenOrPrint: .success)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        accumulate(urls)
    }

    /// 系统可能连续回调多次，先把 URL 攒起来，下一轮 RunLoop 再一起交给 store
    private func accumulate(_ urls: [URL]) {
        pending.append(contentsOf: urls.filter { $0.pathExtension.lowercased() == "pdf" })
        guard !flushScheduled else { return }
        flushScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.flushScheduled = false
            let batch = self.pending
            self.pending.removeAll()
            guard !batch.isEmpty else { return }
            if let store = DocumentStore.shared {
                store.add(urls: batch)
            } else {
                // store 还没建好（启动瞬间），再等一轮
                self.pending.append(contentsOf: batch)
                self.flushLater()
            }
        }
    }

    private func flushLater() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, !self.pending.isEmpty else { return }
            let batch = self.pending
            self.pending.removeAll()
            DocumentStore.shared?.add(urls: batch)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
