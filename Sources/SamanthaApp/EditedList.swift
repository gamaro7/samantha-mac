import SwiftUI

struct EditedList<Item: Identifiable, Row: View>: View {
    private static var edge: Double { 8 }

    let items: [Item]
    let empty: String
    let open: (Item) -> Void
    let add: (Item?) -> Void
    let remove: (Item) -> Void
    let reset: () -> Void
    @ViewBuilder let row: (Item) -> Row
    @State private var picked: Item.ID?
    @State private var height = 0.0
    @FocusState private var hasFocus: Bool

    private var place: Int? { items.firstIndex { $0.id == picked } }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        if items.isEmpty { line { Text(empty).foregroundStyle(.secondary) }; Divider().padding(.horizontal, Self.edge) }
                        ForEach(items) { item in
                            line { row(item) }
                                .foregroundStyle(item.id == picked ? .white : .primary)
                                .background(item.id == picked ? Color(nsColor: .selectedContentBackgroundColor) : .clear, in: .rect(cornerRadius: 6))
                                .contentShape(.rect)
                                .onTapGesture(count: 2) { open(item) }
                                .simultaneousGesture(TapGesture().onEnded { (picked, hasFocus) = (item.id, true) })
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(item.id == picked ? [.isButton, .isSelected] : .isButton)
                                .accessibilityAction { picked = item.id }
                            Divider().padding(.horizontal, Self.edge)
                        }
                    }
                    .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
                }
                .frame(height: min(height, 260))
                .scrollBounceBehavior(.basedOnSize)
                .focusable(!items.isEmpty)
                .focused($hasFocus)
                .focusEffectDisabled()
                .onMoveCommand { direction in
                    guard let next = place.map({ $0 + (direction == .down ? 1 : -1) }) ?? items.indices.first, items.indices.contains(next) else { return }
                    picked = items[next].id
                    reader.scrollTo(items[next].id)
                }
                .onDeleteCommand(perform: removePicked)
            }
            HStack(spacing: 8) {
                button("Add", "plus") { add(place.map { items[$0] }) }
                Divider().frame(height: 15)
                button("Remove", "minus", removePicked).disabled(place == nil)
                Spacer()
                Button("Reset…", action: reset).disabled(items.isEmpty)
            }
            .padding(.leading, 4)
            .padding(.trailing, Self.edge)
            .padding(.top, 6)
        }
        .padding(.horizontal, -Self.edge)
    }

    private func line(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Self.edge)
            .padding(.vertical, 7)
    }

    private func button(_ name: String, _ symbol: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Label(name, systemImage: symbol).labelStyle(.iconOnly).frame(width: 18, height: 18).contentShape(.rect) }.buttonStyle(.borderless)
    }

    private func removePicked() {
        guard let place else { return }
        picked = (items.dropFirst(place + 1).first ?? items.prefix(place).last)?.id
        remove(items[place])
    }
}
