import SwiftUI
import PDFKit

struct EditorView: View {
    @EnvironmentObject var store: DocumentStore
    @ObservedObject var doc: PDFDoc
    @StateObject private var pager = Pager()

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                PDFPreview(doc: doc, spec: $doc.spec, pageIndex: $pager.pageIndex)
                    .frame(minWidth: 420)
                Divider()
                pagerBar
            }
            InspectorPanel(doc: doc, pageIndex: $pager.pageIndex)
                .frame(width: 280)
        }
        .onChange(of: doc.spec) { _ in
            doc.applied = false
        }
    }

    private var pagerBar: some View {
        HStack(spacing: 10) {
            Button {
                pager.pageIndex = max(0, pager.pageIndex - 1)
            } label: {
                Image(systemName: "chevron.up")
            }
            .disabled(pager.pageIndex == 0)
            .buttonStyle(.borderless)
            .help("上一页")

            Text("\(pager.pageIndex + 1) / \(doc.pageCount)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 56)

            Button {
                pager.pageIndex = min(doc.pageCount - 1, pager.pageIndex + 1)
            } label: {
                Image(systemName: "chevron.down")
            }
            .disabled(pager.pageIndex >= doc.pageCount - 1)
            .buttonStyle(.borderless)
            .help("下一页")

            Divider().frame(height: 14)

            Text(sizeBefore)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.tertiary)
                .help("原页面尺寸")

            Image(systemName: "arrow.right")
                .font(.caption2)
                .foregroundStyle(.tertiary)

            Text(sizeAfter)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .help("调整后的尺寸")

            if !doc.spec.isIdentity {
                let delta = deltaText
                Text(delta)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(doc.spec.top > 0 || doc.spec.left > 0 ? .green : .orange)
                    .help("相对原页面的变化")
            }

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var currentIndex: Int { min(pager.pageIndex, doc.pageSizes.count - 1) }

    private var sizeBefore: String {
        guard currentIndex >= 0 else { return "" }
        let b = doc.pageSizes[currentIndex]
        return String(format: "%.0f × %.0f", b.width / 72 * 25.4, b.height / 72 * 25.4)
    }

    private var sizeAfter: String {
        guard currentIndex >= 0 else { return "" }
        let b = doc.pageSizes[currentIndex]
        let w = (b.width + doc.spec.left + doc.spec.right) / 72 * 25.4
        let h = (b.height + doc.spec.top + doc.spec.bottom) / 72 * 25.4
        return String(format: "%.1f × %.1f mm", w, h)
    }

    private var deltaText: String {
        let dw = (doc.spec.left + doc.spec.right) / 72 * 25.4
        let dh = (doc.spec.top + doc.spec.bottom) / 72 * 25.4
        return String(format: "(%+.0f × %+.0f)", dw, dh)
    }
}

/// 页码用 ObservableObject 承载（CLT 下 @State 宏插件不可用）
final class Pager: ObservableObject {
    @Published var pageIndex: Int = 0
}

/// PDFKit 预览：连续滚动 + 叠加裁剪框
struct PDFPreview: NSViewRepresentable {
    let doc: PDFDoc
    @Binding var spec: CropSpec
    @Binding var pageIndex: Int

    func makeNSView(context: Context) -> OverlayPDFView {
        let view = OverlayPDFView()
        view.document = PDFDocument(url: doc.url)
        view.configure()

        view.onSpecChange = { newSpec in
            DispatchQueue.main.async {
                if spec != newSpec { spec = newSpec }
            }
        }
        view.onPageChange = { idx in
            DispatchQueue.main.async {
                if pageIndex != idx { pageIndex = idx }
            }
        }
        context.coordinator.view = view
        view.refreshOverlay(spec: spec, refit: true)
        return view
    }

    func updateNSView(_ view: OverlayPDFView, context: Context) {
        if view.document?.documentURL != doc.url {
            view.document = PDFDocument(url: doc.url)
            view.configure()
        }
        view.refreshOverlay(spec: spec)
        if view.currentPageIndex != pageIndex {
            view.go(to: pageIndex)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        weak var view: OverlayPDFView?
    }
}
