import SwiftUI

struct InspectorView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            if appState.photoMapperSession != nil {
                PhotoMapperInspectorView()
            } else {
                switch appState.selection {
                case .none:
                    EmptyInspectorView()
                case .area(let roomId):
                    if let room = appState.room(byId: roomId) {
                        RoomInspectorView(room: room)
                    } else {
                        EmptyInspectorView()
                    }
                case .zone(let href):
                    if let zone = appState.zoneByHref[href] {
                        ZoneInspectorView(zone: zone)
                    } else {
                        EmptyInspectorView()
                    }
                case .keypad(let href):
                    if let keypad = appState.keypadByHref[href] {
                        KeypadInspectorView(keypad: keypad)
                    } else {
                        EmptyInspectorView()
                    }
                case .behavior(let id):
                    if let beh = appState.behaviorById[id] {
                        LinkedButtonsInspectorView(behavior: beh)
                    } else {
                        EmptyInspectorView()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Empty Inspector (Live Home Pulse & Quick Moods!)

private struct EmptyInspectorView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let totalZones = appState.displayZones.count
        let litZones = appState.displayZones.filter {
            !appState.isFanOrUnsafeToPulse($0) && (appState.zoneLevels[appState.primaryZoneHref(for: $0.href)] ?? 0) > 0
        }
        let litRoomCount = Set(litZones.map { appState.roomId(for: $0) }).count
        let isMapped = totalZones > 0 && Double(appState.totalPlacedZoneCount) / Double(totalZones) >= 0.5
        let allScenes = appState.userStore.behaviors
        let runningUtilities = appState.runningUtilityLoads
        let occupiedRooms = appState.occupiedSensorRooms
        let attentionSensors = appState.attentionSensors
        let activeScene = appState.activeHomeSceneName

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // 1. Living Home Pulse Header
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(appState.projectName)
                            .font(.title2.bold())
                        if let scene = activeScene {
                            Text(scene)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.amberAccent.opacity(0.16), in: Capsule())
                                .overlay(Capsule().stroke(Color.amberAccent.opacity(0.45), lineWidth: 1).allowsHitTesting(false))
                                .foregroundStyle(.amberAccent)
                        }
                        Spacer()
                    }
                    HStack(spacing: 6) {
                        Circle()
                            .fill(litZones.isEmpty ? Color.secondary.opacity(0.4) : Color.amberAccent)
                            .frame(width: 7, height: 7)
                            .shadow(color: litZones.isEmpty ? .clear : Color.amberAccent.opacity(0.8), radius: 3)
                        Text(litZones.isEmpty
                             ? "All lights off"
                             : "\(litZones.count) light\(litZones.count == 1 ? "" : "s") on · \(litRoomCount) room\(litRoomCount == 1 ? "" : "s")")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                // 1.5 Pinned Quick Controls (★ Favorites — any Scene, Keypad Button, or Room Preset!)
                let pinnedItems = appState.userStore.pinnedHomeItems.compactMap { pin -> (pin: HomePin, info: (title: String, subtitle: String, symbol: String, tint: Color, isLive: Bool, targets: [BehaviorTarget]))? in
                    guard let info = appState.homePinSummary(for: pin) else { return nil }
                    return (pin, info)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text("QUICK CONTROLS")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.9)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Menu {
                            if !allScenes.isEmpty {
                                Section("Scenes") {
                                    ForEach(allScenes) { scene in
                                        let pin = HomePin.scene(scene.id)
                                        let pinned = appState.isPinnedToHome(pin)
                                        Button {
                                            appState.toggleHomePin(pin)
                                        } label: {
                                            Label(scene.name, systemImage: pinned ? "star.fill" : scene.autoSymbol)
                                        }
                                    }
                                }
                            }
                            if !appState.primaryKeypads.isEmpty {
                                Menu("Keypad Buttons") {
                                    ForEach(appState.primaryKeypads) { kp in
                                        if !kp.programmedButtons.isEmpty {
                                            Menu("\(appState.roomName(for: kp)) · \(appState.displayName(for: kp))") {
                                                ForEach(kp.programmedButtons) { btn in
                                                    let pin = HomePin.button(buttonHref: btn.href, slot: .primary)
                                                    let pinned = appState.isPinnedToHome(pin)
                                                    Button {
                                                        appState.toggleHomePin(pin)
                                                    } label: {
                                                        Label("#\(btn.buttonNumber) \(btn.displayLabel)", systemImage: pinned ? "star.fill" : "star")
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            if !appState.userStore.roomPresets.isEmpty {
                                Menu("Room Presets") {
                                    ForEach(appState.allRooms.filter { !appState.roomPresets(forRoom: $0.id).isEmpty }) { room in
                                        Menu(room.name) {
                                            ForEach(appState.roomPresets(forRoom: room.id)) { rp in
                                                let pin = HomePin.roomPreset(rp.id)
                                                let pinned = appState.isPinnedToHome(pin)
                                                Button {
                                                    appState.toggleHomePin(pin)
                                                } label: {
                                                    Label(rp.name, systemImage: pinned ? "star.fill" : rp.autoSymbol)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label("Pin", systemImage: "star")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help("Pin any Scene, Keypad Button, or Room Preset to your Home screen")
                    }

                    if pinnedItems.isEmpty {
                        Text("Star any **Scene**, **Keypad Button** (like Lounge or Away), or **Room Preset** to keep it one click away here.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.07), lineWidth: 0.8).allowsHitTesting(false))
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                            ForEach(pinnedItems, id: \.pin.id) { item in
                                let info = item.info
                                let pillBg: Color = info.isLive ? info.tint.opacity(0.20) : Color.white.opacity(0.05)
                                let pillBorder: Color = info.isLive ? info.tint.opacity(0.75) : Color.white.opacity(0.09)

                                HStack(spacing: 6) {
                                    Button {
                                        appState.activateHomePin(item.pin)
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: info.symbol)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(info.isLive ? info.tint : info.tint.opacity(0.85))
                                                .frame(width: 16)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(info.title)
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                Text(info.subtitle)
                                                    .font(.system(size: 9))
                                                    .foregroundStyle(info.isLive ? info.tint.opacity(0.95) : Color.secondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer(minLength: 2)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Run '\(info.title)' live right now")

                                    Button {
                                        appState.inspectHomePin(item.pin)
                                    } label: {
                                        Image(systemName: "pencil")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 20, height: 20)
                                            .background(Color.white.opacity(0.06), in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Inspect '\(info.title)'")
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                                .background(pillBg, in: RoundedRectangle(cornerRadius: 9))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9)
                                        .stroke(pillBorder, lineWidth: info.isLive ? 1.3 : 0.8)
                                        .allowsHitTesting(false)
                                )
                                .shadow(color: info.isLive ? info.tint.opacity(0.25) : .clear, radius: 6)
                                .contextMenu {
                                    Button {
                                        appState.activateHomePin(item.pin)
                                    } label: {
                                        Label("Run Live", systemImage: "play.fill")
                                    }
                                    Button {
                                        appState.inspectHomePin(item.pin)
                                    } label: {
                                        Label("Inspect / Edit…", systemImage: "pencil")
                                    }
                                    Divider()
                                    Button {
                                        appState.toggleHomePin(item.pin)
                                    } label: {
                                        Label("Unpin from Home", systemImage: "star.slash")
                                    }
                                }
                                .onHover { hovering in
                                    appState.hoveredPresetPreviewTargets = hovering ? info.targets : nil
                                }
                            }
                        }
                    }
                }

                // 2. Quietly Running / Live Presence (only surfaces things you can't see from across the home!)
                if !runningUtilities.isEmpty || !occupiedRooms.isEmpty || !attentionSensors.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("RUNNING IN THE BACKGROUND")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.9)
                            .foregroundStyle(.secondary)

                        VStack(spacing: 6) {
                            ForEach(occupiedRooms, id: \.sensor.href) { item in
                                Button {
                                    appState.focusRoom(item.room.id)
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "figure.walk.motion")
                                            .font(.caption)
                                            .foregroundStyle(.mint)
                                            .frame(width: 18)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.room.name)
                                                .font(.callout.weight(.medium))
                                                .foregroundStyle(.primary)
                                            Text("Occupied · motion sensor active")
                                                .font(.caption2)
                                                .foregroundStyle(.mint)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(Color.mint.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.mint.opacity(0.24), lineWidth: 1).allowsHitTesting(false))
                                }
                                .buttonStyle(.plain)
                            }

                            ForEach(runningUtilities) { z in
                                let isFan = z.name.lowercased().contains("fan")
                                let primaryHref = appState.primaryZoneHref(for: z.href)
                                HStack(spacing: 8) {
                                    Image(systemName: isFan ? "fan.fill" : "speaker.wave.2.fill")
                                        .font(.caption)
                                        .foregroundStyle(isFan ? .cyan : .purple)
                                        .frame(width: 18)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("\(appState.roomName(for: z)) · \(z.name)")
                                            .font(.callout.weight(.medium))
                                            .lineLimit(1)
                                        Text(isFan ? "Exhaust fan running" : "Running")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Off") {
                                        appState.setLiveZoneLevel(primaryHref, level: 0, immediate: true)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    appState.selection = .zone(z.href)
                                }
                            }

                            ForEach(attentionSensors, id: \.sensor.href) { item in
                                HStack(spacing: 8) {
                                    Image(systemName: "battery.25percent")
                                        .font(.caption)
                                        .foregroundStyle(.orange)
                                        .frame(width: 18)
                                    Text("\(appState.roomName(for: item.sensor)) Sensor · \(item.note)")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.orange)
                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.28), lineWidth: 1).allowsHitTesting(false))
                            }
                        }
                    }
                }

                // 3. Real-Time Home Activity Timeline (surfacing live wall presses, dimmer tweaks, motion & scenes!)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text("LIVE ACTIVITY")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.9)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 4) {
                            Circle()
                                .fill(appState.connectionState.isConnected ? Color.mint : Color.secondary)
                                .frame(width: 5.5, height: 5.5)
                            Text(appState.connectionState.isConnected ? "Live" : "Offline")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(appState.connectionState.isConnected ? .mint : .secondary)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background((appState.connectionState.isConnected ? Color.mint : Color.secondary).opacity(0.12), in: Capsule())
                        Spacer()
                        if !appState.activityHistory.isEmpty {
                            Button("Clear") {
                                appState.clearActivityHistory()
                            }
                            .buttonStyle(.plain)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        }
                    }

                    if appState.activityHistory.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 7) {
                                Image(systemName: "waveform.path.ecg")
                                    .font(.caption)
                                    .foregroundStyle(.cyan.opacity(0.85))
                                Text("Listening to RadioRA 3 in real time")
                                    .font(.callout.weight(.medium))
                            }
                            Text("Wall keypad presses, dimmer adjustments, motion sensors, and scene shifts appear here the instant they happen.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.07), lineWidth: 1).allowsHitTesting(false))
                    } else {
                        TimelineView(.periodic(from: .now, by: 15)) { context in
                            VStack(spacing: 5) {
                                ForEach(appState.activityHistory.prefix(16)) { evt in
                                    Button {
                                        appState.navigate(to: evt)
                                    } label: {
                                        HStack(alignment: .center, spacing: 9) {
                                            Image(systemName: evt.iconName)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(evt.accentColor)
                                                .frame(width: 24, height: 24)
                                                .background(evt.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))

                                            VStack(alignment: .leading, spacing: 1.5) {
                                                HStack(spacing: 5) {
                                                    Text(evt.title)
                                                        .font(.callout.weight(.medium))
                                                        .foregroundStyle(.primary)
                                                        .lineLimit(1)
                                                    Text(evt.detail)
                                                        .font(.caption2.weight(.semibold))
                                                        .padding(.horizontal, 5.5)
                                                        .padding(.vertical, 1)
                                                        .background(evt.accentColor.opacity(0.16), in: Capsule())
                                                        .foregroundStyle(evt.accentColor)
                                                }
                                                if let sub = evt.subtitle, !sub.isEmpty {
                                                    Text(sub)
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(1)
                                                }
                                            }
                                            Spacer(minLength: 4)
                                            Text(relativeTimeLabel(from: evt.timestamp, now: context.date))
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.tertiary)
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 7)
                                        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.06), lineWidth: 1).allowsHitTesting(false))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                // 4. Quiet System Summary Strip
                Divider().opacity(0.45)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 0) {
                        microMetric(value: "\(totalZones)", label: "Lights")
                        Spacer()
                        microMetric(value: "\(appState.allWallControls.count)", label: "Controls")
                        Spacer()
                        Button {
                            appState.viewMode = .connections
                        } label: {
                            microMetric(value: "\(appState.userStore.mirrorGroups.count)", label: "Twin Groups", tint: .cyan)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button {
                            appState.viewMode = .connections
                        } label: {
                            microMetric(value: "\(allScenes.count)", label: "Scenes", tint: .purple)
                        }
                        .buttonStyle(.plain)
                        if !appState.userStore.roomPresets.isEmpty {
                            Spacer()
                            microMetric(value: "\(appState.userStore.roomPresets.count)", label: "Presets", tint: .amberAccent)
                        }
                    }
                    .padding(.horizontal, 4)

                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.caption2)
                            .foregroundStyle(.purple.opacity(0.85))
                        Text("Press ⌘K to ask about any light, keypad, or scene.")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                // Only show onboarding checklist until the home is mapped
                if !isMapped {
                    Divider().opacity(0.45)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Getting Started")
                            .font(.headline)
                        TipRow(icon: "mappin.and.ellipse", color: .amberAccent, text: "Click any room on the floor plan to focus it and pin your lights & wallboxes.")
                        TipRow(icon: "infinity", color: .cyan, text: "Use **Link** anywhere — link identical keypads together, link buttons across rooms, or link paired lights into one.")
                        TipRow(icon: "sparkles", color: .purple, text: "Press **⌘K** to ask Dimwit Copilot questions or propose whole-home scene updates.")
                    }
                }
            }
            .padding(16)
        }
        .onDisappear {
            appState.hoveredPresetPreviewTargets = nil
        }
    }

    private func microMetric(value: String, label: String, tint: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.callout.bold().monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func relativeTimeLabel(from date: Date, now: Date) -> String {
        let sec = max(0, Int(now.timeIntervalSince(date)))
        if sec < 15 { return "Now" }
        if sec < 60 { return "\(sec)s" }
        let min = sec / 60
        if min < 60 { return "\(min)m" }
        return "\(min / 60)h"
    }
}

private struct TipRow: View {
    let icon: String
    let color: Color
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 18)
                .padding(.top, 2)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Compact Photo & Notes Popover Button

private struct MediaPopoverButton: View {
    @Environment(AppState.self) private var appState
    let entityKey: String
    let entityTitle: String

    @State private var showPopover = false

    var body: some View {
        let _ = appState.mediaVersion
        let media = appState.media(for: entityKey)
        let hasContent = media.hasAnyImage || !media.locationNote.isEmpty

        Button {
            showPopover.toggle()
        } label: {
            Label("Photo", systemImage: hasContent ? "photo.fill" : "camera")
                .font(.caption.weight(.medium))
                .foregroundStyle(hasContent ? Color.cyan : Color.primary)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .help(hasContent ? "View or edit photo & location note" : "Add photo or location note")
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            EntityMediaCard(entityKey: entityKey, entityTitle: entityTitle)
                .padding(12)
                .frame(width: 300)
        }
    }
}

// MARK: - Light / Zone Inspector (Live Dimming + Reverse Lookup!)

private struct ZoneInspectorView: View {
    @Environment(AppState.self) private var appState
    let zone: LutronZone
    @State private var showWholeHomeControllers = false

    var body: some View {
        let _ = appState.mediaVersion
        let group = appState.linkedLightGroup(for: zone.href)
        let primaryHref = appState.primaryZoneHref(for: zone.href)
        let level = appState.zoneLevels[primaryHref] ?? 0
        let controllers = appState.combinedControllers(for: zone.href)
        let zFixtures = appState.combinedFixtures(for: zone.href)
        let hardwiredControls = appState.combinedHardwiredControls(for: zone.href)
        let media = appState.media(for: primaryHref)
        let titleForMedia = appState.lightFullDisplayName(for: zone)

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Quick 1-click Back to Room Focus checklist!
                Button {
                    appState.focusRoom(appState.roomId(for: zone))
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.caption2.bold())
                        Text(appState.roomName(for: zone))
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.cyan)
                }
                .buttonStyle(.plain)
                .help("Back to \(appState.roomName(for: zone)) room checklist")

                // Header (combined group name when linked, or RA3 zone name when unlinked)
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let group {
                            HStack(spacing: 6) {
                                Image(systemName: "infinity")
                                    .font(.callout.bold())
                                    .foregroundStyle(group.swiftColor)
                                InlineEditableField(
                                    value: group.name,
                                    placeholder: "Combined Light Name",
                                    badge: nil,
                                    font: .title3.bold(),
                                    onCommit: { newName in
                                        appState.renameLinkedLightGroup(group.id, to: newName)
                                    }
                                )
                            }
                        } else {
                            InlineEditableField(
                                value: zone.name,
                                placeholder: "Light Name",
                                badge: "RA3",
                                font: .title3.bold(),
                                onCommit: { newName in
                                    Task { await appState.renameZone(zone.href, to: newName) }
                                }
                            )
                        }
                        HStack(spacing: 6) {
                            Picker("Room", selection: Binding(
                                get: { appState.roomId(for: zone) },
                                set: { appState.moveZone(primaryHref, toRoom: $0) }
                            )) {
                                ForEach(appState.allRooms) { r in
                                    Text(r.name).tag(r.id)
                                }
                            }
                            .labelsHidden()
                            .controlSize(.small)
                            .frame(maxWidth: 150)

                            Text(group != nil ? "· \(group!.zoneHrefs.count) linked lights" : "· \(zone.controlType)")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }

                // Compact labeled quick-actions row
                HStack(spacing: 6) {
                    let isPulsingThis = appState.isLocatingZone(primaryHref)
                    Button {
                        appState.toggleLocateZone(primaryHref)
                    } label: {
                        Label(isPulsingThis ? "Stop" : "Pulse", systemImage: isPulsingThis ? "stop.circle.fill" : "rays")
                            .font(.caption)
                            .foregroundStyle(isPulsingThis ? Color.amberAccent : Color.primary)
                    }
                    .buttonStyle(.bordered)
                    .tint(isPulsingThis ? .amberAccent : .secondary)
                    .controlSize(.small)
                    .help(isPulsingThis ? "Stop pulsing & restore light" : "Gently pulse this light to locate it in your home")

                    MediaPopoverButton(entityKey: primaryHref, entityTitle: titleForMedia)

                    if let grp = group {
                        Menu {
                            ForEach(grp.zoneHrefs, id: \.self) { mHref in
                                if let mz = appState.zoneByHref[mHref] {
                                    let count = appState.fixtures(for: mHref).count
                                    Button {
                                        appState.viewMode = .floorPlan
                                        appState.placementTarget = .fixture(zoneHref: mHref, kind: .downlight)
                                    } label: {
                                        Label(
                                            count == 0 ? "Place \(mz.name)" : "Add Dot for \(mz.name) (\(count))",
                                            systemImage: "mappin.and.ellipse"
                                        )
                                    }
                                }
                            }
                            if !zFixtures.isEmpty {
                                Divider()
                                Button {
                                    appState.viewMode = .floorPlan
                                    appState.isEditingFloorPlanLayout = true
                                } label: {
                                    Label("Unlock Plan to Drag Dots", systemImage: "lock.open")
                                }
                            }
                        } label: {
                            Label(zFixtures.isEmpty ? "Place" : "Move / +", systemImage: "mappin.and.ellipse")
                                .font(.caption)
                        }
                        .controlSize(.small)
                        .help("Place or move each linked light on the floor plan")
                    } else {
                        Button {
                            appState.viewMode = .floorPlan
                            appState.placementTarget = .fixture(zoneHref: primaryHref, kind: .downlight)
                        } label: {
                            Label(zFixtures.isEmpty ? "Place" : "+ Dot", systemImage: "mappin.and.ellipse")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Click the floor plan to drop a light dot")

                        if !zFixtures.isEmpty {
                            Button {
                                appState.viewMode = .floorPlan
                                appState.isEditingFloorPlanLayout = true
                            } label: {
                                Label("Move", systemImage: "lock.open")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Unlock the floor plan so you can drag this light dot")
                        }
                    }

                    Spacer(minLength: 0)
                }

                // Live Control Card (front & center!)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: level > 0 ? "lightbulb.fill" : "lightbulb")
                            .foregroundStyle(level > 0 ? Color.amberAccent : Color.secondary)
                        Text(zone.isSwitched ? (level > 0 ? "On" : "Off") : "\(level)%")
                            .font(.title2.bold().monospacedDigit())
                            .foregroundStyle(level > 0 ? Color.amberAccent : Color.primary)
                        Spacer()
                        Button(level > 0 ? "Turn Off" : "Turn On") {
                            appState.toggleZone(primaryHref)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(level > 0 ? .gray : .amberAccent)
                        .controlSize(.small)
                    }

                    if zone.isDimmed {
                        let minTrim = appState.lowEndTrim(for: primaryHref)
                        HStack(spacing: 6) {
                            Button {
                                // Exact 1-point decrement for finding the magic low-end trim number!
                                let next = max(0, level - 1)
                                appState.setLiveZoneLevel(primaryHref, level: next, immediate: true)
                            } label: {
                                Image(systemName: "minus")
                                    .font(.system(size: 10, weight: .bold))
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Step down 1% (fine calibration)")

                            TrimAwareSliderTrack(
                                level: Binding(
                                    get: { appState.zoneLevels[primaryHref] ?? 0 },
                                    set: { raw in
                                        let target = (minTrim != nil)
                                            ? appState.snapToLowEndTrim(zoneHref: primaryHref, level: raw)
                                            : raw
                                        appState.setLiveZoneLevel(primaryHref, level: target)
                                    }
                                ),
                                lowEndTrim: minTrim
                            )

                            Button {
                                // Exact 1-point increment
                                let next = min(100, level + 1)
                                appState.setLiveZoneLevel(primaryHref, level: next, immediate: true)
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Step up 1% (fine calibration)")
                        }

                        HStack(spacing: 6) {
                            let presets: [Int] = {
                                if let minTrim, minTrim > 0 && minTrim < 25 {
                                    return [0, minTrim, 50, 75, 100]
                                }
                                return [0, 25, 50, 75, 100]
                            }()
                            ForEach(presets, id: \.self) { pct in
                                let isMinPreset = (minTrim != nil && pct == minTrim)
                                Button(isMinPreset ? "Min \(pct)%" : "\(pct)%") {
                                    appState.setLiveZoneLevel(primaryHref, level: pct, immediate: true)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                                .frame(maxWidth: .infinity)
                            }
                        }

                        // Low-End Trim Calibration Row (find the magic number & save it!)
                        Divider().opacity(0.45)

                        HStack(spacing: 6) {
                            Image(systemName: "dial.low")
                                .font(.caption2)
                                .foregroundStyle(minTrim != nil ? Color.orange : Color.secondary)
                            Text("Low-End Trim:")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)

                            if let minTrim {
                                Text("\(minTrim)%")
                                    .font(.caption.bold().monospacedDigit())
                                    .foregroundStyle(.orange)

                                Button {
                                    let next = max(1, minTrim - 1)
                                    appState.setLowEndTrim(next, for: primaryHref)
                                } label: {
                                    Image(systemName: "minus")
                                        .font(.system(size: 8.5, weight: .bold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)

                                Button {
                                    let next = min(60, minTrim + 1)
                                    appState.setLowEndTrim(next, for: primaryHref)
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.system(size: 8.5, weight: .bold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)

                                Spacer()

                                Button {
                                    appState.pendingColdStartCalibration = PendingColdStartCalibration(
                                        zoneHref: primaryHref,
                                        zoneTitle: titleForMedia
                                    )
                                } label: {
                                    Label("Find Min…", systemImage: "sparkles")
                                        .font(.caption2.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .tint(.orange)
                                .controlSize(.mini)
                                .help("Run a cold-start binary search (Off → Test %) to find the exact flicker-free turn-on threshold")

                                Button("Clear") {
                                    appState.setLowEndTrim(nil, for: primaryHref)
                                }
                                .buttonStyle(.borderless)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            } else {
                                Text("None")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                Spacer()
                                if level > 0 && level <= 60 {
                                    Button("Use \(level)%") {
                                        appState.setLowEndTrim(level, for: primaryHref)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                Button {
                                    appState.pendingColdStartCalibration = PendingColdStartCalibration(
                                        zoneHref: primaryHref,
                                        zoneTitle: titleForMedia
                                    )
                                } label: {
                                    Label("Find Min…", systemImage: "sparkles")
                                        .font(.caption2.weight(.semibold))
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.orange)
                                .controlSize(.mini)
                                .help("Run a cold-start binary search (Off → Test %) to find the exact flicker-free turn-on threshold")
                            }
                        }
                    }
                }
                .padding(12)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.09), lineWidth: 1).allowsHitTesting(false))

                // Linked Lights Card (automatic mismatch detection + quiet Combines line + Unlink!)
                linkedLightSection

                // Compact Photo Card (photos live here in Inspector — never cluttering the floor plan!)
                if media.hasAnyImage || !media.locationNote.isEmpty {
                    let previewImg = appState.mediaStore.image(named: media.photoFilename)
                        ?? appState.mediaStore.image(named: media.illustrationFilename)
                    VStack(alignment: .leading, spacing: 6) {
                        if let img = previewImg {
                            Button {
                                appState.lightboxRequest = LightboxRequest(
                                    entityKey: primaryHref,
                                    title: titleForMedia,
                                    startWithPhoto: true
                                )
                            } label: {
                                Color.clear
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 120)
                                    .overlay {
                                        Image(nsImage: img)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .allowsHitTesting(false)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .contentShape(RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12), lineWidth: 1).allowsHitTesting(false))
                            }
                            .buttonStyle(.plain)
                            .help("Click to view full photo")
                        }
                        if !media.locationNote.isEmpty {
                            Text(media.locationNote)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(8)
                    .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
                }

                // Physical Light Dots on Floor Plan (supports placing each linked circuit separately!)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("On Floor Plan (\(zFixtures.count))")
                            .font(.headline)
                        Spacer()
                    }
                    if let grp = group {
                        ForEach(grp.zoneHrefs, id: \.self) { memberHref in
                            if let mz = appState.zoneByHref[memberHref] {
                                let mDots = appState.fixtures(for: memberHref)
                                let hwNames = appState.allWallControls
                                    .filter { $0.localZoneHrefs.contains(memberHref) }
                                    .map { appState.displayName(for: $0) }
                                    .joined(separator: ", ")
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(mDots.isEmpty ? Color.secondary.opacity(0.4) : Color.amberAccent)
                                        .frame(width: 8, height: 8)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(mz.name)
                                            .font(.caption.weight(.semibold))
                                        if !hwNames.isEmpty {
                                            Text("⚡ Wired to \(hwNames)")
                                                .font(.caption2)
                                                .foregroundStyle(.green)
                                        }
                                    }
                                    Spacer()
                                    if mDots.isEmpty {
                                        Button("Place") {
                                            appState.viewMode = .floorPlan
                                            appState.placementTarget = .fixture(zoneHref: memberHref, kind: .downlight)
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.amberAccent)
                                        .controlSize(.mini)
                                    } else {
                                        Text("\(mDots.count) dot\(mDots.count == 1 ? "" : "s")")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        Button {
                                            appState.viewMode = .floorPlan
                                            appState.placementTarget = .fixture(zoneHref: memberHref, kind: .downlight)
                                        } label: {
                                            Image(systemName: "plus")
                                                .font(.caption2)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                        .help("Add another dot for \(mz.name)")

                                        if let lastFx = mDots.last {
                                            Button(role: .destructive) {
                                                appState.removeFixture(zoneHref: memberHref, fixtureId: lastFx.id)
                                            } label: {
                                                Image(systemName: "trash")
                                                    .font(.caption2)
                                            }
                                            .buttonStyle(.plain)
                                            .foregroundStyle(.secondary)
                                            .help("Remove last dot")
                                        }
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
                            }
                        }
                    } else if zFixtures.isEmpty {
                        Text("Click **Place** above to drop a subtle glowing dot where this light sits on your floor plan.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(zFixtures.enumerated()), id: \.element.fixture.id) { idx, item in
                            let fx = item.fixture
                            let ownerHref = item.zoneHref
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color.amberAccent)
                                    .frame(width: 8, height: 8)
                                Text(zFixtures.count == 1 ? "Light dot placed on plan" : "Light dot #\(idx + 1)")
                                    .font(.caption)
                                Spacer()
                                Button(role: .destructive) {
                                    appState.removeFixture(zoneHref: ownerHref, fixtureId: fx.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption2)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
                        }
                    }
                }

                // Hardwired Local Wall Dimmer(s), Hybrid Keypad(s) & Wired 3-Way Companions
                let companionMatches: [(slot: PassiveWallboxSlot, anchor: LutronKeypadDevice)] = {
                    let memberHrefs = group?.zoneHrefs ?? [zone.href]
                    return memberHrefs.flatMap { appState.wiredCompanions(forZone: $0) }
                }()
                if !hardwiredControls.isEmpty || !companionMatches.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text((hardwiredControls.count + companionMatches.count) > 1 ? "Hardwired Controls" : "Hardwired Dimmer")
                            .font(.headline)
                        ForEach(hardwiredControls) { ctrl in
                            Button {
                                appState.selection = .keypad(ctrl.href)
                                appState.selectedButtonHref = nil
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "bolt.horizontal.fill")
                                        .foregroundStyle(.green)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(appState.displayName(for: ctrl))
                                            .font(.callout.weight(.medium))
                                            .foregroundStyle(.primary)
                                        let circuitNames = ctrl.localZoneHrefs.compactMap { appState.zoneByHref[$0]?.name }.joined(separator: ", ")
                                        Text("\(appState.roomName(for: ctrl)) · \(circuitNames.isEmpty ? ctrl.name : circuitNames)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(8)
                                .background(Color.green.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.green.opacity(0.28), lineWidth: 1).allowsHitTesting(false))
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(companionMatches, id: \.slot.id) { match in
                            Button {
                                appState.selection = .keypad(match.anchor.href)
                                appState.selectedButtonHref = nil
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "bolt.horizontal.fill")
                                        .foregroundStyle(.green.opacity(0.85))
                                    VStack(alignment: .leading, spacing: 1) {
                                        HStack(spacing: 5) {
                                            Text(match.slot.label.isEmpty ? "Wired Companion" : match.slot.label)
                                                .font(.callout.weight(.medium))
                                                .foregroundStyle(.primary)
                                            Text("3-Way Companion")
                                                .font(.system(size: 9, weight: .semibold))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Color.green.opacity(0.18), in: Capsule())
                                                .foregroundStyle(.green)
                                        }
                                        Text("\(appState.roomName(for: match.anchor)) · \(appState.displayName(for: match.anchor)) wallbox")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(8)
                                .background(Color.green.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.green.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [4, 3])).allowsHitTesting(false)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Reverse Lookup: Split cleanly into Room Controls vs Whole-Home Scenes!
                VStack(alignment: .leading, spacing: 8) {
                    let localControllers = controllers.filter { !appState.isWholeHomeButton($0.button, slot: $0.slot) }
                    let wholeHomeControllers = controllers.filter { appState.isWholeHomeButton($0.button, slot: $0.slot) }

                    HStack {
                        Text("Controlled By (\(controllers.count))")
                            .font(.headline)
                        Spacer()
                    }

                    if controllers.isEmpty {
                        Text("No keypad buttons currently target this light.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 6)
                    } else {
                        let mismatchesByButton: [String: LinkedLightButtonMismatch] = {
                            guard let group else { return [:] }
                            let list = appState.auditButtons(for: group)
                            return Dictionary(uniqueKeysWithValues: list.map { ("\($0.button.href)::\($0.slot.rawValue)", $0) })
                        }()

                        if !localControllers.isEmpty {
                            Text("ROOM & LOCAL CONTROLS")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                            ForEach(localControllers) { ref in
                                controllerRow(ref, mismatch: mismatchesByButton["\(ref.button.href)::\(ref.slot.rawValue)"], group: group)
                            }
                        }

                        if !wholeHomeControllers.isEmpty {
                            DisclosureGroup(isExpanded: $showWholeHomeControllers) {
                                VStack(spacing: 6) {
                                    ForEach(wholeHomeControllers) { ref in
                                        controllerRow(ref, mismatch: mismatchesByButton["\(ref.button.href)::\(ref.slot.rawValue)"], group: group)
                                    }
                                }
                                .padding(.top, 6)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "house.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text("Whole-Home Scenes (\(wholeHomeControllers.count))")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(9)
                            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.07), lineWidth: 1).allowsHitTesting(false))
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func controllerRow(_ ref: ControllingButtonRef, mismatch: LinkedLightButtonMismatch?, group: LinkedLightGroup?) -> some View {
        let peers = appState.linkedPeerButtons(for: ref.button.href, slot: ref.slot)
        Button {
            appState.selection = .keypad(ref.keypad.href)
            appState.selectedButtonHref = ref.button.href
            appState.selectedSlot = ref.slot
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "rectangle.grid.1x2.fill")
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(ref.button.displayLabel)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.primary)
                        if ref.slot == .secondary {
                            Text("2nd")
                                .font(.caption2)
                                .padding(.horizontal, 4)
                                .background(Color.white.opacity(0.12), in: Capsule())
                        }
                        if !peers.isEmpty {
                            HStack(spacing: 2) {
                                Image(systemName: "infinity")
                                Text("\(peers.count + 1)")
                            }
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.purple.opacity(0.22), in: Capsule())
                            .foregroundStyle(.purple)
                        }
                    }
                    Text("\(appState.roomName(for: ref.keypad)) · \(appState.displayName(for: ref.keypad))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    if let mismatch, let group {
                        let vals = group.zoneHrefs.map { mismatch.currentByZone[$0] ?? "—" }.joined(separator: " / ")
                        Text(vals)
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(.orange)
                        Text("mismatch")
                            .font(.caption2)
                            .foregroundStyle(.orange.opacity(0.85))
                    } else {
                        Text(ref.assignment.summaryValue)
                            .font(.callout.bold().monospacedDigit())
                            .foregroundStyle(.amberAccent)
                        if ref.assignment.kind == .dimmed {
                            Text("\(ref.assignment.fadeTime)s fade")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(9)
            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(mismatch != nil ? Color.orange.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var linkedLightSection: some View {
        let group = appState.linkedLightGroup(for: zone.href)
        let candidates = appState.compatibleLinkedLightCandidates(for: zone.href)

        if let group {
            let members = group.zoneHrefs.compactMap { appState.zoneByHref[$0] }
            let mismatches = appState.auditButtons(for: group)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("Combines: \(members.map(\.name).joined(separator: " + "))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)

                    Spacer(minLength: 4)

                    if !candidates.isEmpty {
                        Menu {
                            Button("Click Partner on Floor Plan…") {
                                appState.viewMode = .floorPlan
                                appState.lightLinkPickSourceHref = zone.href
                            }
                            Divider()
                            ForEach(candidates) { c in
                                Button("\(appState.roomName(for: c)) · \(c.name)") {
                                    appState.linkLights(sourceHref: zone.href, partnerHref: c.href)
                                }
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption2)
                        }
                        .controlSize(.mini)
                        .help("Add another light to this group")
                    }

                    Button("Unlink") {
                        appState.unlinkLightGroup(group.id)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("Separate back into individual lights")
                }

                // Automatic live check across all keypad buttons
                if mismatches.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(.green)
                        Text("All keypad buttons matched")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                        Text("\(mismatches.count) keypad mismatch\(mismatches.count == 1 ? "" : "es")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("Fix…") {
                            appState.openLinkedLightAudit(for: group)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.amberAccent)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 7))
                }
            }
            .padding(10)
            .background(group.swiftColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(group.swiftColor.opacity(0.35), lineWidth: 1).allowsHitTesting(false))
        } else if !candidates.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "infinity")
                    .foregroundStyle(.amberAccent)
                Text("Link with another light")
                    .font(.caption.weight(.medium))
                Spacer()
                Menu {
                    Button {
                        appState.viewMode = .floorPlan
                        appState.lightLinkPickSourceHref = zone.href
                    } label: {
                        Label("Click Partner on Floor Plan…", systemImage: "map")
                    }
                    Divider()
                    let grouped = Dictionary(grouping: candidates, by: { appState.roomName(for: $0) })
                    ForEach(grouped.keys.sorted(), id: \.self) { rName in
                        Menu(rName) {
                            ForEach(grouped[rName] ?? []) { c in
                                Button(c.name) {
                                    appState.linkLights(sourceHref: zone.href, partnerHref: c.href)
                                }
                            }
                        }
                    }
                } label: {
                    Text("Link…")
                        .font(.caption.weight(.medium))
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.amberAccent.opacity(0.28), lineWidth: 1).allowsHitTesting(false))
        }
    }
}

// MARK: - Keypad Inspector (Zero-Scroll Direct In-Place Button Editor + Links!)

private struct KeypadInspectorView: View {
    @Environment(AppState.self) private var appState
    let keypad: LutronKeypadDevice

    @State private var showNicknameField = false

    private var activeButton: LutronButton? {
        if let selHref = appState.selectedButtonHref,
           let match = keypad.programmedButtons.first(where: { $0.href == selHref }) {
            return match
        }
        return keypad.programmedButtons.first
    }

    var body: some View {
        let isPlaced = appState.gangPin(for: keypad) != nil
        let existingNick = appState.userStore.customDeviceNames[keypad.href] ?? ""
        let siblings = appState.wallboxSiblings(for: keypad)

        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                // Quick 1-click Back to Room Focus checklist!
                Button {
                    appState.focusRoom(appState.roomId(for: keypad))
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.caption2.bold())
                        Text(appState.roomName(for: keypad))
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.cyan)
                }
                .buttonStyle(.plain)
                .help("Back to \(appState.roomName(for: keypad)) room checklist")

                // 1. Clean Single-Row Header: Name on left, Room picker on right!
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        if let stHref = keypad.controlStationHref {
                            InlineEditableField(
                                value: keypad.stationName,
                                placeholder: "Keypad Name",
                                badge: nil,
                                font: .title3.bold(),
                                onCommit: { newName in
                                    Task { await appState.renameControlStation(stHref, to: newName) }
                                }
                            )
                        } else {
                            Text(keypad.shortTitle)
                                .font(.title3.bold())
                        }

                        if !existingNick.isEmpty || showNicknameField {
                            HStack(spacing: 4) {
                                Text("Nickname:")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                InlineEditableField(
                                    value: existingNick,
                                    placeholder: "Local nickname…",
                                    badge: nil,
                                    font: .caption,
                                    foreground: .secondary,
                                    allowEmpty: true,
                                    onCommit: { nick in
                                        appState.setDeviceNickname(keypad.href, to: nick)
                                        if nick.isEmpty { showNicknameField = false }
                                    }
                                )
                            }
                        } else if siblings.count > 1 {
                            Button {
                                showNicknameField = true
                            } label: {
                                Text("+ Nickname this slot")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Spacer(minLength: 6)

                    Picker("Room", selection: Binding(
                        get: { appState.roomId(for: keypad) },
                        set: { appState.moveKeypad(keypad.href, toRoom: $0) }
                    )) {
                        ForEach(appState.allRooms) { r in
                            Text(r.name).tag(r.id)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 145)
                }

                // Generous, zero-truncation action buttons
                HStack(spacing: 7) {
                    if appState.canIdentifyDevice(keypad) {
                        let isFlashing = appState.isLocatingDevice(keypad.href)
                        Button {
                            appState.toggleLocateDevice(keypad)
                        } label: {
                            Label(isFlashing ? "Stop" : "Locate", systemImage: isFlashing ? "stop.circle.fill" : "dot.radiowaves.left.and.right")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(isFlashing ? Color.cyan : Color.primary)
                        }
                        .buttonStyle(.bordered)
                        .tint(isFlashing ? .cyan : .secondary)
                        .controlSize(.regular)
                        .help(isFlashing ? "Stop flashing wall LEDs" : "Flash this physical switch or keypad’s wall LEDs to locate it")
                    }

                    MediaPopoverButton(entityKey: keypad.href, entityTitle: appState.displayName(for: keypad))

                    if isPlaced {
                        Menu {
                            Button {
                                appState.viewMode = .floorPlan
                                appState.placementTarget = .keypad(keypad.href)
                            } label: {
                                Label("Click New Spot to Move", systemImage: "mappin.and.ellipse")
                            }

                            Button {
                                appState.viewMode = .floorPlan
                                appState.isEditingFloorPlanLayout = true
                            } label: {
                                Label("Unlock Plan to Drag Pins", systemImage: "lock.open")
                            }

                            Divider()

                            let isHid = appState.isHiddenControl(keypad.href)
                            Button {
                                appState.setHiddenControl(!isHid, for: keypad.href)
                            } label: {
                                Label(
                                    isHid ? "Show Normally on Plan" : "Mark as Hidden Load Bank",
                                    systemImage: isHid ? "eye" : "eye.slash"
                                )
                            }

                            Divider()

                            Button(role: .destructive) {
                                appState.removeKeypadPin(keypad.href)
                            } label: {
                                Label("Remove from Plan", systemImage: "mappin.slash")
                            }
                        } label: {
                            Label("Move", systemImage: "mappin.and.ellipse")
                                .font(.caption.weight(.medium))
                        } primaryAction: {
                            appState.viewMode = .floorPlan
                            appState.placementTarget = .keypad(keypad.href)
                        }
                        .controlSize(.regular)
                        .help("Click to move this pin on the floor plan, or open menu to unlock dragging / remove")
                    } else {
                        Button {
                            appState.viewMode = .floorPlan
                            appState.placementTarget = .keypad(keypad.href)
                        } label: {
                            Label("Place", systemImage: "mappin.and.ellipse")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                        .help("Click the floor plan to place this switch or keypad")
                    }

                    let gangCandidates = appState.gangCandidates(for: keypad)
                    let wallboxSlots = appState.orderedWallboxSlots(for: siblings)
                    if wallboxSlots.count == 1 && !keypad.isOccupancySensor {
                        Menu {
                            if !gangCandidates.isEmpty {
                                Section("Group with RF Switch in Room") {
                                    ForEach(gangCandidates) { other in
                                        Button("\(appState.displayName(for: other))") {
                                            appState.groupIntoWallbox(deviceHref: keypad.href, partnerHref: other.href)
                                        }
                                    }
                                }
                                Divider()
                            }
                            Section("Add Passive Wallbox Slot") {
                                Button {
                                    appState.addPassiveSlot(to: keypad.href, kind: .wiredCompanion, label: "3-Way Companion")
                                } label: {
                                    Label("Add Wired 3-Way Companion (RD-RD)", systemImage: "bolt.horizontal.fill")
                                }
                                Button {
                                    appState.addPassiveSlot(to: keypad.href, kind: .blankPlate, label: "Blank")
                                } label: {
                                    Label("Add Blank Claro Plate Slot", systemImage: "rectangle.dashed")
                                }
                            }
                        } label: {
                            Label("Gang", systemImage: "rectangle.split.2x1")
                                .font(.caption.weight(.medium))
                        }
                        .controlSize(.regular)
                        .help("Group with another switch, wired 3-way companion, or blank plate in the same wallbox")
                    }

                    if appState.isHiddenControl(keypad.href) {
                        Button {
                            appState.setHiddenControl(false, for: keypad.href)
                        } label: {
                            Label("Hidden", systemImage: "eye.slash")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Concealed behind door/art/closet — click to show normally on floor plan")
                    }

                    Spacer(minLength: 0)
                }

                // 2. Visual Multi-Gang Wallbox (true-to-scale Claro wallplate with RF + 3-way companions + blanks!)
                let allSlots = appState.orderedWallboxSlots(for: siblings)
                if allSlots.count > 1 {
                    let moreCandidates = appState.gangCandidates(for: keypad)
                    let wallFinish = appState.finish(for: keypad.href)
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 6) {
                            Text("\(allSlots.count)-GANG WALLBOX")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.cyan)

                            Spacer()

                            // Shared wallplate finish swatches
                            HStack(spacing: 4) {
                                ForEach(FaceplateFinish.allCases) { f in
                                    Button {
                                        appState.setFinish(f, for: keypad.href)
                                    } label: {
                                        Circle()
                                            .fill(f.swatchColor)
                                            .frame(width: 11, height: 11)
                                            .overlay(
                                                Circle().stroke(
                                                    wallFinish == f ? Color.cyan : Color.white.opacity(0.28),
                                                    lineWidth: wallFinish == f ? 1.8 : 0.8
                                                ).allowsHitTesting(false)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .help("\(f.rawValue) wallplate finish")
                                }
                            }

                            Menu {
                                if !moreCandidates.isEmpty {
                                    Section("Add RF Switch in Room") {
                                        ForEach(moreCandidates) { other in
                                            Button("Add \(appState.displayName(for: other))") {
                                                appState.groupIntoWallbox(deviceHref: keypad.href, partnerHref: other.href)
                                            }
                                        }
                                    }
                                    Divider()
                                }
                                Section("Add Passive Slot") {
                                    Button {
                                        appState.addPassiveSlot(to: keypad.href, kind: .wiredCompanion, label: "3-Way Companion")
                                    } label: {
                                        Label("Add Wired 3-Way Companion (RD-RD)", systemImage: "bolt.horizontal.fill")
                                    }
                                    Button {
                                        appState.addPassiveSlot(to: keypad.href, kind: .blankPlate, label: "Blank")
                                    } label: {
                                        Label("Add Blank Claro Plate Slot", systemImage: "rectangle.dashed")
                                    }
                                }
                            } label: {
                                Image(systemName: "plus.circle")
                                    .font(.caption)
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                            .help("Add an RF switch, wired 3-way companion, or blank slot to this wallbox")

                            if siblings.count > 1 {
                                Button("Ungroup") {
                                    appState.ungroupFromWallbox(deviceHref: keypad.href)
                                }
                                .buttonStyle(.borderless)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .help("Split this RF device out of the multi-gang wallbox")
                            }
                        }

                        MultiGangWallplateView(devices: siblings, selectedHref: keypad.href)
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 11))
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.cyan.opacity(0.25), lineWidth: 1).allowsHitTesting(false))
                }

                // 3. Local Load (for Maestro Wall Dimmers & Hybrid Keypads)
                if !keypad.localZoneHrefs.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(keypad.localZoneHrefs.count > 1 ? "Local Loads" : "Local Load")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                        ForEach(keypad.localZoneHrefs, id: \.self) { zHref in
                            if let z = appState.zoneByHref[zHref] {
                                let lvl = appState.zoneLevels[zHref] ?? 0
                                HStack(spacing: 8) {
                                    Button {
                                        appState.toggleZone(zHref)
                                    } label: {
                                        Image(systemName: lvl > 0 ? "lightbulb.fill" : "lightbulb")
                                            .foregroundStyle(lvl > 0 ? Color.amberAccent : Color.secondary)
                                    }
                                    .buttonStyle(.plain)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(z.displayName)
                                            .font(.caption.weight(.semibold))
                                        if z.isDimmed {
                                            let localTrim = appState.lowEndTrim(for: zHref)
                                            HStack(spacing: 4) {
                                                Button {
                                                    appState.setLiveZoneLevel(zHref, level: max(0, lvl - 1), immediate: true)
                                                } label: {
                                                    Image(systemName: "minus")
                                                        .font(.system(size: 8.5, weight: .bold))
                                                        .frame(width: 16, height: 16)
                                                }
                                                .buttonStyle(.bordered)
                                                .controlSize(.mini)

                                                TrimAwareSliderTrack(
                                                    level: Binding(
                                                        get: { appState.zoneLevels[zHref] ?? 0 },
                                                        set: { raw in
                                                            let target = (localTrim != nil)
                                                                ? appState.snapToLowEndTrim(zoneHref: zHref, level: raw)
                                                                : raw
                                                            appState.setLiveZoneLevel(zHref, level: target)
                                                        }
                                                    ),
                                                    lowEndTrim: localTrim,
                                                    controlSize: .mini
                                                )

                                                Button {
                                                    appState.setLiveZoneLevel(zHref, level: min(100, lvl + 1), immediate: true)
                                                } label: {
                                                    Image(systemName: "plus")
                                                        .font(.system(size: 8.5, weight: .bold))
                                                        .frame(width: 16, height: 16)
                                                }
                                                .buttonStyle(.bordered)
                                                .controlSize(.mini)
                                            }
                                        }
                                    }

                                    Text("\(lvl)%")
                                        .font(.caption.bold().monospacedDigit())
                                        .foregroundStyle(lvl > 0 ? Color.amberAccent : Color.secondary)
                                        .frame(width: 34, alignment: .trailing)

                                    Button {
                                        appState.selection = .zone(zHref)
                                    } label: {
                                        Image(systemName: "arrow.up.right.square")
                                            .font(.caption)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(8)
                                .background(Color.green.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.green.opacity(0.28), lineWidth: 1).allowsHitTesting(false))
                            }
                        }
                    }
                }

                // 4. Compact Mirrored Keypads Bar (1 line!)
                if !keypad.isPhantom && keypad.isPrimaryKeypad {
                    mirrorGroupSection
                }

                // 5. Unified Faceplate + Selected Button Direct Editor (or Wall Dimmer / Motion Sensor Editor!)
                if keypad.isOccupancySensor {
                    OccupancySensorEditorView(sensor: keypad)
                } else if let btn = activeButton {
                    SelectedButtonDirectEditor(
                        keypad: keypad,
                        button: btn,
                        showFaceplate: !keypad.isPhantom && keypad.isPrimaryKeypad && siblings.count == 1
                    )
                } else if !keypad.isPhantom && siblings.count == 1 {
                    wallDimmerFaceplateCard
                }

                // 6. Real Photo Reference (lives cleanly inside Inspector, never covering the floor plan!)
                let kpMedia = appState.media(for: keypad.href)
                if kpMedia.hasAnyImage || !kpMedia.locationNote.isEmpty {
                    let previewImg = appState.mediaStore.image(named: kpMedia.photoFilename)
                        ?? appState.mediaStore.image(named: kpMedia.illustrationFilename)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("Wall Photo", systemImage: "photo")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if previewImg != nil {
                                Button("Expand") {
                                    appState.lightboxRequest = LightboxRequest(
                                        entityKey: keypad.href,
                                        title: appState.displayName(for: keypad),
                                        startWithPhoto: true
                                    )
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                        }
                        if let img = previewImg {
                            Button {
                                appState.lightboxRequest = LightboxRequest(
                                    entityKey: keypad.href,
                                    title: appState.displayName(for: keypad),
                                    startWithPhoto: true
                                )
                            } label: {
                                Color.clear
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 130)
                                    .overlay {
                                        Image(nsImage: img)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .allowsHitTesting(false)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .contentShape(RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12), lineWidth: 1).allowsHitTesting(false))
                            }
                            .buttonStyle(.plain)
                        }
                        if !kpMedia.locationNote.isEmpty {
                            Text(kpMedia.locationNote)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(9)
                    .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(13)
        }
        .onAppear {
            ensureValidButtonSelection()
        }
        .onChange(of: keypad.href) { _, _ in
            showNicknameField = false
            ensureValidButtonSelection()
        }
    }

    private var wallDimmerFaceplateCard: some View {
        let faceplate = KeypadFaceplateView(keypad: keypad)
        let currentFinish = appState.finish(for: keypad.href)
        return HStack(alignment: .top, spacing: 11) {
            faceplate

            VStack(alignment: .leading, spacing: 9) {
                Text(faceplate.hardwareFriendlyName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("COLOR: \(currentFinish.rawValue.uppercased())")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 6) {
                        ForEach(FaceplateFinish.allCases) { f in
                            Button {
                                appState.setFinish(f, for: keypad.href)
                            } label: {
                                Circle()
                                    .fill(f.swatchColor)
                                    .frame(width: 16, height: 16)
                                    .overlay(
                                        Circle().stroke(
                                            currentFinish == f ? Color.cyan : Color.white.opacity(0.28),
                                            lineWidth: currentFinish == f ? 2.2 : 0.9
                                        ).allowsHitTesting(false)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help("\(f.rawValue) finish")
                        }
                    }
                }

                Spacer(minLength: 0)

                Text("Tap paddle to toggle · ▲/▼ to dim")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 215, alignment: .top)
        }
        .padding(10)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
    }
}

// MARK: - Interactive Motion / Occupancy Sensor Editor (Edit Occupied & Unoccupied Lights on RA3!)

private struct OccupancySensorEditorView: View {
    @Environment(AppState.self) private var appState
    let sensor: LutronKeypadDevice

    enum SensorModeTab: String, CaseIterable, Identifiable {
        case occupied = "Motion Detected"
        case unoccupied = "Room Empties"

        var id: String { rawValue }
    }

    @State private var activeTab: SensorModeTab = .occupied
    @State private var draftTargets: [BehaviorTarget] = []
    @State private var mismatchNotes: [String: String] = [:]
    @State private var isDirty = false

    private var activePresetHref: String? {
        switch activeTab {
        case .occupied:   return sensor.occupiedPresetHref
        case .unoccupied: return sensor.unoccupiedPresetHref
        }
    }

    private var liveAssignments: [PresetAssignment] {
        guard let pHref = activePresetHref else { return [] }
        return appState.assignmentsByPreset[pHref] ?? []
    }

    private var syncFingerprint: String {
        let aSig = liveAssignments
            .sorted { $0.zoneHref < $1.zoneHref }
            .map { "\($0.zoneHref)=\($0.summaryValue):\($0.fadeTime)" }
            .joined(separator: "|")
        return "\(sensor.href)::\(activePresetHref ?? "none")::\(aSig)"
    }

    var body: some View {
        let occStatus = appState.occupancyStatus(for: sensor)
        let isOccupied = appState.isOccupied(sensor)
        let battery = appState.sensorBattery[sensor.href] ?? "Unknown"
        let avail = appState.sensorAvailability[sensor.href] ?? "Connected"
        let ringColor: Color = isOccupied ? .green : .teal

        VStack(alignment: .leading, spacing: 12) {
            // Hero card: Lutron Radio Powr Savr Ceiling Puck + Live Status
            HStack(spacing: 14) {
                ZStack {
                    if isOccupied {
                        Circle()
                            .fill(Color.green.opacity(0.18))
                            .frame(width: 76, height: 76)
                    }
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(white: 0.96), Color(white: 0.85)],
                                center: .topLeading,
                                startRadius: 4,
                                endRadius: 38
                            )
                        )
                        .frame(width: 62, height: 62)
                        .overlay(Circle().stroke(ringColor, lineWidth: isOccupied ? 2.5 : 1.2).allowsHitTesting(false))
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)

                    Circle()
                        .fill(Color(white: 0.98))
                        .frame(width: 32, height: 32)
                        .overlay(
                            Image(systemName: "figure.walk.motion")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(isOccupied ? Color.green : Color(white: 0.45))
                        )
                }
                .frame(width: 76, height: 76)

                VStack(alignment: .leading, spacing: 5) {
                    Text("Radio Powr Savr Sensor")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 6) {
                        Circle()
                            .fill(isOccupied ? Color.green : Color.secondary.opacity(0.5))
                            .frame(width: 8, height: 8)
                        Text(occStatus)
                            .font(.headline)
                            .foregroundStyle(isOccupied ? Color.green : Color.primary)
                    }

                    Label("Battery: \(battery)", systemImage: battery.lowercased() == "good" ? "battery.100" : "battery.25")
                        .font(.caption2)
                        .foregroundStyle(battery.lowercased() == "good" ? Color.green : Color.orange)

                    if let model = sensor.modelNumber {
                        Text("\(model) · \(avail)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(11)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(ringColor.opacity(0.35), lineWidth: 1).allowsHitTesting(false))

            // Direct RA3 Preset Editor for Motion Detected & Room Empties!
            if let presetHref = activePresetHref {
                Picker("Trigger", selection: $activeTab) {
                    ForEach(SensorModeTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)

                if isDirty {
                    HStack(spacing: 6) {
                        Button {
                            let toSave = draftTargets
                            let label = activeTab.rawValue
                            isDirty = false
                            Task {
                                await appState.saveSensorPreset(presetHref: presetHref, label: label, targets: toSave)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if appState.isSyncing {
                                    ProgressView().controlSize(.mini)
                                }
                                Text("Save to Motion Sensor")
                                    .font(.caption.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.amberAccent)
                        .controlSize(.small)
                        .disabled(appState.isSyncing)

                        Button("Reset") {
                            reloadDraftFromLive()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                // Header bar: Lights count + Test live + Add Light
                sensorLightsHeaderBar

                if draftTargets.isEmpty {
                    Text("No lights set for **\(activeTab.rawValue)**. Click **+ Light** to add lights.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                } else {
                    VStack(spacing: 6) {
                        ForEach(draftTargets, id: \.zoneHref) { item in
                            let zh = item.zoneHref
                            let zObj = appState.zoneByHref[zh]
                            let displayLabel = zObj.map { appState.lightFullDisplayName(for: $0) } ?? zh
                            let isLinked = appState.linkedLightGroup(for: zh) != nil
                            let isPulsingRow = appState.isLocatingZone(zh)
                            DirectLightSliderRow(
                                target: Binding(
                                    get: { draftTargets.first(where: { $0.zoneHref == zh }) ?? item },
                                    set: { newVal in
                                        if let i = draftTargets.firstIndex(where: { $0.zoneHref == zh }) {
                                            draftTargets[i] = newVal
                                        }
                                    }
                                ),
                                zoneName: displayLabel,
                                isLinkedLight: isLinked,
                                isPulsing: isPulsingRow,
                                lowEndTrim: appState.lowEndTrim(for: zh),
                                mismatchNote: mismatchNotes[zh],
                                onChanged: {
                                    mismatchNotes.removeValue(forKey: zh)
                                    isDirty = true
                                },
                                onLocate: { appState.toggleLocateZone(zh) },
                                onJumpToLight: { appState.selection = .zone(appState.primaryZoneHref(for: zh)) },
                                onRemove: {
                                    draftTargets.removeAll { $0.zoneHref == zh }
                                    mismatchNotes.removeValue(forKey: zh)
                                    isDirty = true
                                }
                            )
                        }
                    }
                }

                Text("Changes save directly to your RadioRA 3 processor and work even when your Mac is off. Sensor countdown time (e.g. 5 / 15 min) is set on the physical puck or in Lutron Designer.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            } else {
                Text("Syncing motion sensor settings from RadioRA 3… Click **Sync** (Cmd+R) if presets haven't loaded yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { reloadDraftFromLive() }
        .onChange(of: syncFingerprint) { _, _ in reloadDraftFromLive() }
    }

    private var sensorLightsHeaderBar: some View {
        let usedZones = Set(draftTargets.map { appState.primaryZoneHref(for: $0.zoneHref) })
        let availableZones = appState.displayZones.filter { !usedZones.contains($0.href) }
        let groupedAvailable = Dictionary(grouping: availableZones, by: { appState.roomName(for: $0) })

        return HStack(spacing: 6) {
            Text("Lights (\(draftTargets.count))")
                .font(.subheadline.weight(.semibold))

            Spacer()

            if !draftTargets.isEmpty {
                Button {
                    appState.previewTargetsLive(draftTargets)
                } label: {
                    Label("Test", systemImage: "play.fill")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Preview these light levels live right now")
            }

            Menu {
                ForEach(groupedAvailable.keys.sorted(), id: \.self) { rName in
                    Menu(rName) {
                        ForEach(groupedAvailable[rName] ?? []) { z in
                            let label = appState.linkedLightGroup(for: z.href) != nil
                                ? "∞ \(appState.lightDisplayName(for: z))"
                                : z.name
                            Button(label) {
                                let defaultOn = activeTab == .occupied
                                draftTargets.append(BehaviorTarget(
                                    zoneHref: z.href,
                                    kind: z.isSwitched ? .switched : .dimmed,
                                    level: defaultOn ? 100 : 0,
                                    switchedOn: defaultOn,
                                    fadeTime: "2",
                                    delayTime: "0"
                                ))
                                isDirty = true
                            }
                        }
                    }
                }
            } label: {
                Label("Add", systemImage: "plus")
                    .font(.caption.weight(.medium))
            }
            .controlSize(.small)
            .disabled(availableZones.isEmpty)
        }
    }

    private func reloadDraftFromLive() {
        let raw = liveAssignments.map { a in
            BehaviorTarget(
                zoneHref: a.zoneHref,
                kind: a.kind,
                level: a.level ?? 0,
                switchedOn: a.switchedOn ?? false,
                fadeTime: a.fadeTime,
                delayTime: a.delayTime
            )
        }
        let (collapsed, notes) = appState.collapseLinkedLightTargets(raw)
        draftTargets = collapsed.sorted { a, b in
            let na = appState.zoneByHref[a.zoneHref].map { appState.lightFullDisplayName(for: $0) } ?? a.zoneHref
            let nb = appState.zoneByHref[b.zoneHref].map { appState.lightFullDisplayName(for: $0) } ?? b.zoneHref
            return na.localizedCaseInsensitiveCompare(nb) == .orderedAscending
        }
        mismatchNotes = notes
        isDirty = false
    }
}

extension KeypadInspectorView {

    fileprivate func ensureValidButtonSelection() {
        guard !keypad.programmedButtons.isEmpty else { return }
        if let sel = appState.selectedButtonHref,
           keypad.programmedButtons.contains(where: { $0.href == sel }) {
            return
        }
        appState.selectedButtonHref = keypad.programmedButtons.first?.href
        appState.selectedSlot = .primary
    }

    @ViewBuilder
    fileprivate var mirrorGroupSection: some View {
        let group = appState.mirrorGroup(for: keypad.href)
        let candidates = appState.compatibleMirrorCandidates(for: keypad.href)

        if let group {
            let members = group.keypadHrefs.compactMap { appState.keypadByHref[$0] }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "infinity")
                        .foregroundStyle(group.swiftColor)
                        .font(.caption.bold())
                    Text("Linked:")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(group.swiftColor)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(members) { m in
                                let isSelf = m.href == keypad.href
                                Button {
                                    appState.selection = .keypad(m.href)
                                    appState.selectedButtonHref = m.programmedButtons.first?.href
                                } label: {
                                    Text(appState.displayName(for: m))
                                        .font(.caption2.weight(isSelf ? .bold : .medium))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(isSelf ? group.swiftColor.opacity(0.28) : Color.white.opacity(0.08), in: Capsule())
                                        .foregroundStyle(isSelf ? Color.white : Color.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !candidates.isEmpty {
                        Menu {
                            Button("Click Keypad on Floor Plan…") {
                                appState.viewMode = .floorPlan
                                appState.mirrorPickSourceHref = keypad.href
                            }
                            Divider()
                            ForEach(candidates) { c in
                                Button("\(appState.roomName(for: c)) · \(appState.displayName(for: c))") {
                                    appState.requestMirrorLink(sourceHref: keypad.href, targetHref: c.href)
                                }
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption2)
                        }
                        .controlSize(.mini)
                        .help("Link another identical keypad")
                    }

                    Button("Unlink") {
                        appState.unmirrorKeypad(keypad.href)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(group.swiftColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(group.swiftColor.opacity(0.45), lineWidth: 1).allowsHitTesting(false))
        } else if !candidates.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "infinity")
                    .font(.caption)
                    .foregroundStyle(.cyan)
                Text("Link whole keypad")
                    .font(.caption.weight(.medium))
                Spacer()
                Menu {
                    Button {
                        appState.viewMode = .floorPlan
                        appState.mirrorPickSourceHref = keypad.href
                    } label: {
                        Label("Click Keypad on Floor Plan…", systemImage: "map")
                    }
                    Divider()
                    ForEach(candidates) { c in
                        Button("\(appState.roomName(for: c)) · \(appState.displayName(for: c))") {
                            appState.requestMirrorLink(sourceHref: keypad.href, targetHref: c.href)
                        }
                    }
                } label: {
                    Text("Link…")
                        .font(.caption.weight(.medium))
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.cyan.opacity(0.28), lineWidth: 1).allowsHitTesting(false))
        }
    }
}

// MARK: - Direct In-Place Button Editor (Edit Lights Right Here — Syncs All Linked Buttons Automatically!)

private struct SelectedButtonDirectEditor: View {
    @Environment(AppState.self) private var appState
    let keypad: LutronKeypadDevice
    let button: LutronButton
    var showFaceplate: Bool = true

    @State private var draftTargets: [BehaviorTarget] = []
    @State private var mismatchNotes: [String: String] = [:]
    @State private var isDirty = false
    @State private var livePreviewWhileEditing = true
    @State private var showOffSliders = false
    @State private var showLadderSheet = false
    @State private var loadedKey: String = ""
    @State private var showEngravingEditor = false
    @State private var showSaveAsSceneSheet = false
    @State private var newVirtualSceneName = ""
    @State private var promoteRoomContext: (roomId: String, roomName: String, targets: [BehaviorTarget])? = nil
    @State private var promoteRoomPresetName = ""

    private var finish: FaceplateFinish {
        appState.finish(for: keypad.href)
    }

    private var activeSlot: PresetSlot {
        appState.selectedSlot
    }

    private var activePresetHref: String? {
        appState.presetHref(for: button, slot: activeSlot)
    }

    private var liveAssignments: [PresetAssignment] {
        guard let pHref = activePresetHref else { return [] }
        return appState.assignmentsByPreset[pHref] ?? []
    }

    private var syncFingerprint: String {
        let aSig = liveAssignments
            .sorted { $0.zoneHref < $1.zoneHref }
            .map { "\($0.zoneHref)=\($0.summaryValue):\($0.fadeTime)" }
            .joined(separator: "|")
        let linkSig = appState.userStore.linkedLightGroups
            .map { "\($0.id.uuidString):\($0.name):\($0.zoneHrefs.joined(separator: ","))" }
            .joined(separator: ";")
        return "\(button.href)::\(activeSlot.rawValue)::\(aSig)::\(linkSig)"
    }

    var body: some View {
        let syncState = appState.syncState(for: button.href, slot: activeSlot)
        let linkedPeers = appState.linkedPeerButtons(for: button.href, slot: activeSlot)
        let mirroredCount = appState.mirroredButtons(for: button).count
        let totalAffected = max(linkedPeers.count + 1, mirroredCount)

        VStack(alignment: .leading, spacing: 11) {
            if showFaceplate {
                // Spacious, luxury hero card: full-width header + larger true-to-scale plate + generous controls!
                let faceplate = KeypadFaceplateView(keypad: keypad)
                let finish = appState.finish(for: keypad.href)
                VStack(alignment: .leading, spacing: 10) {
                    // Full-width top bar: hardware model name + wallplate finish swatches (never clips!)
                    HStack(spacing: 6) {
                        Text(faceplate.hardwareFriendlyName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        HStack(spacing: 5) {
                            ForEach(FaceplateFinish.allCases) { f in
                                Button {
                                    appState.setFinish(f, for: keypad.href)
                                } label: {
                                    Circle()
                                        .fill(f.swatchColor)
                                        .frame(width: 13, height: 13)
                                        .overlay(
                                            Circle().stroke(
                                                finish == f ? Color.cyan : Color.white.opacity(0.28),
                                                lineWidth: finish == f ? 2.0 : 0.8
                                            ).allowsHitTesting(false)
                                        )
                                }
                                .buttonStyle(.plain)
                                .help("\(f.rawValue) wallplate finish")
                            }
                        }
                    }

                    Divider()

                    HStack(alignment: .top, spacing: 14) {
                        faceplate

                        VStack(alignment: .leading, spacing: 11) {
                            // Selected button identity -> click to open Lutron Engraving & Character Picker!
                            let engStyle = appState.engravingStyle(for: button.href, keypad: keypad)
                            let trimmedEng = button.engraving.trimmingCharacters(in: .whitespacesAndNewlines)
                            VStack(alignment: .leading, spacing: 4) {
                                let btnPin = HomePin.button(buttonHref: button.href, slot: activeSlot)
                                let isBtnPinned = appState.isPinnedToHome(btnPin)
                                HStack(spacing: 6) {
                                    Text("BUTTON #\(button.buttonNumber)")
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(.cyan)
                                    Spacer(minLength: 4)
                                    Button {
                                        appState.toggleHomePin(btnPin)
                                    } label: {
                                        Image(systemName: isBtnPinned ? "star.fill" : "star")
                                            .font(.caption2)
                                            .foregroundStyle(isBtnPinned ? Color.amberAccent : Color.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help(isBtnPinned ? "Pinned to Home Quick Controls (click to unpin)" : "Pin '\(button.displayLabel)' to Home Quick Controls")
                                }

                                Button {
                                    showEngravingEditor = true
                                } label: {
                                    HStack(spacing: 6) {
                                        if let icon = engStyle.icon {
                                            Image(systemName: icon.symbol)
                                                .font(.callout)
                                                .foregroundStyle(.cyan)
                                        }
                                        if trimmedEng.isEmpty {
                                            Text(engStyle.icon != nil ? engStyle.icon!.rawValue : "(Blank)")
                                                .font(.title3.weight(.semibold).italic())
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        } else {
                                            Text(trimmedEng.replacingOccurrences(of: "\n", with: " / "))
                                                .font(.title3.bold())
                                                .foregroundStyle(.primary)
                                                .lineLimit(2)
                                        }
                                        Label("Engraving", systemImage: "pencil")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.cyan)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(Color.cyan.opacity(0.14), in: Capsule())
                                            .overlay(
                                                Capsule()
                                                    .stroke(Color.cyan.opacity(0.32), lineWidth: 1)
                                                    .allowsHitTesting(false)
                                            )
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help("Edit Lutron engraving, alignment, icon, or leave blank")
                                .popover(isPresented: $showEngravingEditor, arrowEdge: .leading) {
                                    EngravingEditorView(keypad: keypad, button: button) {
                                        showEngravingEditor = false
                                    }
                                }

                                // Crisp 1-line instant room summary
                                let liveAssigns = appState.presetHref(for: button, slot: activeSlot).flatMap { appState.assignmentsByPreset[$0] } ?? []
                                if !liveAssigns.isEmpty {
                                    Text(appState.sceneSummary(for: liveAssigns))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.top, 2)
                                }
                            }

                            // Big, clear primary Press button
                            Button {
                                appState.pressButtonLive(button.href)
                            } label: {
                                Label("Press Button", systemImage: "play.fill")
                                    .font(.callout.weight(.medium))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.white.opacity(0.16))
                            .controlSize(.regular)
                            .help("Press this button live on your RA3 system")

                            // Clear labeled Locate Lights control
                            if !draftTargets.isEmpty {
                                Menu {
                                    Button {
                                        appState.startStepThroughButton(button: button, slot: activeSlot)
                                    } label: {
                                        Label("Step Through 1-by-1", systemImage: "forward.frame")
                                    }
                                    Button {
                                        appState.togglePulseButtonLights(button: button, slot: activeSlot)
                                    } label: {
                                        Label("Pulse All \(draftTargets.count) Lights", systemImage: "rays")
                                    }
                                } label: {
                                    Label("Locate Lights", systemImage: "rays")
                                        .font(.caption.weight(.medium))
                                        .frame(maxWidth: .infinity)
                                } primaryAction: {
                                    if draftTargets.count == 1, let only = draftTargets.first {
                                        appState.toggleLocateZone(only.zoneHref)
                                    } else {
                                        appState.startStepThroughButton(button: button, slot: activeSlot)
                                    }
                                }
                                .controlSize(.regular)
                                .help("Pulse lights controlled by this button & restore automatically")
                            }

                            // Toggle button callout & Primary / Secondary slot picker (when applicable)
                            if button.isToggle {
                                toggleButtonNotice
                            }

                            // Link Button control
                            compactLinkControl(linkedPeers: linkedPeers)

                            Spacer(minLength: 0)

                            Text("Hover to preview · Double-click to press")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 248, alignment: .top)
                    }
                }
                .padding(12)
                .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
            } else {
                // Clean compact button controls when embedded below a Multi-Gang Wallplate (or Phantom keypad)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text("#\(button.buttonNumber)")
                            .font(.caption2.bold().monospacedDigit())
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.cyan.opacity(0.22), in: RoundedRectangle(cornerRadius: 4))
                            .foregroundStyle(.cyan)

                        if !keypad.isPhantom {
                            let engStyle = appState.engravingStyle(for: button.href, keypad: keypad)
                            let isBlank = button.engraving.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && engStyle.icon == nil
                            Button {
                                showEngravingEditor = true
                            } label: {
                                HStack(spacing: 5) {
                                    if let icon = engStyle.icon {
                                        Image(systemName: icon.symbol)
                                            .font(.caption)
                                            .foregroundStyle(.cyan)
                                    }
                                    Text(isBlank ? "(Blank)" : button.engraving.replacingOccurrences(of: "\n", with: " / "))
                                        .font(.headline)
                                        .foregroundStyle(isBlank ? .secondary : .primary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Label("Engrave", systemImage: "pencil")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.cyan)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.cyan.opacity(0.14), in: Capsule())
                                        .overlay(
                                            Capsule()
                                                .stroke(Color.cyan.opacity(0.32), lineWidth: 1)
                                                .allowsHitTesting(false)
                                        )
                                        .fixedSize()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Edit Lutron button engraving, alignment, icon, or export order sheet")
                            .popover(isPresented: $showEngravingEditor, arrowEdge: .leading) {
                                EngravingEditorView(keypad: keypad, button: button) {
                                    showEngravingEditor = false
                                }
                            }
                        } else {
                            Text(button.displayLabel)
                                .font(.headline)
                        }

                        Spacer()

                        Button {
                            appState.pressButtonLive(button.href)
                        } label: {
                            Label("Press", systemImage: "play.fill")
                                .font(.caption2)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        if !draftTargets.isEmpty {
                            Button {
                                if draftTargets.count == 1, let only = draftTargets.first {
                                    appState.toggleLocateZone(only.zoneHref)
                                } else {
                                    appState.startStepThroughButton(button: button, slot: activeSlot)
                                }
                            } label: {
                                Image(systemName: "rays")
                                    .font(.caption2)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Locate which lights this button controls")
                        }
                    }

                    if button.isToggle {
                        toggleButtonNotice
                    }

                    compactLinkControl(linkedPeers: linkedPeers)
                }
                .padding(9)
                .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
            }

            // Full-width Scene / linked peers / drift banner whenever linked to a Scene or drifted
            if syncState.isDrifted || !linkedPeers.isEmpty || appState.pointer(for: button.href, slot: activeSlot) != nil {
                linkedButtonsStrip(syncState: syncState, linkedPeers: linkedPeers)
            }

            // Save bar whenever user modifies lights (supports saving to shared base OR as a per-button override!)
            if isDirty {
                let currentPtr = appState.pointer(for: button.href, slot: activeSlot)
                let currentBeh = currentPtr.flatMap { appState.behaviorById[$0.behaviorId] }
                let isInheritedWithOverrides = currentPtr?.hasOverrides ?? false

                VStack(spacing: 5) {
                    HStack(spacing: 6) {
                        Button {
                            let toSave = draftTargets
                            isDirty = false
                            Task {
                                await appState.saveButtonTargetsInPlace(
                                    button: button,
                                    slot: activeSlot,
                                    targets: toSave,
                                    asLocalOverride: isInheritedWithOverrides
                                )
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if appState.isSyncing {
                                    ProgressView().controlSize(.mini)
                                }
                                Text(isInheritedWithOverrides
                                     ? "Save Override (this button)"
                                     : (totalAffected > 1 ? "Save (all \(totalAffected) linked)" : "Save to Keypad"))
                                    .font(.caption.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.amberAccent)
                        .controlSize(.small)
                        .disabled(appState.isSyncing)

                        Button("Reset") {
                            reloadDraftFromLive()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    // Secondary choice for linked buttons: either save as a local override OR jump to shared base!
                    if let beh = currentBeh {
                        if !isInheritedWithOverrides {
                            Button {
                                let toSave = draftTargets
                                isDirty = false
                                Task {
                                    await appState.saveButtonTargetsInPlace(
                                        button: button,
                                        slot: activeSlot,
                                        targets: toSave,
                                        asLocalOverride: true
                                    )
                                }
                            } label: {
                                Label("Save as Override for This Button Only (keep '\(beh.name)' unchanged)", systemImage: "arrow.triangle.branch")
                                    .font(.caption2.weight(.medium))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .disabled(appState.isSyncing)
                        }
                    }
                }
            }

            // Inline contextual Smart Fix pill ONLY if this specific button has a real issue!
            inlineButtonAuditPill

            // Lights section immediately below — Bound Room Presets + Active (Lit) vs compact Turning Off!
            lightsHeaderBar

            let activeBindings = appState.effectiveRoomBindings(forButtonHref: button.href, slot: activeSlot)
            let boundZoneHrefs: Set<String> = {
                var set: Set<String> = []
                for b in activeBindings {
                    if let rp = appState.roomPresetById[b.presetId] {
                        for t in appState.expandLinkedLightTargets(rp.targets) {
                            set.insert(appState.primaryZoneHref(for: t.zoneHref))
                        }
                    }
                }
                return set
            }()

            if !activeBindings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("ROOM PRESETS (\(activeBindings.count))")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)

                    ForEach(activeBindings) { binding in
                        BoundRoomPresetCard(
                            binding: binding,
                            onSwapPreset: { newPresetId in
                                if let rp = appState.roomPresetById[newPresetId], livePreviewWhileEditing {
                                    appState.previewTargetsLive(rp.targets)
                                }
                                Task {
                                    await appState.bindRoomPreset(
                                        roomId: binding.roomId,
                                        presetId: newPresetId,
                                        onButton: button,
                                        slot: activeSlot,
                                        currentDraftTargets: draftTargets
                                    )
                                }
                            },
                            onDetachToCustom: {
                                appState.detachRoomPreset(roomId: binding.roomId, onButton: button, slot: activeSlot)
                            },
                            onRemoveRoom: nil
                        )
                    }
                }
            }

            let customTargets = draftTargets.filter { !boundZoneHrefs.contains(appState.primaryZoneHref(for: $0.zoneHref)) }

            if draftTargets.isEmpty && activeBindings.isEmpty {
                Text("No lights assigned yet. Click **+ Add** to snap a Room Preset or assign individual lights.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else if !customTargets.isEmpty {
                let activeTargets = customTargets.filter { isTargetActive($0) }
                let offTargets = customTargets.filter { !isTargetActive($0) }

                if !activeBindings.isEmpty {
                    Text("OTHER LIGHTS (\(customTargets.count))")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }

                if !activeTargets.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(activeTargets, id: \.zoneHref) { target in
                            lightSliderRow(for: target)
                        }
                    }
                } else if !offTargets.isEmpty {
                    Text("All \(offTargets.count) other light\(offTargets.count == 1 ? "" : "s") in this button turn Off.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if !offTargets.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "moon.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                            Text("Turning Off (\(offTargets.count))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(showOffSliders ? "Compact" : "Sliders") {
                                withAnimation(.snappy(duration: 0.16)) {
                                    showOffSliders.toggle()
                                }
                            }
                            .buttonStyle(.borderless)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.top, activeTargets.isEmpty ? 0 : 4)

                        if showOffSliders {
                            VStack(spacing: 6) {
                                ForEach(offTargets, id: \.zoneHref) { target in
                                    lightSliderRow(for: target)
                                }
                            }
                        } else {
                            // Group off lights cleanly by Room so full light names are NEVER truncated!
                            let groupedOff: [(room: String, targets: [BehaviorTarget])] = {
                                var byRoom: [String: [BehaviorTarget]] = [:]
                                for target in offTargets {
                                    let rName = appState.zoneByHref[target.zoneHref].map { appState.roomName(for: $0) } ?? "Other"
                                    byRoom[rName, default: []].append(target)
                                }
                                return byRoom.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.map { r in
                                    let sorted = (byRoom[r] ?? []).sorted { a, b in
                                        let na = appState.zoneByHref[a.zoneHref].map { appState.lightDisplayName(for: $0) } ?? ""
                                        let nb = appState.zoneByHref[b.zoneHref].map { appState.lightDisplayName(for: $0) } ?? ""
                                        return na.localizedCaseInsensitiveCompare(nb) == .orderedAscending
                                    }
                                    return (r, sorted)
                                }
                            }()

                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(groupedOff, id: \.room) { group in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(group.room.uppercased())
                                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                            .tracking(0.7)
                                            .foregroundStyle(.secondary)
                                            .padding(.leading, 2)

                                        ForEach(group.targets, id: \.zoneHref) { target in
                                            let zh = target.zoneHref
                                            let lightName = appState.zoneByHref[zh].map { appState.lightDisplayName(for: $0) } ?? zh
                                            let isLinked = appState.linkedLightGroup(for: zh) != nil
                                            HStack(spacing: 7) {
                                                Button {
                                                    bringTargetOn(zoneHref: zh)
                                                } label: {
                                                    HStack(spacing: 6) {
                                                        Circle()
                                                            .fill(Color.cyan.opacity(0.45))
                                                            .frame(width: 6, height: 6)
                                                        if isLinked {
                                                            Image(systemName: "infinity")
                                                                .font(.system(size: 9, weight: .bold))
                                                                .foregroundStyle(.amberAccent.opacity(0.8))
                                                        }
                                                        Text(lightName)
                                                            .font(.caption.weight(.medium))
                                                            .foregroundStyle(.primary.opacity(0.9))
                                                            .lineLimit(1)
                                                        Spacer(minLength: 4)
                                                        Text("Off")
                                                            .font(.caption2.monospacedDigit())
                                                            .foregroundStyle(.secondary)
                                                    }
                                                    .contentShape(Rectangle())
                                                }
                                                .buttonStyle(.plain)
                                                .help("\(group.room) · \(lightName) — Click to turn On in this scene")

                                                Button {
                                                    draftTargets.removeAll { $0.zoneHref == zh }
                                                    mismatchNotes.removeValue(forKey: zh)
                                                    isDirty = true
                                                } label: {
                                                    Image(systemName: "xmark")
                                                        .font(.system(size: 9, weight: .bold))
                                                        .foregroundStyle(.tertiary)
                                                        .frame(width: 18, height: 18)
                                                }
                                                .buttonStyle(.plain)
                                                .help("Remove \(lightName) from this button")
                                            }
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 5)
                                            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.08), lineWidth: 0.7).allowsHitTesting(false))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            reloadDraftFromLive()
        }
        .onChange(of: syncFingerprint) { _, _ in
            reloadDraftFromLive()
        }
        .sheet(isPresented: $showLadderSheet) {
            LadderScaleSheet(
                keypad: keypad,
                referenceButton: button,
                baseTargets: draftTargets
            )
        }
        .sheet(isPresented: $showSaveAsSceneSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Save as New Scene")
                    .font(.headline)
                Text("Creates a reusable Scene starting from '#\(button.buttonNumber) \(button.displayLabel)' (inheriting its Room Presets & lights) — playable anytime in Dimwit even without a wall button.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("e.g. Party, Movie, Late Night", text: $newVirtualSceneName)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button("Cancel") { showSaveAsSceneSheet = false }
                    Button("Create Scene") {
                        let trimmed = newVirtualSceneName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        appState.duplicateButtonToScene(button: button, slot: activeSlot, name: trimmed)
                        showSaveAsSceneSheet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.amberAccent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(newVirtualSceneName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 360)
        }
        .sheet(isPresented: Binding(
            get: { promoteRoomContext != nil },
            set: { if !$0 { promoteRoomContext = nil } }
        )) {
            if let ctx = promoteRoomContext {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Save \(ctx.roomName) as Room Preset")
                        .font(.headline)
                    Text("Saves these \(ctx.targets.count) \(ctx.roomName) light\(ctx.targets.count == 1 ? "" : "s") as a reusable Preset and links this button to it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("e.g. Bright, Dinner, Lounge, Off", text: $promoteRoomPresetName)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Spacer()
                        Button("Cancel") { promoteRoomContext = nil }
                        Button("Save & Link") {
                            let name = promoteRoomPresetName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !name.isEmpty else { return }
                            let preset = appState.createRoomPreset(roomId: ctx.roomId, name: name, targets: ctx.targets)
                            promoteRoomContext = nil
                            Task {
                                await appState.bindRoomPreset(
                                    roomId: ctx.roomId,
                                    presetId: preset.id,
                                    onButton: button,
                                    slot: activeSlot,
                                    currentDraftTargets: draftTargets
                                )
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.amberAccent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(promoteRoomPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(20)
                .frame(width: 360)
            }
        }
    }

    private func applyQuickScale(percent: Int) {
        let scaled = appState.scaledTargets(from: draftTargets, percent: percent, belowTrim: .clampToTrim)
        draftTargets = scaled
        isDirty = true
        if livePreviewWhileEditing {
            for t in scaled {
                let lvl = t.kind == .dimmed ? t.level : (t.switchedOn ? 100 : 0)
                appState.setLiveZoneLevel(t.zoneHref, level: lvl, immediate: true)
            }
        }
    }

    private func isTargetActive(_ target: BehaviorTarget) -> Bool {
        target.kind == .dimmed ? (target.level > 0) : target.switchedOn
    }

    private func bringTargetOn(zoneHref zh: String) {
        guard let idx = draftTargets.firstIndex(where: { $0.zoneHref == zh }) else { return }
        if draftTargets[idx].kind == .dimmed {
            let minTrim = appState.lowEndTrim(for: zh) ?? 1
            draftTargets[idx].level = max(50, minTrim)
        } else {
            draftTargets[idx].switchedOn = true
        }
        isDirty = true
        if livePreviewWhileEditing {
            let t = draftTargets[idx]
            let lvl = t.kind == .dimmed ? t.level : (t.switchedOn ? 100 : 0)
            appState.setLiveZoneLevel(zh, level: lvl, immediate: true)
        }
    }

    private func targetBinding(forZoneHref zh: String, fallback: BehaviorTarget) -> Binding<BehaviorTarget> {
        Binding(
            get: { draftTargets.first(where: { $0.zoneHref == zh }) ?? fallback },
            set: { newVal in
                if let idx = draftTargets.firstIndex(where: { $0.zoneHref == zh }) {
                    draftTargets[idx] = newVal
                }
            }
        )
    }

    @ViewBuilder
    private func lightSliderRow(for fallbackTarget: BehaviorTarget) -> some View {
        let zh = fallbackTarget.zoneHref
        let zObj = appState.zoneByHref[zh]
        let displayLabel = zObj.map { appState.lightFullDisplayName(for: $0) } ?? zh
        let isLinked = appState.linkedLightGroup(for: zh) != nil
        let isPulsingRow = appState.isLocatingZone(zh)
        DirectLightSliderRow(
            target: targetBinding(forZoneHref: zh, fallback: fallbackTarget),
            zoneName: displayLabel,
            isLinkedLight: isLinked,
            isPulsing: isPulsingRow,
            lowEndTrim: appState.lowEndTrim(for: zh),
            mismatchNote: mismatchNotes[zh],
            onChanged: {
                mismatchNotes.removeValue(forKey: zh)
                isDirty = true
                if livePreviewWhileEditing, let t = draftTargets.first(where: { $0.zoneHref == zh }) {
                    let lvl = t.kind == .dimmed ? t.level : (t.switchedOn ? 100 : 0)
                    appState.setLiveZoneLevel(zh, level: lvl)
                }
            },
            onLocate: {
                appState.toggleLocateZone(zh)
            },
            onJumpToLight: { appState.selection = .zone(appState.primaryZoneHref(for: zh)) },
            onRemove: {
                draftTargets.removeAll { $0.zoneHref == zh }
                mismatchNotes.removeValue(forKey: zh)
                isDirty = true
            }
        )
    }

    @ViewBuilder
    private var inlineButtonAuditPill: some View {
        let belowTrimIndices: [Int] = draftTargets.indices.filter { idx in
            let t = draftTargets[idx]
            guard t.kind == .dimmed, t.level > 0,
                  let minTrim = appState.lowEndTrim(for: t.zoneHref) else { return false }
            return t.level < minTrim
        }
        let missingOffZones: [String] = {
            if appState.userStore.dismissedAuditIds.contains("incomplete-off::\(button.href)") {
                return []
            }
            let label = button.displayLabel.lowercased()
            let isAwayOrAllOff = label.contains("away") || label.contains("all off")
            let isGoodnight = label.contains("goodnight")
            guard isAwayOrAllOff || isGoodnight else { return [] }
            let offTargets = draftTargets.filter { !isTargetActive($0) }
            guard offTargets.count >= 10 else { return [] }
            let covered = Set(draftTargets.map { appState.primaryZoneHref(for: $0.zoneHref) })

            if isGoodnight && !isAwayOrAllOff {
                let sensorRoomIds = Set(appState.keypads.filter(\.isOccupancySensor).map { appState.roomId(for: $0) })
                let lightTouchedRooms = Set(offTargets.compactMap { t -> String? in
                    guard let z = appState.zoneByHref[t.zoneHref], !appState.isFanOrUnsafeToPulse(z) else { return nil }
                    return appState.roomId(for: z)
                }).subtracting(sensorRoomIds)
                return appState.displayZones
                    .filter { !appState.isFanOrUnsafeToPulse($0) && lightTouchedRooms.contains(appState.roomId(for: $0)) && !covered.contains($0.href) }
                    .map(\.href)
            }

            return appState.displayZones
                .filter { !appState.isFanOrUnsafeToPulse($0) && !covered.contains($0.href) }
                .map(\.href)
        }()

        if !belowTrimIndices.isEmpty {
            let summaryText: String = {
                if belowTrimIndices.count == 1, let idx = belowTrimIndices.first {
                    let t = draftTargets[idx]
                    let name = appState.zoneByHref[t.zoneHref].map { appState.lightFullDisplayName(for: $0) } ?? t.zoneHref
                    let minTrim = appState.lowEndTrim(for: t.zoneHref) ?? 0
                    return "\(name) (\(t.level)% < \(minTrim)% min)"
                } else {
                    let names = belowTrimIndices.prefix(2).compactMap { idx -> String? in
                        let zh = draftTargets[idx].zoneHref
                        return appState.zoneByHref[zh].map { appState.lightDisplayName(for: $0) }
                    }.joined(separator: ", ")
                    let extra = belowTrimIndices.count > 2 ? " +\(belowTrimIndices.count - 2)" : ""
                    return "\(belowTrimIndices.count) below trim: \(names)\(extra)"
                }
            }()
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                Button {
                    if let firstIdx = belowTrimIndices.first {
                        appState.selection = .zone(appState.primaryZoneHref(for: draftTargets[firstIdx].zoneHref))
                    }
                } label: {
                    Text(summaryText)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .buttonStyle(.plain)
                .help("Click to inspect this light's Low-End Trim setting")
                Spacer(minLength: 4)
                Button("Raise to Trim") {
                    for idx in belowTrimIndices {
                        if let minTrim = appState.lowEndTrim(for: draftTargets[idx].zoneHref) {
                            draftTargets[idx].level = minTrim
                        }
                    }
                    isDirty = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.mini)
                .fixedSize()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.35), lineWidth: 1).allowsHitTesting(false))
        } else if !missingOffZones.isEmpty && missingOffZones.count <= 15 {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                Text("Misses \(missingOffZones.count) light\(missingOffZones.count == 1 ? "" : "s") in home")
                    .font(.caption2.weight(.medium))
                Spacer()
                Button("Add All as Off") {
                    for zh in missingOffZones {
                        let z = appState.zoneByHref[zh]
                        draftTargets.append(BehaviorTarget(
                            zoneHref: zh,
                            kind: (z?.isSwitched ?? false) ? .switched : .dimmed,
                            level: 0,
                            switchedOn: false,
                            fadeTime: "2",
                            delayTime: "0"
                        ))
                    }
                    isDirty = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.mini)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.35), lineWidth: 1).allowsHitTesting(false))
        }
    }

    @ViewBuilder
    private var toggleButtonNotice: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Label("Toggle", systemImage: "arrow.2.squarepath")
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.18), in: Capsule())
                    .foregroundStyle(.orange)

                if button.secondaryPresetHref != nil {
                    Spacer(minLength: 4)
                    Picker("Slot", selection: Binding(
                        get: { appState.selectedSlot },
                        set: { appState.selectedSlot = $0 }
                    )) {
                        Text("On").tag(PresetSlot.primary)
                        Text("Off").tag(PresetSlot.secondary)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .controlSize(.mini)
                    .fixedSize()
                }
            }
            Text("Pressing twice toggles off. Converting Toggle → Scene requires Lutron Designer.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.orange.opacity(0.24), lineWidth: 1).allowsHitTesting(false))
    }

    @ViewBuilder
    private func compactLinkControl(
        linkedPeers: [(pointer: ButtonPointer, button: LutronButton, keypad: LutronKeypadDevice)]
    ) -> some View {
        let twinGroup = appState.mirrorGroup(for: keypad.href)
        let otherKeypads = appState.primaryKeypads.filter { other in
            if other.href == keypad.href { return false }
            if let twinGroup, twinGroup.keypadHrefs.contains(other.href) { return false }
            return !other.programmedButtons.isEmpty
        }

        // Hide redundant "Link Another..." inside the faceplate card when the purple Scene bar below already has + and Unlink!
        if !otherKeypads.isEmpty && linkedPeers.isEmpty && appState.pointer(for: button.href, slot: activeSlot) == nil {
            Button {
                appState.pendingButtonLinkPicker = PendingButtonLinkPicker(
                    keypadHref: keypad.href,
                    buttonHref: button.href,
                    slot: activeSlot
                )
            } label: {
                Label("Link Button…", systemImage: "infinity")
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .help("Link this button with another keypad button or Scene so they stay in sync")
        }
    }

    private func reloadDraftFromLive() {
        let raw = liveAssignments.map { a in
            BehaviorTarget(
                zoneHref: a.zoneHref,
                kind: a.kind,
                level: a.level ?? 0,
                switchedOn: a.switchedOn ?? false,
                fadeTime: a.fadeTime,
                delayTime: a.delayTime
            )
        }
        let (collapsed, notes) = appState.collapseLinkedLightTargets(raw)
        draftTargets = collapsed.sorted { a, b in
            let na = appState.zoneByHref[a.zoneHref].map { appState.lightFullDisplayName(for: $0) } ?? a.zoneHref
            let nb = appState.zoneByHref[b.zoneHref].map { appState.lightFullDisplayName(for: $0) } ?? b.zoneHref
            return na.localizedCaseInsensitiveCompare(nb) == .orderedAscending
        }
        mismatchNotes = notes
        isDirty = false
        loadedKey = syncFingerprint
    }

    private var lightsHeaderBar: some View {
        let usedZones = Set(draftTargets.map { appState.primaryZoneHref(for: $0.zoneHref) })
        let availableZones = appState.displayZones.filter { !usedZones.contains($0.href) }
        let groupedAvailable = Dictionary(grouping: availableZones, by: { appState.roomName(for: $0) })
        let roomsWithPresets = appState.allRooms.filter {
            !appState.roomPresets(forRoom: $0.id).isEmpty || !appState.discoveredRoomPresets(forRoom: $0.id).isEmpty
        }
        let activeBoundRoomIds = Set(appState.effectiveRoomBindings(forButtonHref: button.href, slot: activeSlot).map(\.roomId))
        let customRoomsInDraft: [(roomId: String, roomName: String, targets: [BehaviorTarget])] = {
            var grouped: [String: [BehaviorTarget]] = [:]
            for t in draftTargets {
                guard let z = appState.zoneByHref[t.zoneHref] else { continue }
                let rid = appState.roomId(for: z)
                if !activeBoundRoomIds.contains(rid) {
                    grouped[rid, default: []].append(t)
                }
            }
            return grouped.compactMap { rid, ts in
                guard let rName = appState.room(byId: rid)?.name else { return nil }
                return (rid, rName, ts)
            }.sorted { $0.roomName.localizedCaseInsensitiveCompare($1.roomName) == .orderedAscending }
        }()

        return HStack(spacing: 6) {
            Text("Lights (\(draftTargets.count))")
                .font(.subheadline.weight(.semibold))

            Spacer()

            Toggle(isOn: $livePreviewWhileEditing) {
                Label("Live", systemImage: livePreviewWhileEditing ? "bolt.fill" : "bolt.slash")
                    .font(.caption.weight(.medium))
            }
            .toggleStyle(.button)
            .buttonStyle(.bordered)
            .tint(livePreviewWhileEditing ? .green : .secondary)
            .controlSize(.small)
            .help("Dim lights live in the room as you adjust sliders below")

            if !draftTargets.isEmpty {
                Button {
                    draftTargets = appState.capturedLiveTargets(from: draftTargets)
                    isDirty = true
                } label: {
                    Label("Capture", systemImage: "camera.aperture")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
                .tint(.amberAccent)
                .controlSize(.small)
                .fixedSize()
                .help("Snapshot your home’s current real-world light levels into this button (respecting Low-End Trims)")
            }

            Menu {
                if !roomsWithPresets.isEmpty {
                    Section("Snap Room Preset") {
                        ForEach(roomsWithPresets) { room in
                            let saved = appState.roomPresets(forRoom: room.id)
                            let disc = appState.discoveredRoomPresets(forRoom: room.id)
                            Menu(room.name) {
                                if !saved.isEmpty {
                                    Section("Saved Presets") {
                                        ForEach(saved) { rp in
                                            Button {
                                                if livePreviewWhileEditing {
                                                    appState.previewTargetsLive(rp.targets)
                                                }
                                                Task {
                                                    await appState.bindRoomPreset(
                                                        roomId: room.id,
                                                        presetId: rp.id,
                                                        onButton: button,
                                                        slot: activeSlot,
                                                        currentDraftTargets: draftTargets
                                                    )
                                                }
                                            } label: {
                                                Label(rp.name, systemImage: rp.autoSymbol)
                                            }
                                        }
                                    }
                                }
                                if !disc.isEmpty {
                                    Section("From \(room.name) Buttons") {
                                        ForEach(disc) { item in
                                            let allOff = item.targets.allSatisfy { $0.kind == .dimmed ? $0.level == 0 : !$0.switchedOn }
                                            let sym = RoomPreset.inferredSymbol(for: item.suggestedName, isAllOff: allOff)
                                            Button {
                                                let rp = appState.promoteDiscoveredPreset(item, autoLink: true)
                                                if livePreviewWhileEditing {
                                                    appState.previewTargetsLive(rp.targets)
                                                }
                                                Task {
                                                    await appState.bindRoomPreset(
                                                        roomId: room.id,
                                                        presetId: rp.id,
                                                        onButton: button,
                                                        slot: activeSlot,
                                                        currentDraftTargets: draftTargets
                                                    )
                                                }
                                            } label: {
                                                Label(item.suggestedName, systemImage: sym)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if !availableZones.isEmpty { Divider() }
                }
                if !availableZones.isEmpty {
                    Section("Individual Lights") {
                        ForEach(groupedAvailable.keys.sorted(), id: \.self) { rName in
                            Menu(rName) {
                                ForEach(groupedAvailable[rName] ?? []) { z in
                                    let label = appState.linkedLightGroup(for: z.href) != nil
                                        ? "∞ \(appState.lightDisplayName(for: z))"
                                        : z.name
                                    Button(label) {
                                        let currentLvl = appState.zoneLevels[z.href] ?? 100
                                        draftTargets.append(BehaviorTarget(
                                            zoneHref: z.href,
                                            kind: z.isSwitched ? .switched : .dimmed,
                                            level: z.isSwitched ? (currentLvl > 0 ? 100 : 0) : (currentLvl > 0 ? currentLvl : 100),
                                            switchedOn: true,
                                            fadeTime: "2",
                                            delayTime: "0"
                                        ))
                                        isDirty = true
                                    }
                                }
                            }
                        }
                    }
                }
            } label: {
                Label("Add", systemImage: "plus")
                    .font(.caption.weight(.medium))
            }
            .controlSize(.small)
            .fixedSize()
            .disabled(availableZones.isEmpty && roomsWithPresets.isEmpty)

            if !draftTargets.isEmpty {
                Menu {
                    Section("Scale Levels (Trim-Safe)") {
                        Button("Brighter (+15%)") { applyQuickScale(percent: 115) }
                        Button("Dimmer (−15%)") { applyQuickScale(percent: 85) }
                        Divider()
                        Button("Scale to 75%") { applyQuickScale(percent: 75) }
                        Button("Scale to 50%") { applyQuickScale(percent: 50) }
                        Button("Scale to 25%") { applyQuickScale(percent: 25) }
                    }
                    if keypad.programmedButtons.count >= 2 {
                        Divider()
                        Button {
                            showLadderSheet = true
                        } label: {
                            Label("Auto-Fill Keypad Ladder…", systemImage: "chart.bar.fill")
                        }
                    }
                    if !customRoomsInDraft.isEmpty {
                        Divider()
                        Menu("Save Room as Preset…") {
                            ForEach(customRoomsInDraft, id: \.roomId) { item in
                                Button("\(item.roomName) (\(item.targets.count) light\(item.targets.count == 1 ? "" : "s"))") {
                                    promoteRoomPresetName = button.displayLabel
                                    promoteRoomContext = item
                                }
                            }
                        }
                    }
                    Divider()
                    Button {
                        newVirtualSceneName = "\(button.displayLabel) Copy"
                        showSaveAsSceneSheet = true
                    } label: {
                        Label("Duplicate as New Scene…", systemImage: "sparkles")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Scale levels, auto-fill keypad ladder, save room as Preset, or duplicate as Scene")
            }
        }
    }

    @ViewBuilder
    private func linkedButtonsStrip(
        syncState: ButtonSyncState,
        linkedPeers: [(pointer: ButtonPointer, button: LutronButton, keypad: LutronKeypadDevice)]
    ) -> some View {
        let twinGroup = appState.mirrorGroup(for: keypad.href)
        let otherKeypads = appState.primaryKeypads.filter { other in
            if other.href == keypad.href { return false }
            if let twinGroup, twinGroup.keypadHrefs.contains(other.href) { return false }
            return !other.programmedButtons.isEmpty
        }

        if case .drifted(_, let diffs) = syncState {
            VStack(alignment: .leading, spacing: 6) {
                Text("Changed outside Dimwit (\(diffs.count) diff\(diffs.count == 1 ? "" : "s")):")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                ForEach(diffs.prefix(3), id: \.self) { d in
                    let zName = appState.zoneByHref[d.zoneHref]?.displayName ?? d.zoneHref
                    Text("• \(zName): linked=\(d.expected ?? "removed") vs wall=\(d.actual ?? "missing")")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let ptr = appState.pointer(for: button.href, slot: activeSlot) {
                    HStack(spacing: 5) {
                        Button("Restore Link") {
                            Task { await appState.resolveDriftPushClass(pointer: ptr) }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .controlSize(.mini)

                        Button("Update All Linked") {
                            Task { await appState.resolveDriftPullToClass(pointer: ptr, syncSiblings: true) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Button("Unlink") {
                            appState.breakLink(buttonHref: button.href, slot: activeSlot)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }
            .padding(8)
            .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.40), lineWidth: 1).allowsHitTesting(false))
        } else if !linkedPeers.isEmpty || appState.pointer(for: button.href, slot: activeSlot) != nil {
            let myPtr = appState.pointer(for: button.href, slot: activeSlot)
            let myBeh = myPtr.flatMap { appState.behaviorById[$0.behaviorId] }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: linkedPeers.isEmpty ? (myBeh?.autoSymbol ?? "sparkles") : "infinity")
                        .font(.caption2.bold())
                        .foregroundStyle(.purple)
                    if let beh = myBeh, let ptr = myPtr, ptr.hasOverrides {
                        Text("Scene: \(beh.name) +\(ptr.overrideCount)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.purple)
                    } else if let beh = myBeh {
                        Text(linkedPeers.isEmpty ? "Scene: \(beh.name)" : "Scene: \(beh.name) (\(linkedPeers.count + 1))")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.purple)
                    } else {
                        Text("Linked with \(linkedPeers.count) other button\(linkedPeers.count == 1 ? "" : "s")")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.purple)
                    }
                    Spacer()

                    if let beh = myBeh {
                        Button("Edit Scene") {
                            appState.selection = .behavior(beh.id)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .help("Edit the '\(beh.name)' Scene and its Room Presets")
                    }

                    if !otherKeypads.isEmpty {
                        Menu {
                            ForEach(otherKeypads) { okp in
                                Menu("\(appState.roomName(for: okp)) · \(appState.displayName(for: okp))") {
                                    ForEach(okp.programmedButtons) { obtn in
                                        Button("#\(obtn.buttonNumber) \(obtn.displayLabel)") {
                                            appState.requestDirectButtonToButtonLink(button: button, slot: activeSlot, peerButton: obtn)
                                        }
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption2)
                        }
                        .controlSize(.mini)
                        .help("Link another button to this group")
                    }

                    Button("Unlink") {
                        appState.breakLink(buttonHref: button.href, slot: activeSlot)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                if let ptr = myPtr, ptr.hasOverrides {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.amberAccent)
                        Text(appState.overrideSummary(for: ptr))
                            .font(.caption2)
                            .foregroundStyle(.amberAccent)
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        Button("Reset") {
                            Task { await appState.clearButtonOverrides(button: button, slot: activeSlot) }
                        }
                        .buttonStyle(.plain)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .help("Remove local overrides and snap back to pure shared base")
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.amberAccent.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(linkedPeers, id: \.pointer.id) { peer in
                            Button {
                                appState.selection = .keypad(peer.keypad.href)
                                appState.selectedButtonHref = peer.button.href
                                appState.selectedSlot = peer.pointer.slot
                            } label: {
                                Text("\(appState.displayName(for: peer.keypad)) · \(peer.button.displayLabel)")
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.purple.opacity(0.18), in: Capsule())
                                    .foregroundStyle(.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(8)
            .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.purple.opacity(0.35), lineWidth: 1).allowsHitTesting(false))
        } else if !otherKeypads.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "infinity")
                    .font(.caption2)
                    .foregroundStyle(.purple)
                Text("Independent button")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    appState.pendingButtonLinkPicker = PendingButtonLinkPicker(
                        keypadHref: keypad.href,
                        buttonHref: button.href,
                        slot: activeSlot
                    )
                } label: {
                    Label("Link Button…", systemImage: "link.badge.plus")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 7))
        }
    }
}

private struct TrimAwareSliderTrack: View {
    @Binding var level: Int
    let lowEndTrim: Int?
    var controlSize: ControlSize = .regular

    @State private var isDragging = false
    @State private var localValue: Double = 0

    var body: some View {
        Slider(
            value: Binding(
                get: { isDragging ? localValue : Double(level) },
                set: { newVal in
                    localValue = newVal
                    let intVal = Int(newVal.rounded())
                    if intVal != level {
                        level = intVal
                    }
                }
            ),
            in: 0...100,
            step: 1,
            onEditingChanged: { editing in
                isDragging = editing
                if !editing {
                    localValue = Double(level)
                }
            }
        )
        .onAppear { localValue = Double(level) }
        .onChange(of: level) { _, newVal in
            if !isDragging { localValue = Double(newVal) }
        }
        .tint(Color.amberAccent)
        .controlSize(controlSize)
        .background(alignment: .leading) {
            if let trim = lowEndTrim, trim > 0 {
                GeometryReader { geo in
                    let frac = CGFloat(min(60, trim)) / 100.0
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.orange.opacity(0.32))
                        .frame(width: max(4, geo.size.width * frac), height: 4)
                        .position(x: max(4, geo.size.width * frac) / 2, y: geo.size.height / 2)
                }
                .allowsHitTesting(false)
            }
        }
    }
}

private struct DirectLightSliderRow: View {
    @Binding var target: BehaviorTarget
    let zoneName: String
    var isLinkedLight: Bool = false
    var isPulsing: Bool = false
    var lowEndTrim: Int? = nil
    var mismatchNote: String? = nil
    let onChanged: () -> Void
    let onLocate: () -> Void
    let onJumpToLight: () -> Void
    let onRemove: () -> Void

    private var isBelowTrim: Bool {
        guard target.kind == .dimmed, let trim = lowEndTrim else { return false }
        return target.level > 0 && target.level < trim
    }

    private func snap(_ raw: Int) -> Int {
        let clamped = max(0, min(100, raw))
        if clamped > 0, let trim = lowEndTrim, clamped < trim { return trim }
        return clamped
    }

    var body: some View {
        let rowStroke: Color = isPulsing
            ? Color.amberAccent.opacity(0.85)
            : ((mismatchNote != nil || isBelowTrim) ? Color.orange.opacity(0.50) : Color.clear)
        let locateColor: Color = isPulsing ? Color.amberAccent : Color.secondary.opacity(0.75)

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Button(action: onLocate) {
                    Image(systemName: isPulsing ? "stop.circle.fill" : "rays")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(locateColor)
                }
                .buttonStyle(.plain)
                .help(isPulsing ? "Stop pulsing & restore light" : "Pulse this load gently to locate it")

                Button(action: onJumpToLight) {
                    HStack(spacing: 4) {
                        if isLinkedLight {
                            Image(systemName: "infinity")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.amberAccent)
                        }
                        Text(zoneName)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)

                if let mismatchNote {
                    Text(mismatchNote)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.orange.opacity(0.22), in: Capsule())
                        .foregroundStyle(.orange)
                        .help("Linked loads currently differ on this button — adjust and Save to match")
                } else if isBelowTrim, let trim = lowEndTrim {
                    Text("below \(trim)%")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.orange.opacity(0.22), in: Capsule())
                        .foregroundStyle(.orange)
                        .help("Below this load's \(trim)% Low-End Trim")
                }

                Spacer(minLength: 4)

                if target.kind == .dimmed {
                    Text("\(target.level)%")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(isBelowTrim ? Color.orange : (target.level > 0 ? Color.amberAccent : Color.secondary))
                        .frame(width: 34, alignment: .trailing)
                } else {
                    Toggle("", isOn: Binding(
                        get: { target.switchedOn },
                        set: {
                            target.switchedOn = $0
                            onChanged()
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                }

                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Remove load from this preset")
            }

            if target.kind == .dimmed {
                HStack(spacing: 4) {
                    Button {
                        let next: Int
                        if let trim = lowEndTrim, target.level == trim {
                            next = 0
                        } else {
                            next = snap(target.level - 1)
                        }
                        if target.level != next {
                            target.level = next
                            onChanged()
                        }
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 8.5, weight: .bold))
                            .frame(width: 16, height: 16)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    TrimAwareSliderTrack(
                        level: Binding(
                            get: { target.level },
                            set: { raw in
                                let newVal = snap(raw)
                                if target.level != newVal {
                                    target.level = newVal
                                    onChanged()
                                }
                            }
                        ),
                        lowEndTrim: lowEndTrim,
                        controlSize: .mini
                    )

                    Button {
                        let next: Int
                        if let trim = lowEndTrim, target.level == 0 {
                            next = trim
                        } else {
                            next = snap(target.level + 1)
                        }
                        if target.level != next {
                            target.level = next
                            onChanged()
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 8.5, weight: .bold))
                            .frame(width: 16, height: 16)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    HStack(spacing: 2) {
                        TextField("2", text: Binding(
                            get: { target.fadeTime },
                            set: {
                                target.fadeTime = $0
                                onChanged()
                            }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 28)
                        .controlSize(.mini)
                        Text("s")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .help("Fade time in seconds")
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(rowStroke, lineWidth: isPulsing ? 1.4 : 1).allowsHitTesting(false)
        )
    }
}

// MARK: - Scene Inspector (Supports Both Wall-Mapped & Unmapped Scenes + Composed Room Presets!)

private struct LinkedButtonsInspectorView: View {
    @Environment(AppState.self) private var appState
    let behavior: LightingBehavior

    @State private var draft: LightingBehavior
    @State private var hasUnsavedChanges = false
    @State private var showDuplicateSheet = false
    @State private var duplicateName = ""

    private let palette = ["#A78BFA", "#F59E0B", "#38BDF8", "#34D399", "#FB7185", "#F97316"]

    init(behavior: LightingBehavior) {
        self.behavior = behavior
        self._draft = State(initialValue: behavior)
    }

    var body: some View {
        let links = appState.linkedButtons(for: behavior.id)
        let compiled = appState.compiledTargets(for: draft)
        let roomsWithPresets = appState.allRooms.filter {
            !appState.roomPresets(forRoom: $0.id).isEmpty || !appState.discoveredRoomPresets(forRoom: $0.id).isEmpty
        }

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Scene Header + Live Play + Duplicate + Delete
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        let scenePin = HomePin.scene(behavior.id)
                        let isScenePinned = appState.isPinnedToHome(scenePin)
                        Image(systemName: draft.autoSymbol)
                            .foregroundStyle(draft.swiftColor)
                            .fontWeight(.bold)
                        Text(links.isEmpty ? "Scene (Unmapped)" : "Scene · \(links.count) Button\(links.count == 1 ? "" : "s")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            appState.toggleHomePin(scenePin)
                        } label: {
                            Image(systemName: isScenePinned ? "star.fill" : "star")
                                .font(.caption2)
                                .foregroundStyle(isScenePinned ? Color.amberAccent : Color.secondary)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .help(isScenePinned ? "Pinned to Home Quick Controls (click to unpin)" : "Pin '\(draft.name)' to Home Quick Controls")

                        Button {
                            duplicateName = "\(draft.name) Copy"
                            showDuplicateSheet = true
                        } label: {
                            Label("Duplicate", systemImage: "plus.square.on.square")
                                .font(.caption2)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .help("Create a new Scene starting from '\(draft.name)' (e.g. Party from Lounge)")

                        Button(role: .destructive) {
                            appState.deleteBehavior(behavior.id)
                        } label: {
                            Label(links.isEmpty ? "Delete" : "Unlink & Delete", systemImage: "trash")
                                .font(.caption2)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .help("Delete this Scene (physical keypad buttons keep their current light levels)")
                    }

                    TextField("Scene Name", text: $draft.name)
                        .textFieldStyle(.roundedBorder)
                        .font(.headline)
                        .onChange(of: draft.name) { _, _ in hasUnsavedChanges = true }

                    HStack(spacing: 8) {
                        ForEach(palette, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 15, height: 15)
                                .overlay(
                                    Circle().stroke(Color.white, lineWidth: draft.colorHex == hex ? 2.0 : 0).allowsHitTesting(false)
                                )
                                .onTapGesture {
                                    draft.colorHex = hex
                                    hasUnsavedChanges = true
                                }
                        }
                        Spacer()
                        Button {
                            appState.activateScene(draft)
                        } label: {
                            Label("Run Live", systemImage: "play.fill")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(draft.swiftColor)
                        .controlSize(.small)
                        .disabled(compiled.isEmpty)
                        .help("Fire all \(compiled.count) compiled light(s) in '\(draft.name)' live right now")
                    }

                    // Top Save Bar whenever Scene name, presets, or lights change (no scrolling down to save!)
                    if hasUnsavedChanges {
                        HStack(spacing: 6) {
                            Button {
                                let toSave = draft
                                hasUnsavedChanges = false
                                Task { await appState.saveBehaviorAndPushAll(toSave) }
                            } label: {
                                HStack(spacing: 4) {
                                    if appState.isSyncing { ProgressView().controlSize(.mini) }
                                    Text(links.isEmpty
                                         ? "Save Scene"
                                         : "Save & Push (\(links.count) button\(links.count == 1 ? "" : "s"))")
                                        .font(.caption.weight(.semibold))
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.amberAccent)
                            .controlSize(.small)
                            .disabled(appState.isSyncing || draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button("Reset") {
                                draft = behavior
                                hasUnsavedChanges = false
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.top, 2)
                    }
                }

                Divider()

                // 2. Composed Room Presets (1-Level Composition!)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("ROOM PRESETS (\(draft.roomPresetRefs.count))")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Menu {
                            if roomsWithPresets.isEmpty {
                                Text("No room presets or button settings found")
                            } else {
                                ForEach(roomsWithPresets) { room in
                                    let saved = appState.roomPresets(forRoom: room.id)
                                    let disc = appState.discoveredRoomPresets(forRoom: room.id)
                                    Menu(room.name) {
                                        if !saved.isEmpty {
                                            Section("Saved Presets") {
                                                ForEach(saved) { rp in
                                                    Button {
                                                        draft.roomPresetRefs.removeAll { $0.roomId == room.id }
                                                        draft.roomPresetRefs.append(RoomPresetBinding(roomId: room.id, presetId: rp.id))
                                                        let rpZones = Set(appState.expandLinkedLightTargets(rp.targets).map(\.zoneHref))
                                                        draft.targets.removeAll { rpZones.contains($0.zoneHref) }
                                                        hasUnsavedChanges = true
                                                        appState.previewTargetsLive(rp.targets)
                                                    } label: {
                                                        Label(rp.name, systemImage: rp.autoSymbol)
                                                    }
                                                }
                                            }
                                        }
                                        if !disc.isEmpty {
                                            Section("From \(room.name) Buttons") {
                                                ForEach(disc) { item in
                                                    let allOff = item.targets.allSatisfy { $0.kind == .dimmed ? $0.level == 0 : !$0.switchedOn }
                                                    let sym = RoomPreset.inferredSymbol(for: item.suggestedName, isAllOff: allOff)
                                                    Button {
                                                        let rp = appState.promoteDiscoveredPreset(item, autoLink: true)
                                                        draft.roomPresetRefs.removeAll { $0.roomId == room.id }
                                                        draft.roomPresetRefs.append(RoomPresetBinding(roomId: room.id, presetId: rp.id))
                                                        let rpZones = Set(appState.expandLinkedLightTargets(rp.targets).map(\.zoneHref))
                                                        draft.targets.removeAll { rpZones.contains($0.zoneHref) }
                                                        hasUnsavedChanges = true
                                                        appState.previewTargetsLive(rp.targets)
                                                    } label: {
                                                        Label(item.suggestedName, systemImage: sym)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label("Add Room Preset", systemImage: "plus")
                                .font(.caption2.weight(.semibold))
                        }
                        .controlSize(.mini)
                    }

                    if draft.roomPresetRefs.isEmpty {
                        Text("Snap saved Room Presets here to build this Scene from reusable room blocks.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(draft.roomPresetRefs) { binding in
                            BoundRoomPresetCard(
                                binding: binding,
                                onSwapPreset: { newPresetId in
                                    if let idx = draft.roomPresetRefs.firstIndex(where: { $0.roomId == binding.roomId }) {
                                        draft.roomPresetRefs[idx].presetId = newPresetId
                                        hasUnsavedChanges = true
                                        if let rp = appState.roomPresetById[newPresetId] {
                                            appState.previewTargetsLive(rp.targets)
                                        }
                                    }
                                },
                                onDetachToCustom: {
                                    if let rp = appState.roomPresetById[binding.presetId] {
                                        var map = Dictionary(uniqueKeysWithValues: draft.targets.map { ($0.zoneHref, $0) })
                                        for t in appState.expandLinkedLightTargets(rp.targets) { map[t.zoneHref] = t }
                                        draft.targets = map.values.sorted { $0.zoneHref < $1.zoneHref }
                                    }
                                    draft.roomPresetRefs.removeAll { $0.roomId == binding.roomId }
                                    hasUnsavedChanges = true
                                },
                                onRemoveRoom: {
                                    draft.roomPresetRefs.removeAll { $0.roomId == binding.roomId }
                                    hasUnsavedChanges = true
                                }
                            )
                        }
                    }
                }

                Divider()

                // 3. Mapped Keypad Buttons (works cleanly with 0, 1, or many!)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("MAPPED BUTTONS (\(links.count))")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Menu {
                            ForEach(appState.primaryKeypads) { kp in
                                Menu("\(appState.roomName(for: kp)) · \(appState.displayName(for: kp))") {
                                    ForEach(kp.programmedButtons) { btn in
                                        Button("#\(btn.buttonNumber) \(btn.displayLabel)") {
                                            appState.requestButtonLink(button: btn, slot: .primary, toBehaviorId: behavior.id)
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label("Map to Button", systemImage: "plus")
                                .font(.caption2.weight(.semibold))
                        }
                        .controlSize(.mini)
                    }

                    if links.isEmpty {
                        Text("Not mapped to a wall keypad — run anytime from Dimwit, or map to any keypad button (including a Phantom Keypad for Siri/HomeKit).")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(links, id: \.pointer.id) { item in
                            HStack(spacing: 8) {
                                Image(systemName: item.state.isDrifted ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                    .foregroundStyle(item.state.isDrifted ? .orange : .green)
                                    .font(.caption)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 5) {
                                        Text("\(appState.roomName(for: item.keypad)) · \(appState.displayName(for: item.keypad))")
                                            .font(.caption.weight(.semibold))
                                        if item.pointer.hasOverrides {
                                            Text("+\(item.pointer.overrideCount)")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(.amberAccent)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Color.amberAccent.opacity(0.16), in: Capsule())
                                        }
                                    }
                                    Text("Btn #\(item.button.buttonNumber): \(item.button.displayLabel)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    if item.pointer.hasOverrides {
                                        Text(appState.overrideSummary(for: item.pointer))
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(.amberAccent.opacity(0.9))
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Button {
                                    appState.selection = .keypad(item.keypad.href)
                                    appState.selectedButtonHref = item.button.href
                                    appState.selectedSlot = item.pointer.slot
                                } label: {
                                    Image(systemName: "arrow.up.right.square")
                                        .font(.caption)
                                }
                                .buttonStyle(.plain)
                                .help("Inspect keypad")

                                Button {
                                    appState.breakLink(buttonHref: item.button.href, slot: item.pointer.slot)
                                } label: {
                                    Image(systemName: "link.badge.minus")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Unlink button")
                            }
                            .padding(8)
                            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                        }
                    }
                }

                Divider()

                // 4. Additional / Direct Lights (Custom lights alongside Room Presets)
                if !draft.targets.isEmpty {
                    Button {
                        draft.targets = appState.capturedLiveTargets(from: draft.targets)
                        hasUnsavedChanges = true
                    } label: {
                        Label("Capture Live Levels (Direct Lights)", systemImage: "camera.aperture")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(draft.swiftColor)
                    .controlSize(.small)
                    .help("Snapshot current real-world brightness for the direct lights below")
                }

                TargetListEditorView(
                    targets: $draft.targets,
                    saveTitle: links.isEmpty
                        ? "Save Scene"
                        : "Save & Push to \(links.count) Linked Button\(links.count == 1 ? "" : "s")",
                    onSave: { newTargets in
                        draft.targets = newTargets
                        hasUnsavedChanges = false
                        Task { await appState.saveBehaviorAndPushAll(draft) }
                    },
                    onCancel: nil
                )
            }
            .padding(14)
        }
        .onChange(of: behavior) { _, newVal in
            if !hasUnsavedChanges {
                draft = newVal
            }
        }
        .onChange(of: draft.targets) { _, newTargets in
            if newTargets != behavior.targets {
                hasUnsavedChanges = true
            }
        }
        .sheet(isPresented: $showDuplicateSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Duplicate Scene")
                    .font(.headline)
                Text("Creates a new unmapped Scene inheriting all Room Presets & lights from '\(draft.name)'.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("e.g. Party, Movie, Cleaning", text: $duplicateName)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button("Cancel") { showDuplicateSheet = false }
                    Button("Create Scene") {
                        let trimmed = duplicateName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        appState.duplicateScene(draft, name: trimmed)
                        showDuplicateSheet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.amberAccent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(duplicateName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 340)
        }
        .id(behavior.id)
    }
}

// MARK: - Reusable Zone Target Matrix Editor

struct TargetListEditorView: View {
    @Environment(AppState.self) private var appState
    @Binding var targets: [BehaviorTarget]
    let saveTitle: String
    let onSave: ([BehaviorTarget]) -> Void
    let onCancel: (() -> Void)?

    var body: some View {
        let usedZones = Set(targets.map { appState.primaryZoneHref(for: $0.zoneHref) })
        let availableZones = appState.displayZones.filter { !usedZones.contains($0.href) }
        let groupedAvailable = Dictionary(grouping: availableZones, by: { appState.roomName(for: $0) })

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Lights (\(targets.count))")
                    .font(.headline)
                Spacer()
                Menu {
                    ForEach(groupedAvailable.keys.sorted(), id: \.self) { area in
                        Menu(area) {
                            ForEach(groupedAvailable[area] ?? []) { z in
                                let label = appState.linkedLightGroup(for: z.href) != nil
                                    ? "∞ \(appState.lightDisplayName(for: z))"
                                    : z.name
                                Button(label) {
                                    let currentLvl = appState.zoneLevels[z.href] ?? 100
                                    targets.append(BehaviorTarget(
                                        zoneHref: z.href,
                                        kind: z.isSwitched ? .switched : .dimmed,
                                        level: z.isSwitched ? (currentLvl > 0 ? 100 : 0) : (currentLvl > 0 ? currentLvl : 100),
                                        switchedOn: true,
                                        fadeTime: "2",
                                        delayTime: "0"
                                    ))
                                }
                            }
                        }
                    }
                } label: {
                    Label("Add Light", systemImage: "plus")
                        .font(.caption)
                }
                .controlSize(.small)
                .disabled(availableZones.isEmpty)
            }

            if targets.isEmpty {
                Text("Add optional individual lights alongside your Room Presets.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(targets, id: \.zoneHref) { item in
                    let zh = item.zoneHref
                    let label = appState.zoneByHref[zh].map { appState.lightFullDisplayName(for: $0) } ?? zh
                    TargetRowEditor(
                        target: Binding(
                            get: { targets.first(where: { $0.zoneHref == zh }) ?? item },
                            set: { newVal in
                                if let i = targets.firstIndex(where: { $0.zoneHref == zh }) {
                                    targets[i] = newVal
                                }
                            }
                        ),
                        zoneName: label,
                        onRemove: {
                            let groupHrefs = Set(appState.linkedLightGroup(for: zh)?.zoneHrefs ?? [zh])
                            targets.removeAll { groupHrefs.contains($0.zoneHref) }
                        }
                    )
                }
            }

            HStack(spacing: 8) {
                if let onCancel {
                    Button("Cancel", action: onCancel)
                        .buttonStyle(.bordered)
                }
                Button {
                    onSave(targets)
                } label: {
                    HStack {
                        if appState.isSyncing {
                            ProgressView().controlSize(.small)
                        }
                        Text(saveTitle)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.amberAccent)
                .disabled(appState.isSyncing)
            }
            .padding(.top, 4)
        }
    }
}

private struct TargetRowEditor: View {
    @Binding var target: BehaviorTarget
    let zoneName: String
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(zoneName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                if target.kind == .dimmed {
                    Text("\(target.level)%")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(Color.amberAccent)
                } else {
                    Toggle("", isOn: $target.switchedOn)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                }
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            if target.kind == .dimmed {
                HStack(spacing: 8) {
                    Slider(
                        value: Binding(
                            get: { Double(target.level) },
                            set: { target.level = Int($0.rounded()) }
                        ),
                        in: 0...100,
                        step: 1
                    )
                    .tint(Color.amberAccent)
                    .controlSize(.small)

                    HStack(spacing: 2) {
                        TextField("2", text: $target.fadeTime)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 34)
                            .controlSize(.mini)
                        Text("s")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .help("Fade time in seconds")
                }
            }
        }
        .padding(8)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
    }
}

// MARK: - Room Inspector (Stay-in-Room Workstation: Test, Pulse, Rename & Pin Without Leaving!)

private struct RoomInspectorView: View {
    @Environment(AppState.self) private var appState
    let room: DimwitRoom

    @State private var showDeleteSheet = false
    @State private var fallbackRoomId: String = ""
    @State private var showWallDimmers = false

    var body: some View {
        let roomZones = appState.displayZones.filter { appState.roomId(for: $0) == room.id }
        let roomWallboxes = appState.wallboxGroups(inRoom: room.id)
        let keypadWallboxes = roomWallboxes.filter { wb in
            wb.devices.contains { $0.isPrimaryKeypad || $0.isOccupancySensor }
        }
        let dimmerWallboxes = roomWallboxes.filter { wb in
            !wb.devices.contains { $0.isPrimaryKeypad || $0.isOccupancySensor }
        }
        let hasKeypads = keypadWallboxes.contains { wb in wb.devices.contains { $0.isPrimaryKeypad && !$0.isOccupancySensor } }
        let hasSensors = keypadWallboxes.contains { wb in wb.devices.contains { $0.isOccupancySensor } }
        let keypadSectionTitle: String = {
            if hasKeypads && hasSensors { return "KEYPADS & SENSORS" }
            if hasSensors { return "SENSORS" }
            return "KEYPADS"
        }()
        let unplacedDimmerCount = dimmerWallboxes.filter { appState.gangPin(for: $0.lead) == nil }.count
        let otherRooms = appState.allRooms.filter { $0.id != room.id }
        let otherZones = appState.displayZones.filter { appState.roomId(for: $0) != room.id }
        let otherKeypads = appState.allWallControls.filter { appState.roomId(for: $0) != room.id && (!$0.isPhantom || appState.showPhantomKeypads) }
        let linkedFP = appState.linkedFloorPlanRooms(forRoom: room.id)
        let allFP = appState.apartment.rooms.filter { $0.category != "core" }
        let isZoomedHere = appState.focusedRoomId == room.id
        let canZoomHere = appState.floorPlanBounds(forRoom: room.id) != nil
        let roomLive = appState.roomLiveAverage(forRoom: room.id)
        let litLightCount = roomZones.filter {
            !appState.isFanOrUnsafeToPulse($0) && (appState.zoneLevels[appState.primaryZoneHref(for: $0.href)] ?? 0) > 0
        }.count
        let unplacedLightCount = roomZones.filter { appState.combinedFixtures(for: $0.href).isEmpty }.count

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Clean Room Header
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        InlineEditableField(
                            value: room.name,
                            placeholder: "Room Name",
                            badge: nil,
                            font: .title2.bold(),
                            showPencilOnlyOnHover: true,
                            onCommit: { newName in
                                Task { await appState.renameRoom(id: room.id, to: newName) }
                            }
                        )
                        HStack(spacing: 5) {
                            Text("\(roomZones.count) light\(roomZones.count == 1 ? "" : "s")")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            if !keypadWallboxes.isEmpty {
                                Text("·")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                let unit = hasKeypads ? "keypad" : "sensor"
                                Text("\(keypadWallboxes.count) \(unit)\(keypadWallboxes.count == 1 ? "" : "s")")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            if roomLive.anyOn {
                                Text("·")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                Text("\(litLightCount) on · \(roomLive.avgPercent)%")
                                    .font(.caption2.weight(.medium).monospacedDigit())
                                    .foregroundStyle(.amberAccent)
                            }
                            if unplacedLightCount > 0 {
                                Text("·")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                Text("\(unplacedLightCount) unplaced")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.cyan)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    if canZoomHere {
                        Button {
                            appState.viewMode = .floorPlan
                            if isZoomedHere {
                                appState.exitRoomFocus(clearSelection: false)
                            } else {
                                appState.focusedRoomId = room.id
                            }
                        } label: {
                            Label(
                                isZoomedHere ? "Whole Plan" : "Zoom",
                                systemImage: isZoomedHere ? "arrow.up.left.and.arrow.down.right" : "viewfinder"
                            )
                            .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .tint(isZoomedHere ? .cyan : .secondary)
                        .controlSize(.small)
                        .help(isZoomedHere ? "Zoom back out to the whole apartment" : "Zoom floor plan into \(room.name)")
                    }

                    Menu {
                        if !otherZones.isEmpty {
                            Menu("Move Light Here") {
                                ForEach(otherZones) { z in
                                    Button("\(appState.roomName(for: z)) · \(appState.lightDisplayName(for: z))") {
                                        appState.moveZone(z.href, toRoom: room.id)
                                    }
                                }
                            }
                        }
                        if !otherKeypads.isEmpty {
                            Menu("Move Control Here") {
                                ForEach(otherKeypads) { kp in
                                    Button("\(appState.roomName(for: kp)) · \(appState.displayName(for: kp))") {
                                        appState.moveKeypad(kp.href, toRoom: room.id)
                                    }
                                }
                            }
                        }
                        Menu("Floor Plan Area") {
                            ForEach(allFP) { fp in
                                let isLinked = linkedFP.contains { $0.id == fp.id }
                                Button {
                                    appState.toggleFloorPlanLink(floorPlanRoomId: fp.id, roomId: room.id)
                                } label: {
                                    if isLinked {
                                        Label(fp.name, systemImage: "checkmark")
                                    } else {
                                        Text(fp.name)
                                    }
                                }
                            }
                            Divider()
                            Button("Auto-Connect All Rooms") {
                                appState.autoConnectFloorPlanRooms()
                            }
                        }
                        Divider()
                        Button(role: .destructive) {
                            fallbackRoomId = otherRooms.first?.id ?? ""
                            if roomZones.isEmpty && roomWallboxes.isEmpty {
                                appState.deleteOrHideRoom(id: room.id, reassignTo: nil)
                            } else {
                                showDeleteSheet = true
                            }
                        } label: {
                            Label(room.isNativeRA3 ? "Hide Room" : "Delete Room", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                // 2. Keypads & Sensors First (front-and-center, with 1-click button chips!)
                if !keypadWallboxes.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("\(keypadSectionTitle) (\(keypadWallboxes.count))")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.9)
                            .foregroundStyle(.secondary)

                        ForEach(keypadWallboxes) { wb in
                            RoomWallboxRow(wallbox: wb, showButtonChips: true)
                        }
                    }
                }

                // 3. Room Presets (Live Halo Strip + Snapshot + Auto-Discovery)
                if !roomZones.isEmpty {
                    RoomPresetsSectionView(room: room)
                }

                // 4. Lights (Master Room Bar paired directly with individual lights)
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Text("LIGHTS (\(roomZones.count))")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.9)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if roomZones.count > 1 {
                            Button("All Off") {
                                appState.setRoomLiveLevel(roomId: room.id, level: 0, immediate: true)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)

                            Button("All On") {
                                appState.setRoomLiveLevel(roomId: room.id, level: 100, immediate: true)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.amberAccent)
                            .controlSize(.mini)
                        }
                    }

                    if roomZones.count > 1 {
                        HStack(spacing: 8) {
                            Image(systemName: roomLive.anyOn ? "lightbulb.fill" : "lightbulb")
                                .font(.caption)
                                .foregroundStyle(roomLive.anyOn ? Color.amberAccent : Color.secondary)
                            Text("All · \(roomLive.avgPercent)%")
                                .font(.caption2.bold().monospacedDigit())
                                .foregroundStyle(roomLive.anyOn ? .primary : .secondary)
                                .frame(minWidth: 54, alignment: .leading)
                            Slider(
                                value: Binding(
                                    get: { Double(roomLive.avgPercent) },
                                    set: { appState.setRoomLiveLevel(roomId: room.id, level: Int($0.rounded())) }
                                ),
                                in: 0...100,
                                step: 1
                            )
                            .tint(.amberAccent)
                            .controlSize(.mini)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
                    }

                    if roomZones.isEmpty {
                        Text("No lights in this room yet.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(roomZones) { z in
                            RoomLightRow(zone: z)
                        }
                    }
                }

                // 5. Plain Wall Dimmers & Switches (collapsed quietly by default)
                if !dimmerWallboxes.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Button {
                            withAnimation(.snappy(duration: 0.18)) {
                                showWallDimmers.toggle()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: showWallDimmers ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 10)
                                Text("WALL DIMMERS & SWITCHES (\(dimmerWallboxes.count))")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .tracking(0.9)
                                    .foregroundStyle(.secondary)
                                if !showWallDimmers && unplacedDimmerCount > 0 {
                                    Text("\(unplacedDimmerCount) unplaced")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(.cyan)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.cyan.opacity(0.14), in: Capsule())
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if showWallDimmers {
                            ForEach(dimmerWallboxes) { wb in
                                RoomWallboxRow(wallbox: wb, showButtonChips: false)
                            }
                        }
                    }
                }
            }
            .padding(14)
        }
        .id(room.id)
        .onDisappear {
            appState.previewButtonHref = nil
        }
        .sheet(isPresented: $showDeleteSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("\(room.isNativeRA3 ? "Hide" : "Delete") '\(room.name)'?")
                    .font(.headline)
                Text("This room currently contains \(roomZones.count) light(s) and \(roomWallboxes.count) control group(s). Choose which room to move them to:")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("Move to Room", selection: $fallbackRoomId) {
                    ForEach(otherRooms) { r in
                        Text(r.name).tag(r.id)
                    }
                }
                .pickerStyle(.menu)

                HStack {
                    Spacer()
                    Button("Cancel") { showDeleteSheet = false }
                    Button(room.isNativeRA3 ? "Move & Hide" : "Move & Delete", role: .destructive) {
                        appState.deleteOrHideRoom(id: room.id, reassignTo: fallbackRoomId.isEmpty ? nil : fallbackRoomId)
                        showDeleteSheet = false
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
            .frame(width: 380)
        }
    }
}

private struct RoomLightRow: View {
    @Environment(AppState.self) private var appState
    let zone: LutronZone

    @State private var isHovered = false

    var body: some View {
        let group = appState.linkedLightGroup(for: zone.href)
        let primaryHref = appState.primaryZoneHref(for: zone.href)
        let lvl = appState.zoneLevels[primaryHref] ?? 0
        let isOn = lvl > 0
        let isPulsing = appState.isLocatingZone(primaryHref)
        let isPinningThis: Bool = {
            if case .fixture(let targetHref, _) = appState.placementTarget {
                return appState.primaryZoneHref(for: targetHref) == primaryHref
            }
            return false
        }()
        let zFixtures = appState.combinedFixtures(for: zone.href)
        let isPlaced = !zFixtures.isEmpty
        let localTrim = appState.lowEndTrim(for: primaryHref)
        let canPulse = !appState.isFanOrUnsafeToPulse(zone)

        let cardBorder: Color = {
            if isPinningThis { return Color.cyan.opacity(0.85) }
            if isPulsing { return Color.amberAccent.opacity(0.85) }
            if isHovered { return Color.white.opacity(0.18) }
            return Color.white.opacity(0.08)
        }()
        let cardBg: Color = {
            if isPinningThis { return Color.cyan.opacity(0.10) }
            if isPulsing { return Color.amberAccent.opacity(0.10) }
            if isHovered { return Color.white.opacity(0.075) }
            return Color.white.opacity(0.045)
        }()

        VStack(alignment: .leading, spacing: 7) {
            // Top Line: Toggle Bulb + Clean Name (hover pencil) + Hover Pulse + Live % + Chevron
            HStack(spacing: 7) {
                Button {
                    appState.toggleZone(primaryHref)
                } label: {
                    Image(systemName: isOn ? "lightbulb.fill" : "lightbulb")
                        .font(.callout)
                        .foregroundStyle(isOn ? Color.amberAccent : Color.secondary)
                        .frame(width: 20)
                }
                .buttonStyle(.plain)
                .help(isOn ? "Turn off live" : "Turn on live")

                if let grp = group {
                    Image(systemName: "infinity")
                        .font(.caption2.bold())
                        .foregroundStyle(grp.swiftColor)
                    InlineEditableField(
                        value: grp.name,
                        placeholder: "Light Name",
                        badge: nil,
                        font: .callout.weight(.semibold),
                        showPencilOnlyOnHover: true,
                        onCommit: { newName in
                            appState.renameLinkedLightGroup(grp.id, to: newName)
                        }
                    )
                } else {
                    InlineEditableField(
                        value: zone.name,
                        placeholder: "Light Name",
                        badge: nil,
                        font: .callout.weight(.semibold),
                        showPencilOnlyOnHover: true,
                        onCommit: { newName in
                            Task { await appState.renameZone(zone.href, to: newName) }
                        }
                    )
                }

                Spacer(minLength: 4)

                if canPulse && (isHovered || isPulsing) {
                    Button {
                        appState.toggleLocateZone(primaryHref)
                    } label: {
                        Image(systemName: isPulsing ? "stop.circle.fill" : "rays")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isPulsing ? Color.amberAccent : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(isPulsing ? "Stop pulsing & restore light" : "Pulse this light to spot it in the room")
                }

                if !zone.isDimmed {
                    Button(isOn ? "On" : "Off") {
                        appState.toggleZone(primaryHref)
                    }
                    .buttonStyle(.bordered)
                    .tint(isOn ? .amberAccent : .secondary)
                    .controlSize(.mini)
                } else {
                    Text("\(lvl)%")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(isOn ? Color.amberAccent : Color.secondary)
                        .frame(minWidth: 32, alignment: .trailing)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isHovered ? Color.primary : Color.secondary.opacity(0.45))
                    .frame(width: 12)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                appState.selection = .zone(primaryHref)
                appState.selectedButtonHref = nil
            }

            // Bottom Line: Full-width dimmer slider (and ONLY show Place on Map if unplaced!)
            if zone.isDimmed || !isPlaced || isPinningThis {
                HStack(spacing: 8) {
                    if !isPlaced || isPinningThis {
                        if let grp = group {
                            Menu {
                                ForEach(grp.zoneHrefs, id: \.self) { mHref in
                                    if let mz = appState.zoneByHref[mHref] {
                                        Button {
                                            appState.viewMode = .floorPlan
                                            appState.placementTarget = .fixture(zoneHref: mHref, kind: .downlight)
                                        } label: {
                                            Label("Place \(mz.name)", systemImage: "mappin.and.ellipse")
                                        }
                                    }
                                }
                            } label: {
                                Label("Place on Map", systemImage: "mappin.and.ellipse")
                                    .font(.caption2.weight(.semibold))
                            }
                            .controlSize(.mini)
                            .tint(.cyan)
                        } else {
                            Button {
                                appState.viewMode = .floorPlan
                                appState.placementTarget = isPinningThis ? nil : .fixture(zoneHref: primaryHref, kind: .downlight)
                            } label: {
                                Label(isPinningThis ? "Click Plan…" : "Place on Map", systemImage: "mappin.and.ellipse")
                                    .font(.caption2.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(.cyan)
                            .controlSize(.mini)
                        }
                    }

                    if zone.isDimmed {
                        TrimAwareSliderTrack(
                            level: Binding(
                                get: { appState.zoneLevels[primaryHref] ?? 0 },
                                set: { raw in
                                    let target = (localTrim != nil)
                                        ? appState.snapToLowEndTrim(zoneHref: primaryHref, level: raw)
                                        : raw
                                    appState.setLiveZoneLevel(primaryHref, level: target)
                                }
                            ),
                            lowEndTrim: localTrim,
                            controlSize: .mini
                        )
                    } else {
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(cardBg, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(cardBorder, lineWidth: (isPulsing || isPinningThis) ? 1.4 : 1).allowsHitTesting(false))
        .onHover { isHovered = $0 }
    }
}

private struct RoomWallboxRow: View {
    @Environment(AppState.self) private var appState
    let wallbox: AppState.RoomWallboxGroup
    var showButtonChips: Bool = false

    @State private var isHovered = false

    private var distinctChipKeypads: [LutronKeypadDevice] {
        guard showButtonChips else { return [] }
        let kps = wallbox.devices.filter { $0.isPrimaryKeypad && !$0.isOccupancySensor && !$0.programmedButtons.isEmpty }
        var seenMirrors = Set<UUID>()
        var unique: [LutronKeypadDevice] = []
        for kp in kps {
            if let mg = appState.mirrorGroup(for: kp.href) {
                if seenMirrors.contains(mg.id) { continue }
                seenMirrors.insert(mg.id)
            }
            unique.append(kp)
        }
        return unique
    }

    var body: some View {
        let lead = wallbox.lead
        let devices = wallbox.devices
        let isMulti = devices.count > 1
        let isHidden = appState.isHiddenWallbox(devices)
        let isPlaced = appState.gangPin(for: lead) != nil
        let isFlashing = devices.contains { appState.isLocatingDevice($0.href) }
        let isPinningThis: Bool = {
            if case .keypad(let targetHref) = appState.placementTarget {
                return devices.contains { $0.href == targetHref }
            }
            return false
        }()
        let canLocate = appState.canIdentifyDevice(lead)
        let chipKeypads = distinctChipKeypads
        let sensorDevice = devices.first(where: \.isOccupancySensor)
        let iconName: String = {
            if isHidden { return "eye.slash" }
            if lead.isOccupancySensor { return "figure.walk.motion" }
            if isMulti { return "rectangle.split.3x1.fill" }
            if lead.isPrimaryKeypad { return "rectangle.grid.1x2.fill" }
            return "slider.vertical.3"
        }()
        let iconColor: Color = {
            if isHidden { return .secondary }
            if lead.isOccupancySensor { return .teal }
            if lead.isPrimaryKeypad { return .cyan }
            return .green
        }()
        let cardBorder: Color = {
            if isPinningThis || isFlashing { return Color.cyan.opacity(0.85) }
            if isHovered { return Color.white.opacity(0.18) }
            return Color.white.opacity(0.08)
        }()
        let cardBg: Color = {
            if isPinningThis || isFlashing { return Color.cyan.opacity(0.10) }
            if isHovered { return Color.white.opacity(0.075) }
            return Color.white.opacity(0.045)
        }()

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: iconName)
                    .font(.callout)
                    .foregroundStyle(iconColor)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(isMulti ? appState.gangDisplayName(for: devices) : appState.displayName(for: lead))
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)

                    let allSlots = appState.orderedWallboxSlots(for: devices)
                    if allSlots.count > 1 {
                        let slotSummary = allSlots.map { slot -> String in
                            switch slot {
                            case .rf(let d): return appState.displayName(for: d)
                            case .passive(let p):
                                return p.label.isEmpty ? (p.kind == .wiredCompanion ? "3-Way" : "Blank") : p.label
                            }
                        }.joined(separator: " · ")
                        Text("\(allSlots.count)-gang · \(slotSummary)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else if !lead.localZoneHrefs.isEmpty {
                        let loadName = lead.localZoneHrefs.compactMap { appState.zoneByHref[$0]?.name }.joined(separator: ", ")
                        Text("Load: \(loadName)")
                            .font(.caption2)
                            .foregroundStyle(.green.opacity(0.85))
                            .lineLimit(1)
                    } else if !showButtonChips && !lead.programmedButtons.isEmpty {
                        Text("\(lead.programmedButtons.count) buttons")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 4)

                if let sensor = sensorDevice {
                    let occupied = appState.isOccupied(sensor)
                    HStack(spacing: 4) {
                        Circle()
                            .fill(occupied ? Color.green : Color.secondary.opacity(0.45))
                            .frame(width: 6, height: 6)
                        Text(occupied ? "Occupied" : "Vacant")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(occupied ? Color.green : Color.secondary)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background((occupied ? Color.green : Color.white).opacity(occupied ? 0.14 : 0.06), in: Capsule())
                }

                if canLocate && (isHovered || isFlashing) {
                    Button {
                        appState.toggleLocateDevice(lead)
                    } label: {
                        Image(systemName: isFlashing ? "stop.circle.fill" : "dot.radiowaves.left.and.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isFlashing ? Color.cyan : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(isFlashing ? "Stop flashing wall LEDs" : "Flash this switch or keypad’s wall LEDs")
                }

                if isHidden {
                    Text("Hidden")
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.white.opacity(0.10), in: Capsule())
                        .foregroundStyle(.secondary)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isHovered ? Color.primary : Color.secondary.opacity(0.45))
                    .frame(width: 12)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                appState.previewButtonHref = nil
                appState.selection = .keypad(lead.href)
                appState.selectedButtonHref = nil
            }

            // Clickable button chips (hover previews on Floor Plan; click jumps straight to that button!)
            if !chipKeypads.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(chipKeypads) { kp in
                        VStack(alignment: .leading, spacing: 4) {
                            if chipKeypads.count > 1 {
                                Text(appState.displayName(for: kp))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            WrappingChipLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                                ForEach(kp.programmedButtons) { btn in
                                    RoomKeypadButtonChip(keypad: kp, button: btn)
                                }
                            }
                        }
                    }
                }
                .padding(.top, 1)
            }

            if !isPlaced || isPinningThis {
                HStack(spacing: 6) {
                    Button {
                        appState.viewMode = .floorPlan
                        appState.placementTarget = isPinningThis ? nil : .keypad(lead.href)
                    } label: {
                        Label(isPinningThis ? "Click Wall…" : "Place on Map", systemImage: "mappin.and.ellipse")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(.cyan)
                    .controlSize(.mini)
                    .help("Click the zoomed floor plan wall to place this wallbox")
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(cardBg, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(cardBorder, lineWidth: (isFlashing || isPinningThis) ? 1.4 : 1).allowsHitTesting(false))
        .onHover { isHovered = $0 }
    }
}

private struct RoomKeypadButtonChip: View {
    @Environment(AppState.self) private var appState
    let keypad: LutronKeypadDevice
    let button: LutronButton

    @State private var isHovered = false

    var body: some View {
        let isLive = appState.isButtonLiveMatch(button)
        let pHref = appState.presetHref(for: button, slot: .primary)
        let assigns = pHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
        let allOff = !assigns.isEmpty && assigns.allSatisfy { a in
            a.kind == .dimmed ? (a.level ?? 0) == 0 : !(a.switchedOn ?? false)
        }
        let isLinkedScene = appState.pointer(for: button.href, slot: .primary) != nil

        let bg: Color = {
            if isHovered { return Color.cyan.opacity(0.20) }
            if isLive && !allOff { return Color.amberAccent.opacity(0.14) }
            return Color.white.opacity(0.065)
        }()
        let border: Color = {
            if isHovered { return Color.cyan.opacity(0.65) }
            if isLive && !allOff { return Color.amberAccent.opacity(0.45) }
            return Color.white.opacity(0.10)
        }()

        Button {
            appState.previewButtonHref = nil
            appState.selection = .keypad(keypad.href)
            appState.selectedButtonHref = button.href
            appState.selectedSlot = .primary
        } label: {
            HStack(spacing: 4) {
                if isLive {
                    Circle()
                        .fill(allOff ? Color.secondary.opacity(0.7) : Color.amberAccent)
                        .frame(width: 5, height: 5)
                }
                Text(button.displayLabel)
                    .font(.system(size: 10.5, weight: isLive ? .semibold : .medium))
                    .foregroundStyle(isHovered ? Color.primary : (isLive && !allOff ? Color.amberAccent : Color.primary.opacity(0.88)))
                    .lineLimit(1)
                if isLinkedScene {
                    Image(systemName: "infinity")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color.purple.opacity(0.85))
                }
            }
            .padding(.horizontal, 7.5)
            .padding(.vertical, 4)
            .background(bg, in: RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(border, lineWidth: 0.9)
                    .allowsHitTesting(false)
            )
        }
        .buttonStyle(.plain)
        .help("\(button.displayLabel) — \(appState.sceneSummary(for: assigns)) (Click to inspect button)")
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                appState.previewSlot = .primary
                appState.previewButtonHref = button.href
            } else if appState.previewButtonHref == button.href {
                appState.previewButtonHref = nil
            }
        }
    }
}

private struct WrappingChipLayout: Layout {
    var horizontalSpacing: CGFloat = 5
    var verticalSpacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            usedWidth = max(usedWidth, x + size.width)
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }
        return CGSize(width: usedWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }
    }
}

// MARK: - Reusable Inline Editable Field (Click or Pencil -> Return to Save)

private struct InlineEditableField: View {
    let value: String
    let placeholder: String
    let badge: String?
    var font: Font = .body
    var foreground: Color = .primary
    var allowEmpty: Bool = false
    var showPencilOnlyOnHover: Bool = false
    let onCommit: (String) -> Void

    @State private var isEditing = false
    @State private var isHovered = false
    @State private var draft = ""

    var body: some View {
        if isEditing {
            HStack(spacing: 6) {
                TextField(placeholder, text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .font(font)
                    .onSubmit { commit() }
                    .onExitCommand { isEditing = false }
                Button("Save") { commit() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button {
                    isEditing = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                }
                .buttonStyle(.plain)
            }
        } else {
            HStack(spacing: 5) {
                Text(value.isEmpty ? placeholder : value)
                    .font(font)
                    .foregroundStyle(value.isEmpty ? Color.secondary.opacity(0.65) : foreground)
                    .lineLimit(2)
                if !showPencilOnlyOnHover || isHovered {
                    Image(systemName: "pencil")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let badge {
                    Text(badge)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(badge == "RA3" ? Color.green.opacity(0.18) : Color.white.opacity(0.10), in: Capsule())
                        .foregroundStyle(badge == "RA3" ? Color.green : Color.secondary)
                }
            }
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .onTapGesture {
                draft = value
                isEditing = true
            }
            .help("Click to rename")
        }
    }

    private func commit() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        isEditing = false
        if !allowEmpty && trimmed.isEmpty { return }
        if trimmed != value {
            onCommit(trimmed)
        }
    }
}

// MARK: - Trim-Safe Multi-Button Dimming Ladder Sheet

private struct LadderScaleSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let keypad: LutronKeypadDevice
    let referenceButton: LutronButton
    let baseTargets: [BehaviorTarget]

    struct LadderRow: Identifiable {
        let button: LutronButton
        var enabled: Bool
        var percent: Int
        var id: String { button.href }
    }

    @State private var rows: [LadderRow] = []
    @State private var belowTrimPolicy: BelowTrimPolicy = .clampToTrim
    @State private var isApplying = false

    private var twinCount: Int {
        appState.mirrorGroup(for: keypad.href)?.keypadHrefs.count ?? 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Auto-Scale Keypad Ladder")
                        .font(.title3.bold())
                    Text("Uses **\(referenceButton.displayLabel)** (\(baseTargets.count) lights) as 100% baseline and scales the other buttons smoothly while protecting Low-End Trim.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
            }

            HStack {
                Text("If scaled below Low-End Trim:")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Picker("", selection: $belowTrimPolicy) {
                    ForEach(BelowTrimPolicy.allCases) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220)
                Spacer()
            }

            Divider()

            ScrollView {
                VStack(spacing: 8) {
                    ForEach($rows) { $row in
                        let preview = appState.scaledTargets(
                            from: baseTargets,
                            percent: row.percent,
                            belowTrim: belowTrimPolicy
                        )
                        let litCount = preview.filter { $0.kind == .dimmed ? $0.level > 0 : $0.switchedOn }.count
                        let clampedCount = preview.filter { t in
                            guard t.kind == .dimmed, t.level > 0,
                                  let minT = appState.lowEndTrim(for: t.zoneHref) else { return false }
                            return t.level == minT
                        }.count

                        HStack(spacing: 10) {
                            Toggle("", isOn: $row.enabled)
                                .labelsHidden()
                                .toggleStyle(.checkbox)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 5) {
                                    Text("#\(row.button.buttonNumber)")
                                        .font(.caption2.bold().monospacedDigit())
                                        .foregroundStyle(.cyan)
                                    Text(row.button.displayLabel)
                                        .font(.callout.weight(.semibold))
                                        .lineLimit(1)
                                }
                                if row.percent == 0 {
                                    Text("All \(preview.count) lights Off")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("\(litCount) lit" + (clampedCount > 0 ? " · \(clampedCount) at Low-End Trim" : ""))
                                        .font(.caption2)
                                        .foregroundStyle(clampedCount > 0 ? Color.amberAccent : Color.secondary)
                                }
                            }
                            .frame(width: 170, alignment: .leading)

                            Slider(
                                value: Binding(
                                    get: { Double(row.percent) },
                                    set: { row.percent = Int(($0 / 5.0).rounded()) * 5 }
                                ),
                                in: 0...100,
                                step: 5
                            )
                            .tint(row.percent == 0 ? .secondary : .amberAccent)
                            .disabled(!row.enabled)

                            Text(row.percent == 0 ? "Off" : "\(row.percent)%")
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(row.enabled ? (row.percent == 0 ? Color.secondary : Color.amberAccent) : Color.secondary.opacity(0.4))
                                .frame(width: 38, alignment: .trailing)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(row.enabled ? 0.05 : 0.02), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
                    }
                }
            }
            .frame(maxHeight: 310)

            Divider()

            HStack {
                let enabledCount = rows.filter(\.enabled).count
                if twinCount > 1 {
                    Label("Updates all \(twinCount) linked keypads automatically", systemImage: "infinity")
                        .font(.caption2)
                        .foregroundStyle(.cyan)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                Button {
                    let chosen = rows.filter(\.enabled).map { ($0.button, PresetSlot.primary, $0.percent) }
                    guard !chosen.isEmpty else { return }
                    isApplying = true
                    Task {
                        await appState.applyLadderScale(
                            baseTargets: baseTargets,
                            steps: chosen,
                            belowTrim: belowTrimPolicy
                        )
                        isApplying = false
                        dismiss()
                    }
                } label: {
                    HStack(spacing: 5) {
                        if isApplying { ProgressView().controlSize(.mini) }
                        Text("Apply to \(enabledCount) Button\(enabledCount == 1 ? "" : "s")")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.amberAccent)
                .disabled(isApplying || rows.filter(\.enabled).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 540)
        .onAppear {
            buildInitialRows()
        }
    }

    private func buildInitialRows() {
        let others = keypad.programmedButtons
            .filter { $0.href != referenceButton.href }
            .sorted { $0.buttonNumber < $1.buttonNumber }
        let total = others.count
        rows = others.enumerated().map { idx, btn in
            let lower = btn.displayLabel.lowercased()
            let isLikelyOff = lower.contains("off") || lower.contains("away") || (btn.engraving.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && idx == total - 1)
            let suggested: Int
            if isLikelyOff {
                suggested = 0
            } else {
                // Smooth descending curve (e.g. 80%, 60%, 40%, 20%)
                let activeSteps = max(1, total)
                let frac = 1.0 - (Double(idx + 1) / Double(activeSteps + 1))
                suggested = max(10, min(90, Int((frac * 100.0 / 5.0).rounded()) * 5))
            }
            return LadderRow(button: btn, enabled: true, percent: suggested)
        }
    }
}

// MARK: - Cold-Start Minimum Finder (Binary Search LED Driver Calibration!)

struct ColdStartCalibrationSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let zoneHref: String
    let zoneTitle: String

    enum Phase: Equatable {
        case discharging(target: Int)
        case awaitingAnswer(target: Int)
        case done(minimum: Int)
    }

    @State private var originalLevel: Int = 0
    @State private var lowFailed: Int = 0       // Highest % confirmed NOT to cold-start cleanly
    @State private var highPassed: Int? = nil   // Lowest % confirmed to cold-start cleanly
    @State private var searchCeiling: Int = 40
    @State private var phase: Phase = .discharging(target: 16)
    @State private var history: [(level: Int, passed: Bool)] = []
    @State private var testTask: Task<Void, Never>? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "dial.low.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Find Cold-Start Minimum")
                        .font(.headline)
                    Text("\(zoneTitle) · Tests true Off → On ignition via binary search")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") {
                    restoreAndDismiss()
                }
                .keyboardShortcut(.cancelAction)
            }

            // Visual 0%..Ceiling calibration bar
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { geo in
                    let w = geo.size.width
                    let maxVal = CGFloat(max(searchCeiling, (highPassed ?? searchCeiling)))
                    let failW = w * (CGFloat(lowFailed) / maxVal)
                    let passX = highPassed.map { w * (CGFloat($0) / maxVal) } ?? w

                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.white.opacity(0.08))

                        if lowFailed > 0 {
                            RoundedRectangle(cornerRadius: 5)
                                .fill(Color.red.opacity(0.35))
                                .frame(width: max(4, failW))
                        }

                        if highPassed != nil {
                            RoundedRectangle(cornerRadius: 5)
                                .fill(Color.green.opacity(0.30))
                                .frame(width: max(4, w - passX))
                                .offset(x: passX)
                        }

                        if let activeTarget = currentTarget {
                            let cx = w * (CGFloat(activeTarget) / maxVal)
                            Circle()
                                .fill(Color.amberAccent)
                                .frame(width: 12, height: 12)
                                .shadow(color: .amberAccent.opacity(0.9), radius: 4)
                                .offset(x: max(0, min(w - 12, cx - 6)))
                        }
                    }
                }
                .frame(height: 12)

                HStack {
                    Text("0%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                    if lowFailed > 0 {
                        Text("Failed ≤ \(lowFailed)%")
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(.red.opacity(0.85))
                    }
                    Spacer()
                    if let hi = highPassed {
                        Text("Clean ≥ \(hi)%")
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(.green)
                    }
                    Text("\(max(searchCeiling, highPassed ?? searchCeiling))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))

            // Main Stage Card
            switch phase {
            case .discharging(let target):
                VStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.regular)
                    Text("Turning off to discharge LED driver…")
                        .font(.callout.weight(.semibold))
                    Text("Next cold-start test: \(target)%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.amberAccent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))

            case .awaitingAnswer(let target):
                VStack(spacing: 14) {
                    VStack(spacing: 3) {
                        Text("TESTING COLD START AT")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.9)
                            .foregroundStyle(.secondary)
                        Text("\(target)%")
                            .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.amberAccent)
                        Text("Did the light kick on cleanly with zero flicker?")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 10) {
                        Button {
                            recordResult(level: target, passed: false)
                        } label: {
                            Label("No / Flickers (N)", systemImage: "xmark.circle.fill")
                                .font(.callout.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .keyboardShortcut("n", modifiers: [])

                        Button {
                            recordResult(level: target, passed: true)
                        } label: {
                            Label("Yes, Lit Cleanly (Y)", systemImage: "checkmark.circle.fill")
                                .font(.callout.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                        .keyboardShortcut("y", modifiers: [])
                    }

                    Button {
                        runColdTest(target)
                    } label: {
                        Label("Re-test \(target)% from Off (R)", systemImage: "arrow.clockwise")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut("r", modifiers: [])
                }
                .frame(maxWidth: .infinity)
                .padding(18)
                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.amberAccent.opacity(0.28), lineWidth: 1).allowsHitTesting(false))

            case .done(let minimum):
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.green)
                    Text("Cold-Start Minimum Found: \(minimum)%")
                        .font(.title3.bold().monospacedDigit())
                    Text(lowFailed > 0
                         ? "Failed at \(lowFailed)%, kicked on cleanly at \(minimum)%."
                         : "Kicked on cleanly all the way down to \(minimum)%!")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Button("Save \(minimum)%") {
                        saveAndDismiss(trim: minimum)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.amberAccent)
                    .controlSize(.regular)
                    .keyboardShortcut(.defaultAction)
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(18)
                .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.green.opacity(0.30), lineWidth: 1).allowsHitTesting(false))
            }

            // Compact step history chips
            if !history.isEmpty {
                HStack(spacing: 5) {
                    Text("Tested:")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    ForEach(Array(history.enumerated()), id: \.offset) { _, step in
                        Text("\(step.level)% \(step.passed ? "✓" : "✕")")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background((step.passed ? Color.green : Color.red).opacity(0.16), in: Capsule())
                            .foregroundStyle(step.passed ? .green : .red)
                    }
                    Spacer()
                }
            }
        }
        .padding(20)
        .frame(width: 480)
        .onAppear {
            originalLevel = appState.zoneLevels[zoneHref] ?? 0
            runColdTest(16)
        }
        .onDisappear {
            testTask?.cancel()
        }
    }

    private var currentTarget: Int? {
        switch phase {
        case .discharging(let t), .awaitingAnswer(let t): return t
        case .done(let m): return m
        }
    }

    private func runColdTest(_ target: Int) {
        testTask?.cancel()
        phase = .discharging(target: target)
        appState.setLiveZoneLevel(zoneHref, level: 0, immediate: true, fadeSeconds: 0)
        testTask = Task {
            try? await Task.sleep(for: .milliseconds(2200))
            guard !Task.isCancelled else { return }
            // Use a realistic 2s fade matching real Lutron keypad scenes
            appState.setLiveZoneLevel(zoneHref, level: target, immediate: true, fadeSeconds: 2.0)
            phase = .awaitingAnswer(target: target)
        }
    }

    private func recordResult(level: Int, passed: Bool) {
        history.append((level, passed))
        if passed {
            highPassed = min(highPassed ?? level, level)
        } else {
            lowFailed = max(lowFailed, level)
        }

        // If we haven't found ANY passing level yet, step up until one lights cleanly (up to 60%)
        guard let hi = highPassed else {
            let nextUp = min(60, level * 2)
            if nextUp == level {
                phase = .done(minimum: 60)
                return
            }
            searchCeiling = max(searchCeiling, nextUp)
            runColdTest(nextUp)
            return
        }

        // Converged! (lowFailed + 1 == hi, or 1% passed!)
        if hi <= lowFailed + 1 {
            phase = .done(minimum: hi)
            return
        }

        let mid = (lowFailed + hi) / 2
        if mid <= lowFailed || mid >= hi {
            phase = .done(minimum: hi)
            return
        }
        runColdTest(mid)
    }

    private func saveAndDismiss(trim: Int) {
        testTask?.cancel()
        appState.setLowEndTrim(trim, for: zoneHref)
        appState.setLiveZoneLevel(zoneHref, level: originalLevel, immediate: true)
        appState.activeSheet = nil
        dismiss()
    }

    private func restoreAndDismiss() {
        testTask?.cancel()
        appState.setLiveZoneLevel(zoneHref, level: originalLevel, immediate: true)
        appState.activeSheet = nil
        dismiss()
    }
}
