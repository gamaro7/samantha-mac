import SamanthaBrain
import SamanthaRemote
import SwiftUI

struct ModelButton: View {
    let ai: AISettings, row: PhoneSetting
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: 8) {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(row.value)
                    MarkTags(marks: (row.tags ?? []).compactMap(CloudModel.Mark.init))
                }
                Image(systemName: "chevron.up.chevron.down").imageScale(.small).foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(([row.label, row.value] + (row.tags ?? [])).joined(separator: ", "))
        .popover(isPresented: $isOpen, arrowEdge: .bottom) { ModelList(ai: ai) { isOpen = false } }
    }
}

struct ModelList: View {
    let ai: AISettings, close: () -> Void
    @State private var search = ""

    var body: some View {
        let found = MarkedModel.all(ai, matching: search)
        VStack(alignment: .leading, spacing: 12) {
            TextField(PhoneSetting.searchModels, text: $search)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if !search.isEmpty, let first = found.first { choose(first) } }
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(found) { model in
                            VStack(spacing: 0) {
                                Button { choose(model) } label: { ModelLine(model: model) }.buttonStyle(.plain).accessibilityAddTraits(model.isChosen ? .isSelected : [])
                                if model.choice == .automatic { Divider().padding(.vertical, 4) }
                            }
                        }
                    }
                }
                .onAppear { if let chosen = found.first(where: \.isChosen) { reader.scrollTo(chosen.id, anchor: .center) } }
            }
            .frame(height: 300)
            .overlay { if found.isEmpty { Text(PhoneSetting.noModel).foregroundStyle(.secondary) } }
            Divider()
            MarkMeanings()
        }
        .padding(14)
        .frame(width: 400)
    }

    private func choose(_ model: MarkedModel) {
        close()
        ai.choose(model.choice)
    }
}

private struct ModelLine: View {
    let model: MarkedModel
    @State private var isPointedAt = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark").imageScale(.small).opacity(model.isChosen ? 1 : 0).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.choice.name)
                if let about = model.about { Text(about).font(.callout).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            MarkTags(marks: model.marks)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background(isPointedAt ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onHover { isPointedAt = $0 }
    }
}

private struct MarkMeanings: View {
    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 8) {
            ForEach(CloudModel.Mark.allCases, id: \.self) { mark in
                GridRow {
                    MarkTags(marks: [mark])
                    Text(mark.meaning).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

private struct MarkTags: View {
    let marks: [CloudModel.Mark]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(marks, id: \.self) { mark in
                Text(mark.rawValue)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(mark.colour.mix(with: .primary, by: 0.35))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(mark.colour.opacity(0.15), in: .rect(cornerRadius: 5))
            }
        }
        .fixedSize()
    }
}

private extension CloudModel.Mark {
    var colour: Color {
        switch self {
        case .isPrivate: .green
        case .isSealed: .blue
        case .isAnonymized: .gray
        case .isUncensored: .orange
        }
    }
}
