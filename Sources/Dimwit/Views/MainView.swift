import SwiftUI

struct MainView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        HStack(spacing: 0) {
            if appState.viewMode == .floorPlan {
                SidebarView()
                    .frame(width: 286)
                    .clipped()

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
            .clipped()

            Divider()

            InspectorView()
                .frame(width: 404)
                .clipped()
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
        .background(sheetHosts)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var sheetHosts: some View {
        @Bindable var state = appState
        ZStack {
            Color.clear.sheet(isPresented: $state.showDriftSheet) { DriftSheetView() }
            Color.clear.sheet(isPresented: $state.showAssistantSheet) { CopilotSheetView() }
            Color.clear.sheet(item: $state.pendingMirrorLink) { MirrorLinkConfirmSheet(pending: $0) }
            Color.clear.sheet(item: $state.pendingButtonLinkPicker) { LinkButtonPickerSheet(picker: $0) }
            Color.clear.sheet(item: $state.pendingButtonLink) { ButtonLinkConfirmSheet(pending: $0) }
            Color.clear.sheet(item: $state.pendingColdStartCalibration) { req in
                ColdStartCalibrationSheet(zoneHref: req.zoneHref, zoneTitle: req.zoneTitle)
            }
            Color.clear.sheet(item: $state.pendingLinkedLightAudit) { LinkedLightsAuditSheet(audit: $0) }
            Color.clear.sheet(item: $state.lightboxRequest) { MediaLightboxSheet(request: $0) }
        }
        .allowsHitTesting(false)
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
