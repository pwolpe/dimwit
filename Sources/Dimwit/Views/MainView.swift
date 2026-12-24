import SwiftUI

struct MainView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        HStack(spacing: 0) {
            SidebarView()
                .frame(width: 286)
                .clipped()

            Divider()

            Group {
                switch appState.viewMode {
                case .floorPlan:
                    FloorPlanCanvasView()
                case .connections:
                    ConnectionsMapView()
                }
            }
            .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            Divider()

            InspectorView()
                .frame(width: 356)
                .clipped()
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 8, height: 8)
                    Text(appState.connectionState.label)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.06), in: Capsule())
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
                    if appState.canResumePhotoMapper {
                        Button {
                            appState.resumePhotoMapper()
                        } label: {
                            Label("Resume Photo Setup", systemImage: "play.fill")
                        }
                        Divider()
                    }
                    Button {
                        appState.openPhotoMapperPicker()
                    } label: {
                        Label("Choose Photo Folder…", systemImage: "folder.badge.plus")
                    }
                    if !appState.userStore.resolvedPhotoFiles.isEmpty {
                        Button(role: .destructive) {
                            appState.resetPhotoMapperProgress()
                        } label: {
                            Label("Reset Photo Progress", systemImage: "arrow.counterclockwise")
                        }
                    }
                } label: {
                    Label(appState.canResumePhotoMapper ? "Resume Photos" : "Photos", systemImage: "photo.stack")
                        .labelStyle(.titleAndIcon)
                } primaryAction: {
                    if appState.canResumePhotoMapper {
                        appState.resumePhotoMapper()
                    } else {
                        appState.openPhotoMapperPicker()
                    }
                }
                .help("Map wallboxes & keypads from a folder of photos")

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
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(1)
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
        .sheet(isPresented: $state.showDriftSheet) {
            DriftSheetView()
        }
        .sheet(isPresented: $state.showAssistantSheet) {
            CopilotSheetView()
        }
        .sheet(item: $state.pendingMirrorLink) { pending in
            MirrorLinkConfirmSheet(pending: pending)
        }
        .sheet(item: $state.pendingButtonLink) { pending in
            ButtonLinkConfirmSheet(pending: pending)
        }
        .sheet(item: $state.pendingLinkedLightAudit) { audit in
            LinkedLightsAuditSheet(audit: audit)
        }
        .sheet(item: $state.lightboxRequest) { req in
            MediaLightboxSheet(request: req)
        }
        .preferredColorScheme(.dark)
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
