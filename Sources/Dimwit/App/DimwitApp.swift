import AppKit
import SwiftUI

@main
struct DimwitApp: App {
    @State private var appState = AppState()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("Dimwit") {
            MainView()
                .environment(appState)
                .frame(minWidth: 1120, minHeight: 720)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1480, height: 920)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Import Floor Plan JSON…") {
                    appState.importFloorPlanPicker()
                }
                Button("Map Controls from Photos…") {
                    appState.openPhotoMapperPicker()
                }
                Divider()
                Menu("Export Engraving Order Sheet") {
                    Button("Printable Spec Sheet (HTML / PDF)…") {
                        EngravingExporter.exportHTMLWithSavePanel(appState: appState)
                    }
                    .keyboardShortcut("e", modifiers: [.command, .shift])

                    Button("Spreadsheet (CSV)…") {
                        EngravingExporter.exportCSVWithSavePanel(appState: appState)
                    }
                }
                Divider()
                Button("Sync with RadioRA 3") {
                    Task { await appState.syncFromProcessor(forceAssignmentRefresh: true) }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}
