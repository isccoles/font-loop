import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// The panel that drops down from the Font Loop icon in the menu bar.
struct MenuBarView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme
    @Environment(\.openWindow) var openWindow
    @State private var dropTargeted = false

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                FLAppTile(size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Font Loop").font(.system(size: 15, weight: .bold)).foregroundStyle(t.text)
                    Text(state.statusLine).font(.system(size: 12)).foregroundStyle(t.secondary).lineLimit(2)
                }
                Spacer(minLength: 6)
                Toggle("Sync", isOn: $state.syncEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .tint(t.accent)
                    .accessibilityLabel("Sync")
            }

            if state.syncEnabled && !state.snapshot.pending.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Downloading from your library").font(.system(size: 13, weight: .semibold)).foregroundStyle(t.text)
                        Spacer()
                        Text("\(state.snapshot.pending.count) left").font(.system(size: 12)).foregroundStyle(t.secondary)
                    }
                    ProgressView().progressViewStyle(.linear).tint(t.accent)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(t.chip))
            }

            if let error = state.snapshot.error, state.syncEnabled {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 12))
                    .foregroundStyle(t.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("RECENT")
                    .font(.system(size: 11, weight: .semibold)).kerning(0.7).foregroundStyle(t.tertiary)
                    .padding(.bottom, 4)
                if state.activity.isEmpty {
                    Text("Nothing yet. Fonts you add, fix or remove show up here.")
                        .font(.system(size: 12))
                        .foregroundStyle(t.secondary)
                        .padding(.vertical, 6)
                } else {
                    ForEach(state.activity.prefix(4)) { item in
                        ActivityRow(item: item)
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    open(.library)
                } label: {
                    Text("Open Font Loop").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(kind: .primary))

                if !state.plans.isEmpty {
                    Button {
                        open(.fixer)
                    } label: {
                        Text("\(state.plans.count) to fix").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle(kind: .secondary))
                }
            }

            VStack(spacing: 4) {
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 15))
                    .foregroundStyle(dropTargeted ? t.accent : t.secondary)
                Text(dropTargeted ? "Release to install everywhere" : "Drop font files here to install everywhere")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(dropTargeted ? t.accent : t.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(dropTargeted ? t.accent : t.border, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(dropTargeted ? t.accentSoft : .clear))
            )
            .onDrop(of: [UTType.fileURL], isTargeted: $dropTargeted) { providers in
                loadURLs(providers) { urls in state.addFonts(urls) }
                return true
            }

            Divider().overlay(t.border)

            HStack {
                SettingsLink {
                    Text("Settings…")
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(t.secondary)
                Spacer()
                Button("Sync Now") { state.syncNow() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(t.secondary)
                    .disabled(!state.syncEnabled)
                Text("·").foregroundStyle(t.tertiary)
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(t.secondary)
            }
        }
        .padding(16)
        .frame(width: 344)
        .background(t.windowTint.opacity(t.isDark ? 0.55 : 0.35))
    }

    private func open(_ section: AppSection) {
        state.section = section
        openWindow(id: "main")
        NSApp.activate()
    }

    private func loadURLs(_ providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) {
        var urls: [URL] = []
        let group = DispatchGroup()
        let lock = NSLock()
        for provider in providers {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url {
                    lock.lock()
                    urls.append(url)
                    lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) { completion(urls) }
    }
}
