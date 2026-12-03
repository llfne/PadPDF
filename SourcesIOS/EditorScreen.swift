import SwiftUI
import PDFKit

/// 预览 + 边距面板。iPhone 上纵向堆叠，iPad 上左右分栏。
struct EditorScreen: View {
    @ObservedObject var doc: PDFDoc
    @EnvironmentObject var store: IOSDocumentStore

    @State private var pageIndex = 0
    @State private var spec = CropSpec()
    @State private var scope: ExportScope = .all
    @State private var rangeText = ""
    @State private var unify = false
    @State private var unifyIndex = 0

    @State private var isExporting = false
    @State private var exportedURL: URL?
    @State private var showShare = false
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
                .disabled(isExporting)
            }
        }
        .sheet(isPresented: $showShare) {
            if let url = exportedURL {
                ShareSheet(url: url)
            }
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

    private var preview: some View {
        PDFPagePreview(url: doc.url, pageIndex: $pageIndex, spec: spec)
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
            marginSection
            Divider()
            actionSection
            Divider()
            scopeSection
            Divider()
            unifySection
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
            Picker("", selection: $scope) {
                ForEach(ExportScope.allCases) { s in
                    Text(s.rawValue).tag(s)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if scope == .range {
                TextField("1-3,7", text: $rangeText)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numbersAndPunctuation)
                Text("共 \(doc.pageCount) 页")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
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
        isExporting = true
        let total = doc.pageCount
        var indices: [Int]
        switch scope {
        case .all: indices = Array(0..<total)
        case .current: indices = [pageIndex]
        case .range: indices = IOSDocumentStore.parseRange(rangeText, total: total)
        }
        if indices.isEmpty { indices = Array(0..<total) }

        let preset = unify ? IOSDocumentStore.presets[min(unifyIndex, IOSDocumentStore.presets.count - 1)] : nil
        let theSpec = spec
        let theDoc = doc

        Task {
            do {
                let url = try await Task.detached(priority: .userInitiated) {
                    try IOSDocumentStore.exportStatic(doc: theDoc, spec: theSpec,
                                                      indices: indices,
                                                      unify: preset != nil, preset: preset)
                }.value
                exportedURL = url
                showShare = true
                store.setStatus("已生成 \(url.lastPathComponent)")
            } catch {
                errorText = error.localizedDescription
            }
            isExporting = false
        }
    }
}

extension IOSDocumentStore {
    /// 给后台 Task 用的静态入口（实例方法被 @MainActor 隔离）
    nonisolated static func exportStatic(doc: PDFDoc, spec: CropSpec, indices: [Int],
                                         unify: Bool, preset: (String, Double, Double)?) throws -> URL {
        let folder = doc.url.deletingLastPathComponent()
        let base = doc.url.deletingPathExtension().lastPathComponent
        let dst = uniqueURL(in: folder, base: base, suffix: "_cropped")
        try cloneOrCopy(src: doc.url, dst: dst)

        if unify, let p = preset {
            let target = TargetSize(width: p.1 / 25.4 * 72, height: p.2 / 25.4 * 72)
            try PDFWriter.unifySizes(src: dst, dst: dst, target: target, inPlace: true)
        }
        if !spec.isIdentity {
            var perPage: [Int: CropSpec] = [:]
            for i in indices { perPage[i] = spec }
            try PDFWriter.applyMargins(src: dst, dst: dst, specs: perPage)
        }
        return dst
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
