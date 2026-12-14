import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Form {
            Section("Sync") {
                Toggle("Sync fonts between my Macs", isOn: $state.syncEnabled)
                LabeledContent("Library") {
                    VStack(alignment: .trailing, spacing: 6) {
                        Text(state.libraryLocationName)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        HStack {
                            Button("Show in Finder") { state.revealLibrary() }
                            if state.customLibraryPath != nil {
                                Button("Use iCloud Drive") { state.useICloudDrive() }
                            }
                            Button("Choose Folder…") { state.chooseLibraryFolder() }
                        }
                        .controlSize(.small)
                    }
                }
                if state.customLibraryPath == nil && !AppState.iCloudAvailable {
                    Text("iCloud Drive isn't turned on for this Mac. Turn it on in System Settings › your name › iCloud, or choose another synced folder.")
                        .font(.callout)
                        .foregroundStyle(.red)
                }
                Toggle("Add fonts installed on this Mac to the library", isOn: $state.autoAddLocal)
                Text("When this is on, fonts you install any way, including Font Book, sync to your other Macs.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Family Fixer") {
                Toggle("Fix split families when adding fonts", isOn: $state.autoFixOnAdd)
            }

            Section("Appearance") {
                Picker("Theme", selection: $state.appearance) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                LabeledContent("Window tint") {
                    Slider(value: $state.windowOpacity, in: 0.4...1)
                        .frame(width: 200)
                }
            }

            Section("General") {
                Toggle("Open at login", isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.setLaunchAtLogin($0) }
                ))
                Toggle("Open the library window when Font Loop starts", isOn: $state.openWindowAtLaunch)
                Toggle("Always show in the Dock", isOn: $state.alwaysShowInDock)
            }

            Section {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                Text("Only sync fonts your license allows on more than one computer.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .tint(Color(hex: 0xFF7A45))
        .frame(width: 520, height: 600)
    }
}

/// First launch: explains what will happen before anything is copied.
struct OnboardingView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) var scheme
    @Environment(\.dismiss) var dismiss

    var body: some View {
        let t = Theme(scheme)
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                FLAppTile(size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to Font Loop").font(.system(size: 24, weight: .bold)).foregroundStyle(t.text)
                    Text("Your fonts, on every Mac.").font(.system(size: 14)).foregroundStyle(t.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                point("arrow.triangle.2.circlepath", "Font Loop copies the \(state.fontCount) fonts installed for your account into \(state.libraryLocationName).")
                point("desktopcomputer", "Install Font Loop on your other Macs with the same iCloud account and they pick up the same fonts.")
                point("wand.and.stars", "Weights that install as separate families can be merged into one with Family Fixer.")
                point("lock", "Fonts stay in your own iCloud Drive. Nothing is uploaded anywhere else.")
            }

            if state.customLibraryPath == nil && !AppState.iCloudAvailable {
                Label("iCloud Drive is off on this Mac. Turn it on in System Settings, or choose another synced folder in Settings.", systemImage: "exclamationmark.triangle")
                    .font(.system(size: 13))
                    .foregroundStyle(t.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button("Not Now") {
                    state.syncEnabled = false
                    state.hasOnboarded = true
                    dismiss()
                }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                Spacer()
                Button("Start Syncing") {
                    state.syncEnabled = true
                    state.hasOnboarded = true
                    dismiss()
                }
                .buttonStyle(PillButtonStyle(kind: .primary))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 500)
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        let t = Theme(scheme)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(t.accent)
                .frame(width: 22)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(t.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
