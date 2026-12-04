import SwiftUI
import PDFKit

struct InspectorPanel: View {
    @ObservedObject var doc: PDFDoc
    @Binding var pageIndex: Int
    @EnvironmentObject var store: DocumentStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text("页面工具").font(.title2.weight(.semibold))
                Picker("页面工具", selection: $store.operation) {
                    ForEach(PageOperation.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .padding(16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if store.operation == .adjust {
                        toolGroup("页边距", image: "crop") {
                            marginSection
                            actionSection
                        }
                        toolGroup("纸张尺寸", image: "aspectratio") { unifySection }
                    } else {
                        toolGroup("提取原稿", image: "doc.on.doc") {
                            Text("按原文顺序另存选中页的正文与图像。书签、表单及批注不会复制。")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    toolGroup("页面范围", image: "list.number") { scopeSection }
                }.padding(14)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button { store.chooseOutputFolder() } label: {
                        Label(store.outputFolder.lastPathComponent, systemImage: "folder")
                            .lineLimit(1)
                    }
                    .buttonStyle(.link)
                    .help("更改输出文件夹：" + store.outputFolder.path)
                    Spacer()
                    if store.progress?.succeeded.isEmpty == false {
                        Button("在访达中显示") { store.revealOutputFolder() }
                            .buttonStyle(.link)
                    }
                }
                .font(.caption)
                statusSection
                Button {
                    store.exportCurrent()
                } label: {
                    Label(store.operation == .adjust ? "导出调整后的 PDF" : "导出提取的页面",
                          systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .disabled(store.isBusy || (try? selectedPages()) == nil)
            }.padding(14)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func toolGroup<Content: View>(_ title: String, image: String,
                                         @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text(title).font(.headline)
            } icon: {
                Image(systemName: image).foregroundStyle(Color.accentColor)
            }
            content()
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.secondary.opacity(0.15)) }
    }

    private func selectedPages() throws -> IndexSet {
        try store.scope.indices(total: doc.pageCount, current: pageIndex, range: store.pageRange)
    }

    // MARK: 边距

    private var marginSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                GridRow {
                    marginField("上", get: { doc.spec.top }, set: { doc.spec.top = $0 })
                    marginField("右", get: { doc.spec.right }, set: { doc.spec.right = $0 })
                }
                GridRow {
                    marginField("下", get: { doc.spec.bottom }, set: { doc.spec.bottom = $0 })
                    marginField("左", get: { doc.spec.left }, set: { doc.spec.left = $0 })
                }
            }
            Text("单位 mm · 正数加白边，负数裁切")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: 快捷操作

    private var actionSection: some View {
        HStack {
            Menu("贴合内容") {
                Button("按本页内容") { fitToContent(current: true) }
                Button("按全书内容") { fitToContent(current: false) }
            }
            Button("对称") {
                doc.spec = .uniform(max(doc.spec.top, doc.spec.right, doc.spec.bottom, doc.spec.left))
            }
            Button("归零") { doc.spec = CropSpec() }
        }
    }

    // MARK: 应用范围

    private var scopeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("应用到", selection: $store.scope) {
                ForEach(ExportScope.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.menu)
            if store.scope == .range {
                TextField("1-3,7", text: $store.pageRange)
                    .textFieldStyle(.roundedBorder)
            }
            if let pages = try? selectedPages() {
                Text("选中 \(pages.count) / \(doc.pageCount) 页")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            } else {
                Label("请填写文档内有效的页码", systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.red)
            }
        }
    }

    // MARK: 统一尺寸

    private var unifySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("统一页面尺寸", isOn: $store.unifyEnabled)
                .font(.callout)
            if store.unifyEnabled {
                Picker("", selection: $store.unifySizeIndex) {
                    ForEach(Array(DocumentStore.presets.enumerated()), id: \.offset) { i, p in
                        Text(p.0).tag(i)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                Text("导出时对选中页先统一纸张，再调整边距。预览仅显示边距。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 状态

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !store.status.isEmpty {
                Text(store.status)
                    .font(.caption)
                    .foregroundStyle(store.statusIsError ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func marginField(_ title: String, get: @escaping () -> Double,
                             set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 5) {
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: 16, alignment: .leading)
            TextField("0.0", value: Binding(
                get: { get() / 72 * 25.4 },
                set: { set($0 / 25.4 * 72) }
            ), format: .number.precision(.fractionLength(1)))
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(title + "边距，毫米")
            .multilineTextAlignment(.trailing)
        }
    }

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
        doc.spec = CropSpec(top: -minTop, right: -minRight,
                            bottom: -minBottom, left: -minLeft)
        doc.applied = false
    }
}
