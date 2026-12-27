//
//  SeriesPickerSheet.swift
//  Plalog
//
//  文字入力で絞り込めるシリーズ選択画面
//

import SwiftUI

struct SeriesPickerSheet: View {
    let selection: String
    /// 指定すると、そのメーカーのシリーズだけを表示する
    var maker: String? = nil
    /// 選択解除ボタンの文言（空文字を返す）
    var clearLabel: String = "すべて"
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var themeManager = ThemeManager.shared
    @ObservedObject private var dataManager = CSVDataManager.shared
    @State private var searchText = ""
    @State private var options: [SeriesOption] = []

    var body: some View {
        let sections = SeriesCatalog.sections(from: options, query: searchText)

        NavigationStack {
            List {
                if searchText.isEmpty {
                    Button { choose("") } label: {
                        row(title: clearLabel, count: nil, isSelected: selection.isEmpty)
                    }
                }
                ForEach(sections, id: \.group) { section in
                    Section(section.group.title) {
                        ForEach(section.options) { option in
                            Button { choose(option.name) } label: {
                                row(title: option.name, count: option.count, isSelected: option.name == selection)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if dataManager.isLoading && options.isEmpty {
                    ProgressView("データを読み込み中...")
                } else if sections.isEmpty {
                    if searchText.isEmpty {
                        ContentUnavailableView("シリーズの登録がありません", systemImage: "square.stack.3d.up.slash")
                    } else {
                        ContentUnavailableView.search(text: searchText)
                    }
                }
            }
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "シリーズを絞り込む (例: ガンダム)"
            )
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .navigationTitle(maker.map { "シリーズ（\($0)）" } ?? "シリーズ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
            }
        }
        .task(id: dataManager.isLoading) {
            await dataManager.ensureDataLoaded()
            options = dataManager.seriesOptions(maker: maker)
        }
    }

    private func choose(_ name: String) {
        onSelect(name)
        dismiss()
    }

    private func row(title: String, count: Int?, isSelected: Bool) -> some View {
        HStack {
            Text(title).foregroundStyle(Color.primary)
            Spacer()
            if let count {
                Text("\(count)").font(.subheadline).foregroundStyle(Color.secondary)
                    .accessibilityLabel("\(count)件")
            }
            if isSelected {
                Image(systemName: "checkmark").foregroundStyle(themeManager.currentTheme.mainColor)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
