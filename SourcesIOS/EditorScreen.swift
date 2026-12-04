import SwiftUI
import PDFKit

/// 预览 + 边距面板。iPhone 上纵向堆叠，iPad 上左右分栏。
struct EditorScreen: View {
    @ObservedObject var doc: PDFDoc
    @EnvironmentObject var store: IOSDocumentStore

    @State private var pageIndex = 0
    @State private var spec = CropSpec()
    @State private var operation: PageOperation = .adjust
    @State private var scope: ExportScope = .all
    @State private var rangeText = ""
    @State private var unify = false
    @State private var unifyIndex = 0

    @State private var isExporting = false
    @State private var exportedURL: ExportedFile?

    @State private var errorText: String?

    var body: some View {
        GeometryReader { geo in
            if geo.size.width > 700 {
                HStack(spacing: 0) {
                    preview
                    Divider()
                    ScrollView { panel.padding(16) }
                        .frame(width: 320)
                }
            } else {
                VStack(spacing: 0) {
                    preview
                    Divider()
                    ScrollView { panel.padding(16) }
                        .frame(maxHeight: 300)
                }
            }
        }
        .navigationTitle(doc.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    exportNow()
                } label: {
                    if isExporting {
                        ProgressView()
                    } else {
                        Text("导出")
                    }
                }
                .disabled(isExporting || selectedPages == nil)
            }
        }
        .sheet(item: $exportedURL) { item in
            ShareSheet(url: item.url)
        }
        .alert("导出失败", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好") { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
        .onAppear { spec = doc.spec }
        .onChange(of: spec) { doc.spec = $0 }
    }

    // MARK: 预览

    private var selectedPages: IndexSet? {
        try? scope.indices(total: doc.pageCount, current: pageIndex, range: rangeText)
    }

    private var preview: some View {
        PDFPagePreview(url: doc.url, pageIndex: $pageIndex, spec: operation == .adjust ? spec : CropSpec())
            .background(Color(uiColor: .secondarySystemBackground))
            .overlay(alignment: .bottom) { pageBar }
    }

    private var pageBar: some View {
        HStack {
            Button { pageIndex = max(0, pageIndex - 1) } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(pageIndex == 0)

            Spacer()

            Text("\(pageIndex + 1) / \(doc.pageCount)")
                .font(.footnote.monospacedDigit())

            Spacer()

            Button { pageIndex = min(doc.pageCount - 1, pageIndex + 1) } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(pageIndex >= doc.pageCount - 1)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    // MARK: 面板

    private var panel: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("页面工具", selection: $operation) {
                ForEach(PageOperation.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if operation == .adjust {
                marginSection
                actionSection
                unifySection
                Divider()
            } else {
                Label("另存选中页的正文与图像。书签、表单及批注不会复制。", systemImage: "doc.on.doc")
                    .font(.subheadline)
            }
            scopeSection
            if !store.status.isEmpty {
                Text(store.status)
                    .font(.caption)
                    .foregroundStyle(store.statusIsError ? .red : .secondary)
            }
        }
    }

    private var marginSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("边距调整 · mm")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                marginField("上", get: { spec.top }, set: { spec.top = $0 })
                marginField("右", get: { spec.right }, set: { spec.right = $0 })
                marginField("下", get: { spec.bottom }, set: { spec.bottom = $0 })
                marginField("左", get: { spec.left }, set: { spec.left = $0 })
            }
            Text("正数 = 加白边，负数 = 裁掉")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func marginField(_ title: String, get: @escaping () -> Double,
                             set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField("0.0", value: Binding(
                get: { get() / 72 * 25.4 },
                set: { set($0 / 25.4 * 72) }
            ), format: .number.precision(.fractionLength(1)))
            .accessibilityLabel(title + "边距，毫米")
            .keyboardType(.numbersAndPunctuation)
            .multilineTextAlignment(.trailing)
            .textFieldStyle(.roundedBorder)
        }
    }

    private var actionSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button("本页内容") { fitToContent(current: true) }
                Button("全书内容") { fitToContent(current: false) }
            }
            HStack(spacing: 8) {
                Button("对称") {
                    let v = max(spec.top, spec.right, spec.bottom, spec.left)
                    spec = CropSpec.uniform(v)
                }
                Button("归零") { spec = CropSpec() }
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(maxWidth: .infinity)
    }

    private var scopeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("应用到")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Picker("页面范围", selection: $scope) {
                ForEach(ExportScope.allCases) { s in
                    Text(s.rawValue).tag(s)
                }
            }
            .pickerStyle(.menu)

            if scope == .range {
                TextField("1-3,7", text: $rangeText)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numbersAndPunctuation)
            }
            if let pages = selectedPages {
                Text("选中 \(pages.count) / \(doc.pageCount) 页")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Label("请选择文档内有效的页码", systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.red)
            }
        }
    }

    private var unifySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("统一页面尺寸", isOn: $unify)
            if unify {
                Picker("", selection: $unifyIndex) {
                    ForEach(Array(IOSDocumentStore.presets.enumerated()), id: \.offset) { i, p in
                        Text(p.0).tag(i)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
        }
    }

    // MARK: 动作

    private func fitToContent(current: Bool) {
        guard let pdf = PDFDocument(url: doc.url) else { return }
        let indices: [Int] = current ? [pageIndex] : Array(0..<doc.pageCount)
        var minLeft = Double.infinity, minTop = Double.infinity
        var minRight = Double.infinity, minBottom = Double.infinity

        for i in indices {
            guard let page = pdf.page(at: i) else { continue }
            let box = page.bounds(for: .cropBox)
            guard let ink = page.inkBounds() else { continue }
            minLeft = min(minLeft, ink.minX - box.minX)
            minTop = min(minTop, box.maxY - ink.maxY)
            minRight = min(minRight, box.maxX - ink.maxX)
            minBottom = min(minBottom, ink.minY - box.minY)
        }
        guard minLeft.isFinite else { return }
        spec = CropSpec(top: -minTop, right: -minRight, bottom: -minBottom, left: -minLeft)
    }

    private func exportNow() {
        let total = doc.pageCount
        let indices: IndexSet
        do {
            indices = try scope.indices(total: total, current: pageIndex, range: rangeText)
        } catch {
            errorText = error.localizedDescription
            return
        }
        isExporting = true
        let preset = IOSDocumentStore.presets[unifyIndex]
        let paper = unify ? TargetSize(width: preset.1 / 25.4 * 72, height: preset.2 / 25.4 * 72) : nil
        let export = PageExport(operation: operation, indices: indices, margins: spec, paper: paper)
        let source = doc.url
        let dst = IOSDocumentStore.uniqueURL(in: source.deletingLastPathComponent(),
                                             base: source.deletingPathExtension().lastPathComponent,
                                             suffix: operation.suffix)

        Task {
            do {
                _ = try await Task.detached(priority: .userInitiated) {
                    try export.write(from: source, to: dst)
                }.value
                store.registerExport(dst)
                exportedURL = ExportedFile(url: dst)
                store.setStatus("已生成 \(dst.lastPathComponent)")
            } catch {
                errorText = error.localizedDescription
            }
            isExporting = false
        }
    }
}

private struct ExportedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
