import SwiftUI
import PDFKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: DocumentStore

    @State private var dropTarget = false

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 236, max: 320)
        } detail: {
            if let doc = store.current {
                EditorView(doc: doc).id(doc.id)
            } else {
                EmptyStateView(highlighted: dropTarget)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    store.exportCurrent()
                } label: {
                    Label("导出当前", systemImage: "square.and.arrow.down")
                }
                .disabled(store.current == nil || store.isBusy)
                .keyboardShortcut("e")
                .help("只导出当前文件")

                Button {
                    store.presentBatch()
                } label: {
                    Label("批量导出", systemImage: "square.stack.3d.up")
                }
                .disabled(store.selectedDocs.isEmpty || store.isBusy)
                .keyboardShortcut("B")
                .help("一次处理多个文件")
            }
        }
        .sheet(isPresented: $store.showBatchSheet) {
            BatchSheet()
                .environmentObject(store)
        }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $dropTarget) { providers in
            handleDrop(providers)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, url.pathExtension.lowercased() == "pdf" else { return }
                Task { @MainActor in store.add(urls: [url]) }
            }
        }
        return true
    }
}

struct EmptyStateView: View {
    @EnvironmentObject var store: DocumentStore

    let highlighted: Bool

    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 78, height: 78)
                .accessibilityHidden(true)
            Text("打开 PDF 文档")
                .font(.system(size: 28, weight: .semibold, design: .rounded))
            Text("拖入一个或多个文件，调整版面或提取页面。")
                .foregroundStyle(.secondary)
            Button { store.presentOpenPanel() } label: {
                Label("选择 PDF…", systemImage: "folder")
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            if store.statusIsError {
                Label(store.status, systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
            }
        }
        .padding(44)
        .frame(maxWidth: 500)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(highlighted ? Color.accentColor : .secondary.opacity(0.3),
                              style: StrokeStyle(lineWidth: highlighted ? 2 : 1, dash: [6, 5]))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

}

struct SidebarView: View {
    @EnvironmentObject var store: DocumentStore

    private var allSelected: Bool {
        !store.docs.isEmpty && store.docs.allSatisfy { $0.selected }
    }

    var body: some View {
        List(selection: $store.selection) {
            Section {
                ForEach(store.docs) { doc in
                    DocRow(doc: doc)
                        .tag(doc.id)
                        .contextMenu {
                            Button("移除", role: .destructive) { store.remove(doc) }
                        }
                }
            } header: {
                HStack {
                    Text("文档队列")
                    Spacer()
                    if !store.docs.isEmpty {
                        Button(allSelected ? "全不选" : "全选") {
                            store.selectAll(!allSelected)
                        }
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                Button {
                    store.presentOpenPanel()
                } label: {
                    Label("添加文件", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }

                if !store.docs.isEmpty {
                    HStack(spacing: 8) {
                        Text("已选 \(store.selectedDocs.count) / \(store.docs.count)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .padding([.horizontal, .bottom], 10)
            .background(.bar)
        }
        .navigationTitle("PadPDF")
    }
}

struct DocRow: View {
    @ObservedObject var doc: PDFDoc
    @EnvironmentObject var store: DocumentStore

    var body: some View {
        HStack(spacing: 8) {
            Button {
                store.toggleSelection(doc)
            } label: {
                Image(systemName: doc.selected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(doc.selected ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(doc.selected ? "取消勾选 " + doc.name : "勾选 " + doc.name)
            .help(doc.selected ? "取消选择" : "选中")

            Image(systemName: doc.applied ? "checkmark.circle.fill" : "doc.richtext")
                .font(.title3)
                .foregroundStyle(doc.applied ? Color.green : Color.accentColor)
                .frame(width: 30, height: 36)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 1) {
                Text(doc.name).lineLimit(1)
                HStack(spacing: 4) {
                    Text("\(doc.pageCount) 页")
                    if !doc.spec.isIdentity {
                        Text("·")
                        Text(marginSummary(doc.spec))
                    }
                }
                .font(.caption2)
                .foregroundStyle(doc.spec.isIdentity ? .tertiary : .secondary)
                .lineLimit(1)
            }
            Spacer()
        }
        .padding(.vertical, 5)
    }

    private func marginSummary(_ s: CropSpec) -> String {
        let mm = { (v: Double) in String(format: "%+.1f", v / 72 * 25.4) }
        if s.top == s.right && s.right == s.bottom && s.bottom == s.left {
            return "四边 " + mm(s.top) + "mm"
        }
        return [("上", s.top), ("右", s.right), ("下", s.bottom), ("左", s.left)]
            .filter { $0.1 != 0 }
            .map { $0.0 + mm($0.1) + " mm" }
            .joined(separator: " · ")
    }
}
