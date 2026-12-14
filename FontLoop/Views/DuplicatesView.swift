import SwiftUI

struct DuplicatesView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme
    @State private var picks: [String: URL] = [:]

    var body: some View {
        let t = Theme(scheme)
        let groups = state.duplicates
        let bytes = groups.reduce(Int64(0)) { $0 + $1.bytesToRecover }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ScreenHeader(
                    symbol: "square.on.square",
                    title: "Duplicates",
                    subtitle: groups.isEmpty
                        ? "Your fonts are clean on this Mac."
                        : "\(groups.count) font\(groups.count == 1 ? " has" : "s have") more than one copy installed."
                ) {
                    Button(groups.isEmpty ? "All resolved" : "Resolve All") {
                        for group in groups { state.resolve(group, keeping: pick(for: group)) }
                    }
                    .buttonStyle(PillButtonStyle(kind: .primary))
                    .disabled(groups.isEmpty)
                }

                HStack(spacing: 12) {
                    statTile("Conflicts open", "\(groups.count)", color: groups.isEmpty ? t.greenText : t.accent, t: t)
                    statTile("Space to recover", formatBytes(bytes), color: t.text, t: t)
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.shield")
                            .font(.system(size: 20))
                            .foregroundStyle(t.accent)
                        Text("Font Loop recommends the newest version with the most glyphs. Removed copies go to Recently Removed for 30 days.")
                            .font(.system(size: 13))
                            .foregroundStyle(t.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .panel(radius: 18, padding: 16)
                }
                .fixedSize(horizontal: false, vertical: true)

                if groups.isEmpty {
                    EmptyState(
                        symbol: "checkmark.circle",
                        title: "No duplicates",
                        message: "Font Loop checks your user fonts and /Library/Fonts for the same font installed more than once."
                    )
                }

                ForEach(groups) { group in
                    groupCard(group, t: t)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 30)
        }
        .scrollContentBackground(.hidden)
    }

    private func pick(for group: DuplicateGroup) -> URL {
        picks[group.id] ?? group.recommended
    }

    private func statTile(_ title: String, _ value: String, color: Color, t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(t.secondary)
            Text(value).font(.system(size: 30, weight: .bold)).monospacedDigit().foregroundStyle(color)
        }
        .frame(width: 180, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .leading)
        .panel(radius: 18, padding: 16)
    }

    private func groupCard(_ group: DuplicateGroup, t: Theme) -> some View {
        let selected = pick(for: group)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text(group.displayName)
                    .font(group.face.map { Font($0.ctFont(size: 30)) } ?? .system(size: 30, weight: .bold))
                    .foregroundStyle(t.text)
                    .lineLimit(1)
                PillTag(text: group.kind, foreground: t.violetText, background: t.violetSoft)
                Spacer()
                Text("\(group.copies.count) copies").font(.system(size: 13)).foregroundStyle(t.secondary)
                Button("Keep selected") { state.resolve(group, keeping: selected) }
                    .buttonStyle(PillButtonStyle(kind: .inverted))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 10)], spacing: 10) {
                ForEach(group.copies) { copy in
                    let on = copy.url == selected
                    Button {
                        picks[group.id] = copy.url
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            ZStack {
                                Circle().strokeBorder(on ? t.accent : t.tertiary, lineWidth: 2)
                                Circle().fill(on ? t.accent : .clear).padding(5)
                            }
                            .frame(width: 20, height: 20)
                            .padding(.top, 1)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text("\(copy.version) · \(copy.format)")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(t.text)
                                        .lineLimit(1)
                                    if copy.url == group.recommended {
                                        PillTag(text: "Recommended", foreground: t.greenText, background: t.greenSoft)
                                    }
                                }
                                Text(copy.url.path.replacingOccurrences(of: AppState.home.path, with: "~"))
                                    .font(.system(size: 12))
                                    .foregroundStyle(t.secondary)
                                    .lineLimit(2)
                                Text("\(copy.glyphs) glyphs · modified \(copy.modified.formatted(date: .abbreviated, time: .omitted))\(copy.isSystemWide ? " · all users" : "")")
                                    .font(.system(size: 12))
                                    .foregroundStyle(t.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? t.accentSoft : t.chip))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? t.accent : t.border, lineWidth: 1.5))
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Keep \(copy.version), \(copy.url.lastPathComponent)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .panel(radius: 22, padding: 20)
    }
}
