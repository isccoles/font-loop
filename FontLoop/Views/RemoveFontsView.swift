import SwiftUI

struct RemoveFontsView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme
    @State private var selection: Set<String> = []
    @State private var allMacs = true
    @State private var confirming = false
    @State private var search = ""

    var body: some View {
        let t = Theme(scheme)
        let families = state.families.filter {
            search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
        }
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(
                        symbol: "trash",
                        title: "Remove Fonts",
                        subtitle: "Select fonts to clear out. Removed fonts can be restored for 30 days.",
                        accentIcon: false
                    ) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundStyle(t.secondary)
                            TextField("Search", text: $search).textFieldStyle(.plain).foregroundStyle(t.text)
                        }
                        .padding(.horizontal, 14)
                        .frame(width: 220, height: 38)
                        .background(Capsule().fill(t.chip))
                        .overlay(Capsule().strokeBorder(t.border, lineWidth: 1))
                    }

                    if families.isEmpty {
                        EmptyState(symbol: "textformat", title: "Nothing to remove", message: "Fonts installed for your user account show up here.")
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 14)], spacing: 14) {
                            ForEach(families) { family in
                                card(family, t: t)
                            }
                        }
                    }

                    if !state.removedItems.isEmpty {
                        recentlyRemoved(t)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 22)
                .padding(.bottom, selection.isEmpty ? 30 : 110)
            }
            .scrollContentBackground(.hidden)

            if !selection.isEmpty {
                selectionBar(t)
            }
        }
        .confirmationDialog(confirmTitle, isPresented: $confirming, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                let chosen = state.families.filter { selection.contains($0.id) }
                state.remove(chosen, allMacs: allMacs)
                selection = []
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(allMacs
                 ? "They'll be uninstalled here and on every Mac using your library. You can restore them for 30 days."
                 : "They stay in your library and on your other Macs. You can restore them for 30 days.")
        }
    }

    private var confirmTitle: String {
        let n = selection.count
        return "Remove \(n) famil\(n == 1 ? "y" : "ies") from \(allMacs ? "all your Macs" : "this Mac")?"
    }

    private func card(_ family: FontFamily, t: Theme) -> some View {
        let on = selection.contains(family.id)
        return Button {
            if on { selection.remove(family.id) } else { selection.insert(family.id) }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(on ? t.danger : t.tertiary, lineWidth: 2)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? t.danger : .clear))
                        .overlay(
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(t.onDanger)
                                .opacity(on ? 1 : 0)
                        )
                        .frame(width: 22, height: 22)
                    Text(family.styleCountLabel).font(.system(size: 12)).foregroundStyle(t.secondary)
                    Spacer()
                    Text(state.badge(for: family).label).font(.system(size: 12)).foregroundStyle(t.tertiary)
                }
                Text(family.name)
                    .font(Font(family.primaryFace.ctFont(size: 32)))
                    .foregroundStyle(t.text)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                Text("Added \(family.added.formatted(date: .abbreviated, time: .omitted))")
                    .font(.system(size: 12))
                    .foregroundStyle(t.secondary)
            }
            .padding(16)
            .frame(minHeight: 168)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(on ? t.dangerSoft : t.panel))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(on ? t.danger : t.border, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(family.name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func selectionBar(_ t: Theme) -> some View {
        HStack(spacing: 12) {
            Text("\(selection.count) famil\(selection.count == 1 ? "y" : "ies") selected")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(t.text)
            Spacer()
            Picker("Remove from", selection: $allMacs) {
                Text("All my Macs").tag(true)
                Text("This Mac only").tag(false)
            }
            .pickerStyle(.segmented)
            .frame(width: 240)
            Button("Cancel") { selection = [] }
                .buttonStyle(PillButtonStyle(kind: .secondary))
            Button("Remove") { confirming = true }
                .buttonStyle(PillButtonStyle(kind: .danger))
        }
        .padding(.leading, 22)
        .padding(.trailing, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: 820)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(t.border, lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 30, y: 12)
        .padding(.horizontal, 20)
        .padding(.bottom, 22)
    }

    private func recentlyRemoved(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("RECENTLY REMOVED")
                .font(.system(size: 11, weight: .bold)).kerning(0.8).foregroundStyle(t.tertiary)
            ForEach(state.removedItems) { item in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.familyName).font(.system(size: 14, weight: .semibold)).foregroundStyle(t.text)
                        Text("\(item.fileName) · removed from \(item.allMacs ? "all Macs" : "this Mac") \(relativeTime(item.removedAt))")
                            .font(.system(size: 12))
                            .foregroundStyle(t.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Restore") { state.restore([item]) }
                        .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                }
                .padding(.vertical, 4)
            }
        }
        .panel(radius: 22, padding: 18)
    }
}
