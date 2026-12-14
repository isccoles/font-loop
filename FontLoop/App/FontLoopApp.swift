import SwiftUI
import AppKit

@main
struct FontLoopApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        Window("Font Loop", id: "main") {
            MainWindow()
                .environmentObject(state)
                .preferredColorScheme(state.appearance.colorScheme)
                .frame(minWidth: 1000, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1300, height: 880)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Fonts…") { state.presentAddFonts() }
                    .keyboardShortcut("o")
            }
            CommandGroup(after: .newItem) {
                Button("Sync Now") { state.syncNow() }
                    .keyboardShortcut("r")
                    .disabled(!state.syncEnabled)
            }
        }

        MenuBarExtra {
            MenuBarView()
                .environmentObject(state)
                .preferredColorScheme(state.appearance.colorScheme)
        } label: {
            Image(nsImage: FLMarkImage.menuBarIcon)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environmentObject(state)
                .preferredColorScheme(state.appearance.colorScheme)
        }
    }
}
