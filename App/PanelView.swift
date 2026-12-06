import AppKit
import AsaCore
import SwiftUI

struct PanelView: View {
    @Bindable var model: PanelModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ZStack {
                if model.items.isEmpty {
                    emptyState
                } else if model.tab == .image {
                    shelf
                } else {
                    list
                }
                if let item = model.previewing { PreviewView(model: model, item: item) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
        }
        .frame(width: PanelLayout.size.width, height: PanelLayout.size.height)
        .background(.regularMaterial)
        .onAppear { searchFocused = true }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("検索…", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .focused($searchFocused)
            Picker("", selection: $model.tab) {
                ForEach(PanelTab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 200)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                        ItemRow(model: model, item: item, index: index, selected: index == model.state.selected)
                            .id(item.id)
                            .onTapGesture(count: 2) { model.select(index); model.pickSelected() }
                            .onTapGesture { model.select(index) }
                    }
                }
                .padding(8)
            }
            .onChange(of: model.state.selected) { _, new in
                if model.items.indices.contains(new) { proxy.scrollTo(model.items[new].id) }
            }
        }
    }

    private var shelf: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: PanelLayout.shelfColumns),
                          spacing: 12) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                        ShelfCell(model: model, item: item, index: index, selected: index == model.state.selected)
                            .id(item.id)
                            .onTapGesture(count: 2) { model.select(index); model.pickSelected() }
                            .onTapGesture { model.select(index) }
                    }
                }
                .padding(12)
            }
            .onChange(of: model.state.selected) { _, new in
                if model.items.indices.contains(new) { proxy.scrollTo(model.items[new].id) }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: model.tab == .image ? "photo.on.rectangle" : "doc.on.clipboard")
                .font(.system(size: 36)).foregroundStyle(.tertiary)
            Text(model.query.isEmpty ? "まだ何もコピーされていません" : "見つかりませんでした")
                .foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        Text("⏎ 貼る　⌘1〜9 番号で貼る　⌘P ピン　⌘⌫ 削除　⌘Y 拡大　Tab 切り替え　Esc 閉じる")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.vertical, 8)
    }
}

private struct ItemRow: View {
    let model: PanelModel
    let item: ClipItem
    let index: Int
    let selected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text(index < 9 ? "\(index + 1)" : "")
                .font(.system(size: 11, design: .monospaced)).foregroundStyle(.tertiary)
                .frame(width: 14)
            if item.pinned { Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(.orange) }
            if item.kind == .image, let thumb = model.thumbnail(for: item) {
                Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fit)
                    .frame(height: 40).clipShape(RoundedRectangle(cornerRadius: 4))
                Text("画像").foregroundStyle(.secondary)
            } else {
                Text(String((item.plainText ?? "").prefix(300)).replacingOccurrences(of: "\n", with: " ⏎ "))
                    .lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 8)
            SourceLabel(model: model, item: item)
        }
        .font(.system(size: 14))
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(selected ? Color.accentColor.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
    }
}

private struct ShelfCell: View {
    let model: PanelModel
    let item: ClipItem
    let index: Int
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topLeading) {
                if let thumb = model.thumbnail(for: item) {
                    Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, minHeight: 140, maxHeight: 140)
                } else {
                    Rectangle().fill(.quaternary).frame(height: 140)
                }
                if item.pinned {
                    Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(.orange).padding(6)
                }
            }
            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
            HStack {
                Text(index < 9 ? "\(index + 1)" : "").font(.system(size: 11, design: .monospaced))
                Text(DateLabel.text(for: item.lastCopiedAt)).font(.system(size: 12))
                Spacer()
            }
            .foregroundStyle(.secondary)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 3))
        .contentShape(Rectangle())
    }
}

private struct SourceLabel: View {
    let model: PanelModel
    let item: ClipItem

    var body: some View {
        HStack(spacing: 4) {
            if let app = model.sourceApp(item.sourceAppBundleID) {
                Image(nsImage: app.icon).resizable().frame(width: 14, height: 14)
                Text(app.name).lineLimit(1)
            }
            Text(DateLabel.text(for: item.lastCopiedAt))
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .fixedSize()
    }
}

private struct PreviewView: View {
    let model: PanelModel
    let item: ClipItem

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Group {
                if item.kind == .image, let image = model.fullImage(for: item) {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                } else {
                    ScrollView {
                        Text(item.plainText ?? "").font(.system(size: 14)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(20)
        }
    }
}

enum DateLabel {
    /// 今日は時刻、昨日は「昨日 時刻」、それ以前は月日
    static func text(for date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) { return "今日 \(time)" }
        if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: y) {
            return "昨日 \(time)"
        }
        return date.formatted(.dateTime.month().day())
    }
}
