import SwiftUI
import AppKit

struct LibraryView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let t = Theme(scheme)
        let families = state.visibleFamilies
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header(t)

                if let family = state.selectedFamily, let face = state.selectedFace {
                    TypeStage(family: family, face: face)
                }

                HStack(spacing: 8) {
                    ForEach(FontCategory.filters) { cat in
                        Button(cat.rawValue) { state.category = cat }
                            .buttonStyle(ChipButtonStyle(selected: state.category == cat))
                            .accessibilityAddTraits(state.category == cat ? .isSelected : [])
                    }
                    Spacer(minLength: 8)
                    if !state.plans.isEmpty {
                        Button {
                            state.section = .fixer
                        } label: {
                            Label("\(state.plans.count) famil\(state.plans.count == 1 ? "y needs" : "ies need") fixing", systemImage: "wand.and.stars")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(t.violetText)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 32)
                                .background(Capsule().fill(t.violetSoft))
                        }
                        .buttonStyle(.plain)
                    }
                }

                if families.isEmpty {
                    if state.isScanning && state.families.isEmpty {
                        ProgressView().frame(maxWidth: .infinity).padding(60)
                    } else {
                        EmptyState(
                            symbol: state.families.isEmpty ? "textformat" : "magnifyingglass",
                            title: state.families.isEmpty ? "No fonts yet" : "No matches",
                            message: state.families.isEmpty
                                ? "Fonts you install for your user account show up here. Use Add Fonts, or drop font files on the Font Loop menu."
                                : "Try a different search or category."
                        )
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                        ForEach(families) { family in
                            FamilyCard(family: family, selected: family.id == state.selectedFamily?.id)
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 30)
        }
        .scrollContentBackground(.hidden)
    }

    private func header(_ t: Theme) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(state.section == .recent ? "Recently Added" : "All Fonts")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(t.text)
                Text("\(state.fontCount) fonts in \(state.families.count) families · \(state.lastSyncText)")
                    .font(.system(size: 13))
                    .foregroundStyle(t.secondary)
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(t.secondary)
                TextField("Search fonts", text: $state.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(t.text)
            }
            .padding(.horizontal, 14)
            .frame(width: 250, height: 38)
            .background(Capsule().fill(t.chip))
            .overlay(Capsule().strokeBorder(t.border, lineWidth: 1))

            Button {
                state.presentAddFonts()
            } label: {
                Label("Add Fonts", systemImage: "plus")
            }
            .buttonStyle(PillButtonStyle(kind: .primary))
        }
    }
}

/// The large live preview at the top of the library.
struct TypeStage: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme
    let family: FontFamily
    let face: FontFace

    var body: some View {
        let t = Theme(scheme)
        let badge = state.badge(for: family)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                HStack(spacing: 10) {
                    StatusDot(color: t.color(for: badge), glow: badge == .syncing)
                    Text(family.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(t.text).lineLimit(1)
                    Text("\(family.styleCountLabel) · \(badge.label)").font(.system(size: 13)).foregroundStyle(t.secondary).lineLimit(1)
                }
                .layoutPriority(1)
                Spacer(minLength: 8)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(family.faces) { f in
                            Button(f.style) { state.selectedFaceID = f.id }
                                .buttonStyle(ChipButtonStyle(selected: f.id == face.id, accentWhenSelected: true))
                        }
                    }
                }
                .frame(maxWidth: 380)
                .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Text("SIZE").font(.system(size: 11, weight: .bold)).kerning(0.8).foregroundStyle(t.secondary)
                    Slider(value: $state.previewSize, in: 40...180)
                        .frame(width: 140)
                        .tint(t.accent)
                        .accessibilityLabel("Preview size")
                    Text("\(Int(state.previewSize)) px")
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(t.text)
                        .frame(width: 54, alignment: .leading)
                }
            }

            TextField("Type anything", text: $state.previewText, axis: .vertical)
                .textFieldStyle(.plain)
                .font(Font(face.ctFont(size: CGFloat(state.previewSize))))
                .foregroundStyle(t.text)
                .lineLimit(1...3)
                .accessibilityLabel("Preview text")

            Divider().overlay(t.border)

            Text("ABCDEFGHIJKLM abcdefghijklm 0123456789 & ? ! @ ( )")
                .font(Font(face.ctFont(size: 22)))
                .foregroundStyle(t.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .panel(radius: 26, padding: 22)
    }
}

struct FamilyCard: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme
    let family: FontFamily
    let selected: Bool

    var body: some View {
        let t = Theme(scheme)
        let badge = state.badge(for: family)
        let trimmed = state.previewText.trimmingCharacters(in: .whitespacesAndNewlines)
        Button {
            state.select(family)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    StatusDot(color: t.color(for: badge))
                    Text(badge.label).font(.system(size: 12, weight: .medium)).foregroundStyle(t.secondary)
                    Spacer(minLength: 4)
                    if family.category != .other {
                        Text(family.category.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(t.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(t.chip))
                    }
                }
                Text(trimmed.isEmpty ? family.name : trimmed)
                    .font(Font(family.primaryFace.ctFont(size: 30)))
                    .foregroundStyle(t.text)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Divider().overlay(t.border)
                HStack(alignment: .firstTextBaseline) {
                    Text(family.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(t.text).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(family.styleCountLabel).font(.system(size: 12)).foregroundStyle(t.secondary)
                }
            }
            .padding(16)
            .frame(minHeight: 196, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(selected ? t.accentSoft : t.panel))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(selected ? t.accent : t.border, lineWidth: selected ? 1.5 : 1)
            )
            .shadow(color: selected ? t.accentGlow.opacity(0.4) : .clear, radius: 16)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(family.name), \(family.styleCountLabel), \(badge.label)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting(family.fileURLs)
            }
            Button("Remove…") {
                state.section = .remove
            }
        }
    }
}
