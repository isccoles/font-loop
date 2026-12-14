import SwiftUI
import AppKit

struct MainWindow: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme
    @Environment(\.dismissWindow) var dismissWindow

    var body: some View {
        let t = Theme(scheme)
        HStack(spacing: 10) {
            SidebarView()
                .frame(width: 236)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(10)
        .background(
            ZStack {
                VisualEffectBackground(material: .underWindowBackground)
                t.windowTint.opacity(state.windowOpacity)
            }
            .ignoresSafeArea()
        )
        .overlay(alignment: .bottom) { toastView }
        .sheet(isPresented: Binding(
            get: { !state.hasOnboarded },
            set: { if !$0 { state.hasOnboarded = true } }
        )) {
            OnboardingView()
                .environmentObject(state)
        }
        .alert("Font Loop", isPresented: Binding(
            get: { state.alertMessage != nil },
            set: { if !$0 { state.alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) { state.alertMessage = nil }
        } message: {
            Text(state.alertMessage ?? "")
        }
        .onAppear {
            if !AppState.launchHandled {
                AppState.launchHandled = true
                if state.hasOnboarded && !state.openWindowAtLaunch {
                    dismissWindow(id: "main")
                    return
                }
            }
            state.applyDockPolicy(windowOpen: true)
        }
        .onDisappear {
            state.applyDockPolicy(windowOpen: false)
        }
    }

    @ViewBuilder private var content: some View {
        switch state.section {
        case .library, .recent:
            LibraryView()
        case .fixer:
            FamilyFixerView()
        case .duplicates:
            DuplicatesView()
        case .remove:
            RemoveFontsView()
        }
    }

    @ViewBuilder private var toastView: some View {
        if let toast = state.toast {
            ThemeReader { t in
                HStack(spacing: 14) {
                    Text(toast.text).font(.system(size: 14, weight: .medium)).foregroundStyle(t.text)
                    if !toast.undoItems.isEmpty {
                        Button("Undo") { state.restore(toast.undoItems) }
                            .buttonStyle(PillButtonStyle(kind: .primary, compact: true))
                    }
                    Button {
                        state.toast = nil
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(t.secondary)
                    .accessibilityLabel("Dismiss")
                }
                .padding(.leading, 20)
                .padding(.trailing, 12)
                .padding(.vertical, 10)
                .background(Capsule().fill(.regularMaterial))
                .overlay(Capsule().strokeBorder(t.border, lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
                .padding(.bottom, 26)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: toast.id) {
                    try? await Task.sleep(nanoseconds: 8_000_000_000)
                    if state.toast?.id == toast.id { state.toast = nil }
                }
            }
        }
    }
}

struct SidebarView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                FLAppTile(size: 34)
                Text("Font Loop").font(.system(size: 18, weight: .bold)).foregroundStyle(t.text)
            }
            .padding(.horizontal, 8)
            .padding(.top, 34) // room for the window buttons

            navGroup("Library") {
                navItem(.library, "All Fonts", "square.grid.2x2", count: state.families.count)
                navItem(.recent, "Recently Added", "clock", count: state.recentCount)
            }
            navGroup("Tools") {
                navItem(.fixer, "Family Fixer", "wand.and.stars", badge: state.plans.count)
                navItem(.duplicates, "Duplicates", "square.on.square", badge: state.duplicates.count)
                navItem(.remove, "Remove Fonts", "trash")
            }

            Spacer(minLength: 12)

            MacsCard()

            SettingsLink {
                Label("Settings", systemImage: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(t.secondary)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 30)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(t.panel))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(t.border, lineWidth: 1))
    }

    private func navGroup<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        let t = Theme(scheme)
        return VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .kerning(0.7)
                .foregroundStyle(t.tertiary)
                .padding(.horizontal, 10)
                .padding(.bottom, 4)
            content()
        }
    }

    private func navItem(_ section: AppSection, _ title: String, _ symbol: String, count: Int? = nil, badge: Int = 0) -> some View {
        let t = Theme(scheme)
        let selected = state.section == section
        return Button {
            state.section = section
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(selected ? t.accent : t.secondary)
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 14, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? t.accent : t.text)
                Spacer(minLength: 4)
                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(t.onAccent)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Capsule().fill(t.accent))
                } else if let count {
                    Text("\(count)")
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(selected ? t.accent : t.tertiary)
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(selected ? t.accentSoft : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// "Your Macs" card at the bottom of the sidebar.
struct MacsCard: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 10) {
            Text("YOUR MACS")
                .font(.system(size: 11, weight: .semibold))
                .kerning(0.7)
                .foregroundStyle(t.tertiary)
            if state.snapshot.devices.isEmpty {
                Text(state.syncEnabled ? "Looking for your Macs…" : "Turn on sync to see your Macs here.")
                    .font(.system(size: 12))
                    .foregroundStyle(t.secondary)
            }
            ForEach(state.snapshot.devices) { device in
                let fresh = Date().timeIntervalSince(device.lastSync) < 15 * 60
                HStack(spacing: 10) {
                    Image(systemName: device.isLaptop ? "laptopcomputer" : "desktopcomputer")
                        .font(.system(size: 15))
                        .foregroundStyle(t.text)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(device.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(t.text).lineLimit(1)
                        Text(fresh ? "\(device.fontCount) fonts · Up to date" : "Last seen \(relativeTime(device.lastSync))")
                            .font(.system(size: 12))
                            .foregroundStyle(t.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    StatusDot(color: fresh ? t.green : t.tertiary)
                }
            }
            if state.syncEnabled && state.snapshot.libraryBytes > 0 {
                Divider().overlay(t.border)
                HStack(spacing: 8) {
                    Image(systemName: "icloud").font(.system(size: 13)).foregroundStyle(t.secondary)
                    Text("Library").font(.system(size: 12)).foregroundStyle(t.secondary)
                    Spacer()
                    Text(formatBytes(state.snapshot.libraryBytes)).font(.system(size: 12, weight: .semibold)).foregroundStyle(t.text)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.panel))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(t.border, lineWidth: 1))
    }
}
