import SwiftUI
import PDFKit

struct EditorView: View {
    @EnvironmentObject var store: DocumentStore
    @ObservedObject var doc: PDFDoc

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                PDFPreview(doc: doc, spec: $doc.spec, pageIndex: $doc.pageIndex,
                           adjusting: store.operation == .adjust)
                    .frame(minWidth: 420)
                Divider()
                pagerBar
            }
            InspectorPanel(doc: doc, pageIndex: $doc.pageIndex)
                .frame(width: 296)
        }
        .onChange(of: doc.spec) { _ in
            doc.applied = false
        }
    }

    private var pagerBar: some View {
        HStack(spacing: 10) {
            Button {
                doc.pageIndex = max(0, doc.pageIndex - 1)
            } label: {
                Image(systemName: "chevron.up")
            }
            .disabled(doc.pageIndex == 0)
            .buttonStyle(.borderless)
            .help("上一页")

            Text("\(doc.pageIndex + 1) / \(doc.pageCount)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 56)

            Button {
                doc.pageIndex = min(doc.pageCount - 1, doc.pageIndex + 1)
            } label: {
                Image(systemName: "chevron.down")
            }
            .disabled(doc.pageIndex >= doc.pageCount - 1)
            .buttonStyle(.borderless)
            .help("下一页")

            Divider().frame(height: 14)

            if store.operation == .adjust {
                Text(sizeBefore).font(.caption.monospacedDigit())
                Image(systemName: "arrow.right").font(.caption2)
                Text(sizeAfter).font(.callout.monospacedDigit())
                    .help("边距预览尺寸")
            } else {
                Text("原稿预览").font(.caption)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var currentIndex: Int { min(doc.pageIndex, doc.pageSizes.count - 1) }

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

}

/// PDFKit 预览：连续滚动 + 叠加裁剪框
struct PDFPreview: NSViewRepresentable {
    let doc: PDFDoc
    @Binding var spec: CropSpec
    @Binding var pageIndex: Int

    let adjusting: Bool

    func makeNSView(context: Context) -> OverlayPDFView {
        let view = OverlayPDFView()
        view.document = PDFDocument(url: doc.url)
        view.configure()

        view.onSpecChange = { newSpec in
            DispatchQueue.main.async {
                if spec != newSpec { spec = newSpec }
            }
        }
        let coordinator = context.coordinator
        view.onPageChange = { [weak view] index in
            DispatchQueue.main.async {
                // PDFKit may report intermediate pages while it lays out or scrolls.
                guard let view, view.currentPageIndex == index,
                      coordinator.pageIndex == pageIndex, pageIndex != index else { return }
                coordinator.pageIndex = index
                pageIndex = index
            }
        }
        view.showsAdjustment = adjusting
        view.refreshOverlay(spec: spec, refit: true)
        return view
    }

    func updateNSView(_ view: OverlayPDFView, context: Context) {
        let coordinator = context.coordinator
        // EditorView has the document's identity. Only navigate on an explicit change
        // to the binding, so an inspector refresh cannot rewind a scroll in progress.
        if coordinator.pageIndex != pageIndex {
            coordinator.pageIndex = pageIndex
            if view.currentPageIndex != pageIndex { view.go(to: pageIndex) }
        }
        view.showsAdjustment = adjusting
        view.refreshOverlay(spec: adjusting ? spec : CropSpec())
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var pageIndex: Int?
    }
}
