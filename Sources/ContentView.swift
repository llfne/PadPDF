import SwiftUI
import PDFKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: DocumentStore

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 236, max: 320)
        } detail: {
            if let doc = store.current {
                EditorView(doc: doc)
            } else {
                EmptyStateView()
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
                    store.showBatchSheet = true
                } label: {
                    Label("批量导出", systemImage: "square.stack.3d.up")
                }
                .disabled(store.selectedDocs.isEmpty || store.isBusy)
                .keyboardShortcut("b")
                .help("一次处理多个文件")
            }
        }
        .sheet(isPresented: $store.showBatchSheet) {
            BatchSheet()
                .environmentObject(store)
        }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: nil) { providers in
            handleDrop(providers)
            return true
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

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.badge.plus")
                .font(.system(size: 44, weight: .thin))
                .foregroundStyle(.tertiary)
            Text("把 PDF 拖进来")
                .font(.title3)
            Button("选择文件…") { store.presentOpenPanel() }
                .buttonStyle(.borderedProminent)
            Text("只改页面框，不重新渲染内容")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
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
                    Text("文件")
                    Spacer()
                    Button(allSelected ? "全不选" : "全选") {
                        store.selectAll(!allSelected)
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                        Button("导出选中") { store.showBatchSheet = true }
                            .font(.caption)
                            .disabled(store.selectedDocs.isEmpty || store.isBusy)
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
                doc.selected.toggle()
            } label: {
                Image(systemName: doc.selected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(doc.selected ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .help(doc.selected ? "取消选择" : "选中")

            Image(systemName: doc.applied ? "checkmark.circle.fill" : "doc")
                .foregroundStyle(doc.applied ? .green : .secondary)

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
        .padding(.vertical, 2)
    }

    private func marginSummary(_ s: CropSpec) -> String {
        let mm = { (v: Double) in String(format: "%+.1f", v / 72 * 25.4) }
        if s.top == s.right && s.right == s.bottom && s.bottom == s.left {
            return "四边 " + mm(s.top) + "mm"
        }
        return "上\(mm(s.top)) 右\(mm(s.right)) 下\(mm(s.bottom)) 左\(mm(s.left))"
    }
}
