import SwiftUI

@main
struct PadPDFApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .frame(minWidth: 1040, minHeight: 680)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1280, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("打开 PDF…") {
                    NotificationCenter.default.post(name: .padpdfOpen, object: nil)
                }
                .keyboardShortcut("o")
            }
            CommandGroup(replacing: .saveItem) {
                Button("导出当前") {
                    NotificationCenter.default.post(name: .padpdfExport, object: nil)
                }
                .keyboardShortcut("e")
                Button("批量导出…") {
                    NotificationCenter.default.post(name: .padpdfExportAll, object: nil)
                }
                .keyboardShortcut("B")
            }
        }
    }

    init() {
        _ = CLI.runIfNeeded()
    }
}

extension Notification.Name {
    static let padpdfOpen = Notification.Name("PadPDF.open")
    static let padpdfExport = Notification.Name("PadPDF.export")
    static let padpdfExportAll = Notification.Name("PadPDF.exportAll")
}

struct RootView: View {
    @StateObject private var store = DocumentStore()

    var body: some View {
        ContentView()
            .environmentObject(store)
            .onOpenURL { url in
                if url.isFileURL { store.add(urls: [url]) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .padpdfOpen)) { _ in
                store.presentOpenPanel()
            }
            .onReceive(NotificationCenter.default.publisher(for: .padpdfExport)) { _ in
                store.exportCurrent()
            }
            .onReceive(NotificationCenter.default.publisher(for: .padpdfExportAll)) { _ in
                store.showBatchSheet = true
            }
    }
}
