import SwiftUI

@main
struct PadPDFApp: App {
    @StateObject private var store = IOSDocumentStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: IOSDocumentStore
    @State private var showImporter = false

    var body: some View {
        NavigationStack {
            DocumentListView()
                .navigationTitle("PadPDF")
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            showImporter = true
                        } label: {
                            Image(systemName: "plus.circle")
                        }
                        .accessibilityLabel("导入 PDF")
                    }
                }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                store.importFiles(urls)
            case .failure(let error):
                store.setStatus("导入失败：\(error.localizedDescription)", error: true)
            }
        }
        .onOpenURL { url in
            store.open(url)
        }
    }
}

struct DocumentListView: View {
    @EnvironmentObject var store: IOSDocumentStore

    var body: some View {
        Group {
            if store.docs.isEmpty {
                emptyState
            } else {
                List {
                    ForEach(store.docs) { doc in
                        NavigationLink {
                            EditorScreen(doc: doc)
                        } label: {
                            row(doc)
                        }
                    }
                    .onDelete { store.remove(at: $0) }

                    Section {
                        Text("在「文件」App 的「我的 iPhone / 我的 iPad → PadPDF」里，也可以直接拖入 PDF。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.richtext")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.secondary)
            Text("还没有 PDF")
                .font(.headline)
            Text("点右上角的 + 导入，\n或者从「文件」App 把 PDF 拖进 PadPDF 文件夹。")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding(32)
    }

    private func row(_ doc: PDFDoc) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(doc.name)
                .font(.body)
                .lineLimit(1)
            HStack(spacing: 6) {
                Text("\(doc.pageCount) 页")
                if let size = doc.pageSizes.first {
                    Text("·")
                    Text(String(format: "%.1f × %.1f mm",
                                size.width / 72 * 25.4, size.height / 72 * 25.4))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
