import SwiftUI
import AppKit

/// 批量导出面板：勾选文件 → 设置参数 → 一次导出，带进度
struct BatchSheet: View {
    @EnvironmentObject var store: DocumentStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if store.isBusy || (store.progress?.finished == true) {
                progressView
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Picker("处理方式", selection: $store.operation) {
                            ForEach(PageOperation.allCases) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        if store.operation == .adjust {
                            marginMode
                        } else {
                            Text("每个勾选的文档分别生成一份只含选中页的 PDF。")
                                .foregroundStyle(.secondary)
                        }
                        Divider()
                        fileList
                        Divider()
                        settings
                        Divider()
                        outputSection
                        if store.statusIsError { Text(store.status).foregroundStyle(.red) }
                    }
                    .padding(18)
                }
            }

            Divider()
            footer
        }
        .frame(width: 640, height: 680)
    }

    // MARK: 头部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("批量导出")
                    .font(.title3.weight(.semibold))
                Text("为选中的文档分别生成副本")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("全选") { store.selectAll(true) }
                .buttonStyle(.link)
                .help("勾选全部文件")
            Button("全不选") { store.selectAll(false) }
                .buttonStyle(.link)
                .help("取消勾选全部文件")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    // MARK: 边距模式（关键）

    private var marginMode: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("边距来源")
                .font(.callout.weight(.medium))

            Toggle(isOn: $store.syncMarginsFromCurrent) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("使用当前文件的边距")
                    Text("所有选中文件都按「\(store.current?.name ?? "当前文件")」的边距处理")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .help("开启后，当前文件设成「右 +10 cm」，其他所有选中文件也会右 +10 cm")

            if store.syncMarginsFromCurrent {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                    Text(marginDescription)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 2)
            }

            Text("边距按毫米计算，原样套用到每一页。不同页面尺寸互不影响——A4 和 B5 各自加同样的毫米数。")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var marginDescription: String {
        guard let s = store.current?.spec else { return "—" }
        let mm = { (v: Double) in String(format: "%.1f", v / 72 * 25.4) }
        if s.isIdentity { return "当前文件尚未设置边距（0 mm）" }
        if s.top == s.right && s.right == s.bottom && s.bottom == s.left {
            let v = s.top / 72 * 25.4
            return v > 0 ? "四边各加 \(mm(s.top)) mm 白边"
                         : "四边各裁 \(mm(abs(s.top))) mm"
        }
        return "上 \(mm(s.top)) · 右 \(mm(s.right)) · 下 \(mm(s.bottom)) · 左 \(mm(s.left)) mm"
    }

    private func syncLabel(_ doc: PDFDoc) -> String {
        if store.syncMarginsFromCurrent { return "同步" }
        return doc.spec.isIdentity ? "默认" : "已设"
    }

    private func syncColor(_ doc: PDFDoc) -> Color {
        if store.syncMarginsFromCurrent { return .green }
        return doc.spec.isIdentity ? Color.secondary.opacity(0.5) : .green
    }

    // MARK: 文件列表

    private var fileList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("选择文件")
                    .font(.callout.weight(.medium))
                Spacer()
                Text("\(store.selectedDocs.count) / \(store.docs.count) 已选")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if store.docs.isEmpty {
                Text("还没有载入文件")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 0) {
                    ForEach(store.docs) { doc in
                        HStack(spacing: 8) {
                            Button {
                                store.toggleSelection(doc)
                            } label: {
                                Image(systemName: doc.selected ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(doc.selected ? Color.accentColor : .secondary)
                            }
                            .buttonStyle(.plain)

                            Text(doc.name)
                                .lineLimit(1)
                            if doc.id == store.current?.id {
                                Text("当前")
                                    .font(.caption2)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                                    .foregroundStyle(Color.accentColor)
                            }
                            Spacer()
                            Text("\(doc.pageCount) 页")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(store.operation == .adjust ? syncLabel(doc) : "")
                                .font(.caption2)
                                .foregroundStyle(syncColor(doc))
                                .frame(width: 30, alignment: .trailing)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(doc.selected ? Color.accentColor.opacity(0.06) : Color.clear)

                        if doc.id != store.docs.last?.id {
                            Divider().padding(.leading, 10)
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))
            }
        }
    }

    // MARK: 参数

    private var settings: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("导出设置")
                .font(.callout.weight(.medium))

            HStack(spacing: 10) {
                Text("页面范围")
                    .frame(width: 70, alignment: .leading)
                    .foregroundStyle(.secondary)
                Picker("", selection: $store.scope) {
                    ForEach(ExportScope.allCases) { s in
                        Text(s.rawValue).tag(s)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 110)
                .help("只处理整份文档、当前页，还是指定页码")

                if store.scope == .range {
                    TextField("1-3,7", text: $store.pageRange)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 100)
                        .help("支持 1-3,7 这种写法")
                }
            }

            if store.scope == .current {
                Text("使用各文档上次浏览的页码，尚未翻阅的文档使用第 1 页。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if store.operation == .adjust {
                HStack(spacing: 10) {
                    Text("页面尺寸")
                        .frame(width: 70, alignment: .leading)
                        .foregroundStyle(.secondary)
                    Toggle("统一为", isOn: $store.unifyEnabled)
                        .help("把所有页面设成同一尺寸")
                    Picker("", selection: $store.unifySizeIndex) {
                        ForEach(Array(DocumentStore.presets.enumerated()), id: \.offset) { i, p in
                            Text(p.0).tag(i)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 100)
                    .disabled(!store.unifyEnabled)
                    Spacer()
                }
            }

            HStack(spacing: 10) {
                Text("文件名")
                    .frame(width: 70, alignment: .leading)
                    .foregroundStyle(.secondary)
                TextField("_cropped", text: $store.suffix)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 130)
                    .help("加在原文件名后面的部分")
                Text("如 报告\(store.suffix).pdf")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: 输出位置

    private var outputSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("输出位置")
                .font(.callout.weight(.medium))
            HStack(spacing: 10) {
                Text(store.outputFolder.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("更改…") { store.chooseOutputFolder() }
            }
            HStack(spacing: 10) {
                Button("在 Finder 中打开") { store.revealOutputFolder() }
                    .font(.caption)
                Text("重名不覆盖，自动加 -2、-3")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: 进度

    private var progressView: some View {
        VStack(spacing: 16) {
            Spacer()
            if let p = store.progress {
                if p.finished {
                    Image(systemName: p.failed.isEmpty ? "checkmark.circle" : "exclamationmark.triangle")
                        .font(.system(size: 40, weight: .thin))
                        .foregroundStyle(p.failed.isEmpty ? .green : .orange)
                    Text(p.failed.isEmpty
                         ? "已导出 \(p.succeeded.count) 个文件"
                         : "\(p.succeeded.count) 个成功，\(p.failed.count) 个失败")
                        .font(.headline)
                    if !p.failed.isEmpty {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(p.failed, id: \.self) { f in
                                    Text(f).font(.caption).foregroundStyle(.red)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(height: 80)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 6)
                            .fill(Color(nsColor: .textBackgroundColor)))
                    }
                } else {
                    ProgressView(value: p.fraction) {
                        Text("正在导出 \(min(p.done + 1, p.total)) / \(p.total)")
                            .font(.callout)
                    } currentValueLabel: {
                        Text(p.currentName).font(.caption).foregroundStyle(.secondary)
                    }
                    .progressViewStyle(.linear)
                    .padding(.horizontal, 40)
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }

    // MARK: 底部

    private var footer: some View {
        HStack {
            if let p = store.progress, p.finished, !p.succeeded.isEmpty {
                Button("在 Finder 中显示") { store.revealOutputFolder() }
            }
            Spacer()
            if store.progress?.finished == true {
                Button("完成") {
                    store.progress = nil
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            } else {
                Button("取消") { dismiss() }
                    .disabled(store.isBusy)
                Button("开始导出") { store.exportSelected() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(store.selectedDocs.isEmpty || store.isBusy)
                    .help("按上面的设置导出所有勾选的文件")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
}
