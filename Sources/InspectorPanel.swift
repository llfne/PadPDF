import SwiftUI
import PDFKit

struct InspectorPanel: View {
    @ObservedObject var doc: PDFDoc
    @Binding var pageIndex: Int
    @EnvironmentObject var store: DocumentStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                marginSection
                Divider()
                actionSection
                Divider()
                scopeSection
                Divider()
                unifySection
                Divider()
                statusSection
            }
            .padding(14)
        }
        .background(.background)
    }

    // MARK: 边距

    private var marginSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("边距调整 · mm")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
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
            Text("正数 = 加白边，负数 = 裁掉")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text("当前 " + sizeLabel)
                .font(.callout.monospacedDigit())
        }
    }

    // MARK: 快捷操作

    private var actionSection: some View {
        VStack(spacing: 6) {
            Button("本页内容") { fitToContent(current: true) }
                .frame(maxWidth: .infinity)
            Button("全书内容") { fitToContent(current: false) }
                .frame(maxWidth: .infinity)
            HStack(spacing: 6) {
                Button("对称") {
                    let v = max(doc.spec.top, doc.spec.right,
                                doc.spec.bottom, doc.spec.left)
                    doc.spec = CropSpec.uniform(v)
                }
                Button("归零") { doc.spec = CropSpec() }
            }
            .frame(maxWidth: .infinity)
        }
        .controlSize(.regular)
    }

    // MARK: 应用范围

    private var scopeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("应用到")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Picker("", selection: $store.scope) {
                ForEach(ExportScope.allCases) { s in
                    Text(s.rawValue).tag(s)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if store.scope == .range {
                TextField("1-3,7", text: $store.pageRange)
                    .textFieldStyle(.roundedBorder)
                Text("共 \(doc.pageCount) 页")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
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
                Text("导出时先把每页设为该尺寸，再套用边距")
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
            if !store.docs.isEmpty {
                Button("批量导出…") { store.showBatchSheet = true }
                    .font(.caption)
            }
        }
    }

    // MARK: 辅助

    private var sizeLabel: String {
        let idx = min(max(pageIndex, 0), doc.pageSizes.count - 1)
        guard idx >= 0 else { return "—" }
        let base = doc.pageSizes[idx]
        let w = (base.width + doc.spec.left + doc.spec.right) / 72 * 25.4
        let h = (base.height + doc.spec.top + doc.spec.bottom) / 72 * 25.4
        return String(format: "%.1f × %.1f mm", w, h)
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
            .frame(width: 70)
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
