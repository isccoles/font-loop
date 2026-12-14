import SwiftUI

struct FamilyFixerView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let t = Theme(scheme)
        let fileCount = state.plans.reduce(0) { $0 + $1.members.count }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ScreenHeader(
                    symbol: "wand.and.stars",
                    title: "Family Fixer",
                    subtitle: "Finds weights that installed as separate families and merges them into one. Your existing documents keep working."
                ) {
                    HStack(spacing: 14) {
                        AccentSwitch(title: "Fix fonts when adding", isOn: $state.autoFixOnAdd)
                            .font(.system(size: 13))
                            .foregroundStyle(t.text)
                        Button(state.plans.isEmpty ? "All families fixed" : "Fix All · \(fileCount) files") {
                            state.fixAll()
                        }
                        .buttonStyle(PillButtonStyle(kind: .primary))
                        .disabled(state.plans.isEmpty)
                    }
                }

                if state.plans.isEmpty && state.fixedRecords.isEmpty {
                    EmptyState(
                        symbol: "checkmark.seal",
                        title: "Every family is grouped correctly",
                        message: "When you install fonts whose weights show up as separate families, they'll appear here."
                    )
                }

                ForEach(state.plans) { plan in
                    FixPlanCard(plan: plan, record: nil)
                }
                ForEach(state.fixedRecords) { record in
                    FixPlanCard(plan: record.plan, record: record)
                }

                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "info.circle").foregroundStyle(t.accent).font(.system(size: 16))
                    Text("Originals are kept in Application Support › Font Loop › Originals. Font Loop never changes PostScript names, so Illustrator, InDesign and Photoshop documents keep finding their fonts. Fixed families sync to every Mac.")
                        .font(.system(size: 13))
                        .foregroundStyle(t.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .panel(radius: 18, padding: 16)
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 30)
        }
        .scrollContentBackground(.hidden)
    }
}

struct FixPlanCard: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme
    let plan: FixPlan
    let record: FixRecord?

    var body: some View {
        let t = Theme(scheme)
        let done = record != nil
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.base).font(.system(size: 22, weight: .bold)).foregroundStyle(t.text)
                    Text(plan.summary).font(.system(size: 13)).foregroundStyle(t.secondary)
                }
                Spacer()
                if let record {
                    Label("Fixed", systemImage: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(t.greenText)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(Capsule().fill(t.greenSoft))
                    Button("Undo") { state.undoFix(record) }
                        .buttonStyle(PillButtonStyle(kind: .secondary))
                } else {
                    Button("Fix \(plan.base)") { state.applyFix(plan) }
                        .buttonStyle(PillButtonStyle(kind: .primary))
                }
            }

            FlowRow(spacing: 8) {
                ForEach(plan.issues, id: \.self) { issue in
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(done ? t.tertiary : t.violetText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(done ? t.chip : t.violetSoft))
                }
            }

            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("BEFORE · \(plan.originalFamilies.count) FAMILIES")
                        .font(.system(size: 11, weight: .bold)).kerning(0.8).foregroundStyle(t.tertiary)
                    ForEach(plan.originalFamilies, id: \.name) { fam in
                        HStack {
                            Text(fam.name).font(.system(size: 14)).foregroundStyle(t.text)
                            Spacer()
                            Text(fam.count == 1 ? "1 style" : "\(fam.count) styles").font(.system(size: 12)).foregroundStyle(t.tertiary)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: 320, maxHeight: .infinity, alignment: .top)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(t.chip))

                Image(systemName: "arrow.right")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(t.accent)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 12) {
                    Text("AFTER · \(plan.base.uppercased()), \(plan.members.count) STYLES")
                        .font(.system(size: 11, weight: .bold)).kerning(0.8).foregroundStyle(t.tertiary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], spacing: 6) {
                        ForEach(plan.members) { member in
                            HStack(alignment: .firstTextBaseline) {
                                Text(member.style)
                                    .font(.system(size: 14, weight: fontWeight(member.weight)))
                                    .italic(member.isItalic)
                                    .foregroundStyle(t.text)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text(plan.usesWeights ? "\(member.weight)" : (member.isItalic ? "Italic" : "Regular"))
                                    .font(.system(size: 11))
                                    .monospacedDigit()
                                    .foregroundStyle(t.tertiary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(t.panelStrong))
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(done ? t.greenSoft.opacity(0.6) : t.chip))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(done ? t.green : .clear, lineWidth: 1.5))
            }
            .fixedSize(horizontal: false, vertical: true)

            if done {
                Text("\(plan.members.count) files now install as one \(plan.base) family.")
                    .font(.system(size: 13))
                    .foregroundStyle(t.greenText)
            }
        }
        .panel(radius: 24, padding: 22)
    }

    private func fontWeight(_ w: Int) -> Font.Weight {
        switch w {
        case ..<150: return .thin
        case ..<250: return .ultraLight
        case ..<350: return .light
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        case ..<750: return .bold
        case ..<850: return .heavy
        default: return .black
        }
    }
}

/// Lays children out in rows, wrapping to the next line when they run out of room.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
