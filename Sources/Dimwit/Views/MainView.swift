import AppKit
import SwiftUI

struct MainView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        HStack(spacing: 0) {
            if appState.viewMode == .floorPlan {
                SidebarView()
                    .frame(width: 286)
                    .clipShape(Rectangle())
                    .zIndex(2)

                Divider()
            }

            Group {
                switch appState.viewMode {
                case .floorPlan:
                    FloorPlanCanvasView()
                case .connections:
                    ConnectionsMapView()
                }
            }
            .frame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .clipShape(Rectangle())
            .zIndex(1)

            Divider()

            InspectorView()
                .frame(width: 404)
                .clipShape(Rectangle())
                .zIndex(2)
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 7.5, height: 7.5)
                    Text(appState.connectionState.label)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 6)
            }

            ToolbarItem(placement: .principal) {
                Picker("View", selection: $state.viewMode) {
                    Label("Floor Plan", systemImage: "map.fill").tag(WorkspaceViewMode.floorPlan)
                    Label("Connections", systemImage: "point.3.connected.trianglepath.dotted").tag(WorkspaceViewMode.connections)
                }
                .pickerStyle(.segmented)
                .frame(width: 230)
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Button {
                        appState.exportPrintableCheatSheet()
                    } label: {
                        Label("Print Lighting Cheat Sheet…", systemImage: "printer")
                    }

                    Divider()

                    Button {
                        appState.viewMode = .floorPlan
                        appState.isEditingFloorPlanLayout.toggle()
                    } label: {
                        Label(
                            appState.isEditingFloorPlanLayout ? "Lock Floor Plan Layout" : "Unlock Floor Plan Layout",
                            systemImage: appState.isEditingFloorPlanLayout ? "lock.fill" : "lock.open"
                        )
                    }

                    Divider()

                    Section("Setup & Photo Mapping") {
                        if appState.canResumePhotoMapper {
                            Button {
                                appState.resumePhotoMapper()
                            } label: {
                                Label("Resume Photo Setup", systemImage: "play.fill")
                            }
                        }
                        Button {
                            appState.openPhotoMapperPicker()
                        } label: {
                            Label("Map from Photo Folder…", systemImage: "photo.stack")
                        }
                        if !appState.userStore.resolvedPhotoFiles.isEmpty {
                            Button(role: .destructive) {
                                appState.resetPhotoMapperProgress()
                            } label: {
                                Label("Reset Photo Progress", systemImage: "arrow.counterclockwise")
                            }
                        }
                    }
                } label: {
                    Label("Tools", systemImage: "gearshape")
                        .labelStyle(.iconOnly)
                }
                .help("Print Cheat Sheet, Unlock Layout, and Photo Setup")

                Button {
                    appState.showAssistantSheet = true
                } label: {
                    if appState.auditWarningCount > 0 {
                        Label("Assistant · \(appState.auditWarningCount)", systemImage: "sparkles")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(.orange)
                    } else {
                        Label("Assistant", systemImage: "sparkles")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .help(appState.auditWarningCount > 0
                      ? "\(appState.auditWarningCount) smart audit issue(s) found · Gemini Copilot (Cmd+K)"
                      : "Smart Audit & Gemini Lighting Copilot (Cmd+K)")
                .keyboardShortcut("k", modifiers: .command)

                if let locate = appState.locateSession {
                    Button {
                        appState.stopLocate()
                    } label: {
                        Label(
                            locate.activeDeviceHref != nil ? "Stop Flashing" : "Stop Locate",
                            systemImage: "stop.circle.fill"
                        )
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(locate.activeDeviceHref != nil ? Color.cyan : Color.amberAccent)
                    }
                    .help("Stop locating and restore original light levels (Esc)")
                }

                if appState.totalDriftCount > 0 {
                    Button {
                        appState.showDriftSheet = true
                    } label: {
                        Label("\(appState.totalDriftCount) Out of Sync", systemImage: "exclamationmark.triangle.fill")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(.orange)
                    }
                    .help("Resolve buttons or linked keypads changed outside Dimwit")
                }

                if let banner = appState.statusBanner {
                    Text(banner)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let err = appState.lastError {
                    Button {
                        appState.lastError = nil
                    } label: {
                        HStack(spacing: 4) {
                            Text(err)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .lineLimit(1)
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(.red.opacity(0.7))
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Click to dismiss error")
                }

                Button {
                    Task {
                        if appState.connectionState.isConnected {
                            await appState.syncFromProcessor(forceAssignmentRefresh: true)
                        } else {
                            await appState.connectAndSync()
                        }
                    }
                } label: {
                    if appState.isSyncing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Sync", systemImage: "arrow.triangle.2.circlepath")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .help("Re-sync live state and check for external edits (Cmd+R)")
                .keyboardShortcut("r", modifiers: .command)
            }
        }
        .background(
            // Global Esc shortcut: cleanly returns to the full apartment + Home Quick Controls from anywhere in the window
            Button("") {
                handleEscapeKey()
            }
            .keyboardShortcut(.escape, modifiers: [])
            .opacity(0)
            .frame(width: 0, height: 0)
        )
        .sheet(item: $state.activeSheet) { sheet in
            switch sheet {
            case .drift:
                DriftSheetView()
            case .assistant:
                CopilotSheetView()
            case .mirrorLink(let pending):
                MirrorLinkConfirmSheet(pending: pending)
            case .buttonLinkPicker(let picker):
                LinkButtonPickerSheet(picker: picker)
            case .buttonLink(let pending):
                ButtonLinkConfirmSheet(pending: pending)
            case .coldStartCalibration(let req):
                ColdStartCalibrationSheet(zoneHref: req.zoneHref, zoneTitle: req.zoneTitle)
            case .linkedLightAudit(let audit):
                LinkedLightsAuditSheet(audit: audit)
            case .lightbox(let req):
                MediaLightboxSheet(request: req)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func handleEscapeKey() {
        // Let modal sheets handle Escape themselves
        guard appState.activeSheet == nil else { return }
        // If user is typing inside a TextField, exit editing first without leaving the room
        if NSApp.keyWindow?.firstResponder is NSTextView {
            NSApp.keyWindow?.makeFirstResponder(nil)
            return
        }
        if !appState.searchText.isEmpty {
            appState.searchText = ""
        } else if appState.photoMapperSession != nil {
            appState.cancelPhotoMapper()
        } else if appState.locateSession != nil {
            appState.stopLocate()
        } else if appState.lightLinkPickSourceHref != nil {
            appState.lightLinkPickSourceHref = nil
        } else if appState.mirrorPickSourceHref != nil {
            appState.mirrorPickSourceHref = nil
        } else if appState.placementTarget != nil {
            appState.placementTarget = nil
        } else if appState.focusedRoomId != nil || appState.selection != .none {
            appState.exitRoomFocus(clearSelection: true)
            appState.hoveredPresetPreviewTargets = nil
        }
    }

    private var statusDotColor: Color {
        switch appState.connectionState {
        case .connected: return .green
        case .connecting: return .orange
        case .disconnected: return .gray
        case .error: return .red
        }
    }
}
