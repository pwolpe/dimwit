import SwiftUI

enum SidebarTab: String, CaseIterable, Identifiable {
    case rooms = "Rooms"
    case controls = "Controls"
    case lights = "Lights"
    case classes = "Scenes"

    var id: String { rawValue }
}

enum LightQuickFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case on = "On"
    case linked = "Linked"
    case unplaced = "Unplaced"

    var id: String { rawValue }
}

struct SidebarView: View {
    @Environment(AppState.self) private var appState
    @State private var tab: SidebarTab = .rooms
    @State private var unplacedControlsOnly = false
    @State private var lightFilter: LightQuickFilter = .all
    @State private var showNewRoomSheet = false
    @State private var newRoomName = ""
    @State private var showNewSceneSheet = false
    @State private var newSceneName = ""
    @State private var duplicateSourceButton: (button: LutronButton, slot: PresetSlot)? = nil
    @FocusState private var isSearchFocused: Bool

    private var searchTokens: [String] {
        appState.searchText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
    }

    private var isSearching: Bool { !searchTokens.isEmpty }

    var body: some View {
        @Bindable var state = appState

        VStack(spacing: 0) {
            // 1. Universal Search Bar at the very top (Cmd+F focuses anytime!)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(isSearching ? Color.cyan : Color.secondary)
                    .font(.caption)
                TextField("Search lights, keypads, rooms, types…", text: $state.searchText)
                    .textFieldStyle(.plain)
                    .font(.callout)
                    .focused($isSearchFocused)
                    .onExitCommand {
                        appState.searchText = ""
                        isSearchFocused = false
                    }
                if isSearching {
                    Button {
                        appState.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(
                isSearching ? Color.cyan.opacity(0.10) : Color.white.opacity(0.06),
                in: RoundedRectangle(cornerRadius: 8)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSearching ? Color.cyan.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false)
            )
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(
                // Hidden Cmd+F shortcut hook
                Button("") { isSearchFocused = true }
                    .keyboardShortcut("f", modifiers: .command)
                    .opacity(0)
                    .frame(width: 0, height: 0)
            )

            // 2. Show either Universal Instant Search Results OR Normal Tabbed Browser
            if isSearching {
                Divider()
                universalSearchResults
            } else {
                // Compact 4-tab bar
                HStack(spacing: 4) {
                    ForEach(SidebarTab.allCases) { t in
                        let isActive = tab == t
                        Button {
                            tab = t
                        } label: {
                            Text(t.rawValue)
                                .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(
                                    isActive ? Color.accentColor : Color.white.opacity(0.06),
                                    in: RoundedRectangle(cornerRadius: 6)
                                )
                                .foregroundStyle(isActive ? Color.white : Color.primary.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)

                Divider()

                switch tab {
                case .classes:
                    linksList
                case .rooms:
                    roomsList
                case .controls:
                    controlsList
                case .lights:
                    lightsList
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $showNewRoomSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("New Room")
                    .font(.headline)
                Text("Create a custom room in Dimwit so you can organize lights and keypads however you like.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("e.g. Dining, Bar, West Hallway", text: $newRoomName)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button("Cancel") { showNewRoomSheet = false }
                    Button("Create") {
                        let trimmed = newRoomName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        let room = appState.createCustomRoom(name: trimmed)
                        appState.selection = .area(room.id)
                        newRoomName = ""
                        showNewRoomSheet = false
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(newRoomName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 340)
        }
        .sheet(isPresented: $showNewSceneSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text(duplicateSourceButton == nil ? "New Scene" : "Duplicate Button as Scene")
                    .font(.headline)
                Text(duplicateSourceButton == nil
                     ? "Create a Scene by snapping together Room Presets and lights — playable anytime in Dimwit even without a wall button."
                     : "Creates an unmapped Scene inheriting Room Presets & lights from '\(duplicateSourceButton!.button.displayLabel)'.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("e.g. Party, Movie, Cleaning", text: $newSceneName)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button("Cancel") {
                        duplicateSourceButton = nil
                        showNewSceneSheet = false
                    }
                    Button("Create Scene") {
                        let trimmed = newSceneName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        if let src = duplicateSourceButton {
                            appState.duplicateButtonToScene(button: src.button, slot: src.slot, name: trimmed)
                        } else {
                            appState.createScene(name: trimmed)
                        }
                        duplicateSourceButton = nil
                        newSceneName = ""
                        showNewSceneSheet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.amberAccent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(newSceneName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 350)
        }
    }

    // MARK: - Universal Instant Search Results (Across Lights, Controls, Rooms & Links!)

    private var universalSearchResults: some View {
        let matchedZones = matchingZones(tokens: searchTokens)
        let matchedControls = matchingControls(tokens: searchTokens)
        let matchedRooms = appState.allRooms.filter { matchesAllTokens(searchTokens, in: $0.name) }
        let matchedScenes = appState.userStore.behaviors.filter { beh in
            let links = appState.linkedButtons(for: beh.id)
            let btnNames = links.map { "\(appState.displayName(for: $0.keypad)) \($0.button.displayLabel)" }.joined(separator: " ")
            let rpNames = beh.roomPresetRefs.compactMap { ref -> String? in
                guard let rp = appState.roomPresetById[ref.presetId] else { return nil }
                return "\(appState.room(byId: ref.roomId)?.name ?? "") \(rp.name)"
            }.joined(separator: " ")
            return matchesAllTokens(searchTokens, in: "\(beh.name) \(btnNames) \(rpNames) scene linked button")
        }
        let matchedRoomPresets = appState.userStore.roomPresets.filter { rp in
            let rName = appState.room(byId: rp.roomId)?.name ?? ""
            return matchesAllTokens(searchTokens, in: "\(rName) \(rp.name) room preset")
        }
        let matchedMirrors = appState.userStore.mirrorGroups.filter { grp in
            let names = grp.keypadHrefs.compactMap { appState.keypadByHref[$0].map { appState.displayName(for: $0) } }.joined(separator: " ")
            return matchesAllTokens(searchTokens, in: "\(grp.name) \(names) mirrored twin linked keypad")
        }
        let matchedLinkedLights = appState.userStore.linkedLightGroups.filter { grp in
            let names = grp.zoneHrefs.compactMap { appState.zoneByHref[$0]?.name }.joined(separator: " ")
            return matchesAllTokens(searchTokens, in: "\(grp.name) \(names) linked light")
        }

        let total = matchedZones.count + matchedControls.count + matchedRooms.count
            + matchedScenes.count + matchedRoomPresets.count + matchedMirrors.count + matchedLinkedLights.count

        return Group {
            if total == 0 {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("No matches for \"\(appState.searchText)\"")
                        .font(.callout.weight(.medium))
                    Text("Try a light name (`sconce`), room (`kitchen`), or hardware type (`seetouch`, `pico`, `dimmer`).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                    Button("Clear Search") {
                        appState.searchText = ""
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Spacer()
                }
            } else {
                List {
                    if !matchedZones.isEmpty {
                        Section("Lights (\(matchedZones.count))") {
                            ForEach(matchedZones) { zone in
                                SidebarZoneRow(zone: zone, showRoomPrefix: true)
                            }
                        }
                    }

                    if !matchedControls.isEmpty {
                        Section("Keypads & Dimmers (\(matchedControls.count))") {
                            ForEach(matchedControls) { kp in
                                SidebarKeypadRow(kp: kp, showRoomPrefix: true)
                            }
                        }
                    }

                    if !matchedScenes.isEmpty || !matchedRoomPresets.isEmpty {
                        Section("Scenes & Presets") {
                            ForEach(matchedScenes) { beh in
                                linkedButtonsRow(beh)
                            }
                            ForEach(matchedRoomPresets) { rp in
                                sidebarRoomPresetRow(rp)
                            }
                        }
                    }

                    if !matchedMirrors.isEmpty || !matchedLinkedLights.isEmpty {
                        Section("Hardware Links") {
                            ForEach(matchedMirrors) { group in
                                mirrorGroupRow(group)
                            }
                            ForEach(matchedLinkedLights) { grp in
                                linkedLightGroupRow(grp)
                            }
                        }
                    }

                    if !matchedRooms.isEmpty {
                        Section("Rooms (\(matchedRooms.count))") {
                            ForEach(matchedRooms) { room in
                                SidebarRoomRow(room: room)
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }
        }
    }

    private func matchesAllTokens(_ tokens: [String], in haystack: String) -> Bool {
        let lower = haystack.lowercased()
        return tokens.allSatisfy { lower.contains($0) }
    }

    private func matchingZones(tokens: [String]) -> [LutronZone] {
        appState.displayZones.filter { z in
            let rName = appState.roomName(for: z)
            let group = appState.linkedLightGroup(for: z.href)
            let memberNames = group?.zoneHrefs.compactMap { appState.zoneByHref[$0]?.name }.joined(separator: " ") ?? ""
            let fxKinds = appState.combinedFixtures(for: z.href).map(\.fixture.kind.rawValue).joined(separator: " ")
            let linkedName = group?.name ?? ""
            let note = appState.media(for: z.href).locationNote
            let blob = "\(z.name) \(linkedName) \(memberNames) \(rName) \(z.areaName) \(z.controlType) \(fxKinds) \(note)"
            return matchesAllTokens(tokens, in: blob)
        }
    }

    private func matchingControls(tokens: [String]) -> [LutronKeypadDevice] {
        appState.allWallControls.filter { kp in
            let rName = appState.roomName(for: kp)
            let disp = appState.displayName(for: kp)
            let btnLabels = kp.buttons.map(\.displayLabel).joined(separator: " ")
            let localLoadNames = kp.localZoneHrefs.compactMap { appState.zoneByHref[$0]?.name }.joined(separator: " ")
            let mirrorName = appState.mirrorGroup(for: kp.href)?.name ?? ""
            let note = appState.media(for: kp.href).locationNote
            let model = kp.modelNumber ?? ""
            let roleWord: String = {
                if kp.isOccupancySensor { return "sensor motion occupancy vacancy detector" }
                if kp.isWallDimmer && !kp.isPrimaryKeypad { return "dimmer switch wall dimmer" }
                return "keypad button"
            }()
            let blob = "\(disp) \(kp.shortTitle) \(kp.stationName) \(kp.name) \(rName) \(kp.areaName) \(kp.deviceType) \(model) \(roleWord) \(btnLabels) \(localLoadNames) \(mirrorName) \(note)"
            return matchesAllTokens(tokens, in: blob)
        }
    }

    // MARK: - Unified Scenes & Links Tab (Scenes, Room Presets, Linked Keypads & Linked Lights)

    private var linksList: some View {
        let allScenes = appState.userStore.behaviors
        let allRoomPresets = appState.userStore.roomPresets.sorted { a, b in
            let ra = appState.room(byId: a.roomId)?.name ?? ""
            let rb = appState.room(byId: b.roomId)?.name ?? ""
            if ra != rb { return ra.localizedCaseInsensitiveCompare(rb) == .orderedAscending }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
        let hasAnything = !allScenes.isEmpty || !allRoomPresets.isEmpty
            || !appState.userStore.mirrorGroups.isEmpty || !appState.userStore.linkedLightGroups.isEmpty

        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("\(allScenes.count) Scene\(allScenes.count == 1 ? "" : "s")")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                if !allRoomPresets.isEmpty {
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Text("\(allRoomPresets.count) preset\(allRoomPresets.count == 1 ? "" : "s")")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.amberAccent)
                }
                Spacer()
                Menu {
                    Button {
                        duplicateSourceButton = nil
                        newSceneName = ""
                        showNewSceneSheet = true
                    } label: {
                        Label("New Blank Scene…", systemImage: "sparkles")
                    }
                    Button {
                        appState.createCleaningScene()
                    } label: {
                        Label("Cleaning Mode (All Lights 100%)", systemImage: "sun.max.fill")
                    }
                    Divider()
                    Menu("Duplicate from Button…") {
                        ForEach(appState.primaryKeypads) { kp in
                            Menu("\(appState.roomName(for: kp)) · \(appState.displayName(for: kp))") {
                                ForEach(kp.programmedButtons) { btn in
                                    Button("#\(btn.buttonNumber) \(btn.displayLabel)") {
                                        duplicateSourceButton = (btn, .primary)
                                        newSceneName = "\(btn.displayLabel) Copy"
                                        showNewSceneSheet = true
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.amberAccent)
                        .frame(width: 22, height: 22)
                        .background(Color.amberAccent.opacity(0.14), in: RoundedRectangle(cornerRadius: 5))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Create a new Scene (including Cleaning Mode or duplicating from a keypad button)")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            if !hasAnything {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "sparkles")
                        .font(.system(size: 30))
                        .foregroundStyle(.secondary)
                    Text("No Scenes or Links Yet")
                        .font(.subheadline.weight(.semibold))
                    Text("Click **+** above to create a Scene like **Party** or **Cleaning**, or open any Room to save reusable **Room Presets**.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                    Spacer()
                }
            } else {
                List {
                    if !allScenes.isEmpty {
                        Section("Scenes") {
                            ForEach(allScenes) { beh in
                                linkedButtonsRow(beh)
                            }
                        }
                    }

                    if !allRoomPresets.isEmpty {
                        Section("Room Presets") {
                            ForEach(allRoomPresets) { rp in
                                sidebarRoomPresetRow(rp)
                            }
                        }
                    }

                    if !appState.userStore.mirrorGroups.isEmpty {
                        Section("Linked Keypads") {
                            ForEach(appState.userStore.mirrorGroups) { group in
                                mirrorGroupRow(group)
                            }
                        }
                    }

                    if !appState.userStore.linkedLightGroups.isEmpty {
                        Section("Linked Lights") {
                            ForEach(appState.userStore.linkedLightGroups) { grp in
                                linkedLightGroupRow(grp)
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }
        }
    }

    private func sidebarRoomPresetRow(_ rp: RoomPreset) -> some View {
        let rName = appState.room(byId: rp.roomId)?.name ?? "Room"
        let isLive = appState.isRoomPresetLiveMatch(rp)
        let usageCount = appState.usages(of: rp.id).count

        return HStack(spacing: 7) {
            Image(systemName: rp.autoSymbol)
                .foregroundStyle(isLive ? Color.amberAccent : (rp.isAllOff ? Color.secondary : Color.primary.opacity(0.8)))
                .font(.caption.bold())
                .frame(width: 15)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 4) {
                    Text(rName)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text("·")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    Text(rp.name)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(isLive ? Color.amberAccent : Color.primary)
                        .lineLimit(1)
                }
                Text(usageCount > 0
                     ? "\(rp.targets.count) light\(rp.targets.count == 1 ? "" : "s") · \(usageCount) linked"
                     : "\(rp.targets.count) light\(rp.targets.count == 1 ? "" : "s")")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)

            Button {
                appState.activateRoomPreset(rp)
            } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(isLive ? Color.amberAccent : Color.secondary)
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.06), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Activate \(rName) · \(rp.name) live")
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            appState.focusedRoomPresetId = rp.id
            appState.selection = .area(rp.roomId)
        }
        .onHover { hovering in
            appState.hoveredPresetPreviewTargets = hovering ? rp.targets : nil
        }
    }

    private func mirrorGroupRow(_ group: KeypadMirrorGroup) -> some View {
        let members = group.keypadHrefs.compactMap { appState.keypadByHref[$0] }
        return HStack(spacing: 8) {
            Image(systemName: "infinity")
                .foregroundStyle(group.swiftColor)
                .font(.caption.bold())
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(members.map { appState.displayName(for: $0) }.joined(separator: " ⇄ "))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            if let first = members.first {
                appState.selection = .keypad(first.href)
                appState.selectedButtonHref = nil
            }
        }
    }

    private func linkedLightGroupRow(_ grp: LinkedLightGroup) -> some View {
        let members = grp.zoneHrefs.compactMap { appState.zoneByHref[$0] }
        return HStack(spacing: 8) {
            Image(systemName: "infinity")
                .foregroundStyle(grp.swiftColor)
                .font(.caption.bold())
            VStack(alignment: .leading, spacing: 2) {
                Text(grp.name)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(members.map(\.name).joined(separator: " ⇄ "))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            if let first = members.first {
                appState.selection = .zone(first.href)
            }
        }
    }

    private func linkedButtonsRow(_ beh: LightingBehavior) -> some View {
        let links = appState.linkedButtons(for: beh.id)
        let driftCount = links.filter { $0.state.isDrifted }.count
        let compiled = appState.compiledTargets(for: beh)
        let summary: String = {
            if links.isEmpty {
                let presetNote = beh.roomPresetRefs.isEmpty ? "" : "\(beh.roomPresetRefs.count) preset\(beh.roomPresetRefs.count == 1 ? "" : "s") · "
                return "Unmapped · \(presetNote)\(compiled.count) light\(compiled.count == 1 ? "" : "s")"
            }
            return links.map { link -> String in
                let suffix = link.pointer.hasOverrides ? " +\(link.pointer.overrideCount)" : ""
                return "\(appState.displayName(for: link.keypad)) · \(link.button.displayLabel)\(suffix)"
            }.joined(separator: " ⇄ ")
        }()
        return HStack(spacing: 7) {
            Image(systemName: links.isEmpty ? beh.autoSymbol : "infinity")
                .foregroundStyle(beh.swiftColor)
                .font(.caption.bold())
                .frame(width: 15)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(beh.name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    if !beh.roomPresetRefs.isEmpty {
                        Text("\(beh.roomPresetRefs.count)P")
                            .font(.system(size: 8.5, weight: .bold))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Color.amberAccent.opacity(0.18), in: Capsule())
                            .foregroundStyle(.amberAccent)
                    }
                }
                Text(summary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if driftCount > 0 {
                Text("\(driftCount) drift")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.22), in: Capsule())
                    .foregroundStyle(.orange)
            }
            if !compiled.isEmpty {
                Button {
                    appState.activateScene(beh)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(beh.swiftColor)
                        .frame(width: 22, height: 22)
                        .background(beh.swiftColor.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Run '\(beh.name)' live right now")
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .listRowBackground(appState.selection == .behavior(beh.id) ? Color.accentColor.opacity(0.22) : Color.clear)
        .onTapGesture {
            appState.selection = .behavior(beh.id)
        }
        .onHover { hovering in
            appState.hoveredPresetPreviewTargets = hovering ? compiled : nil
        }
    }

    // MARK: - Rooms Tab

    private var roomsList: some View {
        let rooms = appState.allRooms
        let hiddenAreas = appState.hiddenNativeAreas
        let litCount = rooms.filter { appState.roomLiveAverage(forRoom: $0.id).anyOn }.count

        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("\(rooms.count) Rooms")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                if litCount > 0 {
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Text("\(litCount) lit")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }
                Spacer()
                Button {
                    showNewRoomSheet = true
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .help("New Room")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(rooms) { room in
                        SidebarRoomRow(room: room)
                    }
                    if !hiddenAreas.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("HIDDEN ROOMS")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .tracking(0.8)
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 8)
                                .padding(.top, 10)
                            ForEach(hiddenAreas) { area in
                                HStack {
                                    Text(area.name)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button("Restore") {
                                        appState.restoreHiddenArea(area.href)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
        }
    }

    // MARK: - Controls Tab (Smart Hardware Type Pills: All | seeTouch | Sunnata | Pico | Dimmers + Unplaced!)

    private struct SidebarControlEntry: Identifiable {
        let id: String
        let devices: [LutronKeypadDevice]
        var isMultiGang: Bool { devices.count > 1 }
    }

    private func buildSidebarEntries(for controls: [LutronKeypadDevice]) -> [SidebarControlEntry] {
        var seen = Set<String>()
        var entries: [SidebarControlEntry] = []

        for kp in controls {
            guard !seen.contains(kp.href) else { continue }
            // Always group a physical multi-gang wallbox as ONE clean browseable entry!
            let sibs = appState.wallboxSiblings(for: kp)
            for s in sibs { seen.insert(s.href) }
            entries.append(SidebarControlEntry(
                id: sibs.count > 1 ? "gang::\(sibs[0].href)" : kp.href,
                devices: sibs
            ))
        }
        return entries
    }

    private var controlsList: some View {
        let allControls = appState.allWallControls
        let filtered = allControls.filter { kp in
            guard appState.controlFilter.matches(kp) else { return false }
            if unplacedControlsOnly && appState.gangPin(for: kp) != nil {
                return false
            }
            return true
        }
        let grouped = Dictionary(grouping: filtered, by: { appState.roomId(for: $0) })
        let sortedRoomIds = grouped.keys.sorted { idA, idB in
            let nameA = appState.room(byId: idA)?.name ?? idA
            let nameB = appState.room(byId: idB)?.name ?? idB
            return nameA.localizedCaseInsensitiveCompare(nameB) == .orderedAscending
        }

        return VStack(spacing: 0) {
            // Sleek horizontal type filter pills (Keypads first! Syncs Floor Plan spotlight!)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(ControlTypeFilter.allCases) { f in
                        let count = allControls.filter { f.matches($0) }.count
                        let active = appState.controlFilter == f
                        Button {
                            appState.controlFilter = f
                            // Automatically spotlight matching controls on the Floor Plan!
                            switch f {
                            case .keypads, .seeTouch, .sunnata, .pico:
                                appState.floorPlanPinFilter = .keypads
                            case .dimmers:
                                appState.floorPlanPinFilter = .dimmers
                            case .all, .sensors:
                                appState.floorPlanPinFilter = .all
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Text(f.rawValue)
                                Text("\(count)")
                                    .foregroundStyle(active ? Color.black.opacity(0.70) : Color.secondary)
                            }
                            .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(active ? Color.cyan : Color.white.opacity(0.06), in: Capsule())
                            .foregroundStyle(active ? Color.black : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }

                    // Unplaced toggle pill
                    Button {
                        unplacedControlsOnly.toggle()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "mappin.slash")
                                .font(.system(size: 9))
                            Text("Unplaced")
                        }
                        .font(.system(size: 10.5, weight: unplacedControlsOnly ? .semibold : .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(unplacedControlsOnly ? Color.amberAccent : Color.white.opacity(0.06), in: Capsule())
                        .foregroundStyle(unplacedControlsOnly ? Color.black : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Show only controls not yet placed on the floor plan")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
            }

            Divider()

            List {
                ForEach(sortedRoomIds, id: \.self) { rid in
                    let rName = appState.room(byId: rid)?.name ?? (grouped[rid]?.first?.areaName ?? rid)
                    let entries = buildSidebarEntries(for: grouped[rid] ?? [])
                    Section {
                        ForEach(entries) { entry in
                            if entry.isMultiGang {
                                SidebarMultiGangGroupView(devices: entry.devices)
                            } else if let only = entry.devices.first {
                                SidebarKeypadRow(kp: only)
                            }
                        }
                    } header: {
                        EditableRoomSectionHeader(roomId: rid, roomName: rName)
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }

    // MARK: - Lights Tab (Quick Filter Pills: All | On | Linked | Unplaced)

    private var lightsList: some View {
        let baseZones = appState.displayZones
        let filtered = baseZones.filter { z in
            switch lightFilter {
            case .all:      return true
            case .on:       return (appState.zoneLevels[z.href] ?? 0) > 0
            case .linked:   return appState.linkedLightGroup(for: z.href) != nil
            case .unplaced: return appState.combinedFixtures(for: z.href).isEmpty
            }
        }
        let grouped = Dictionary(grouping: filtered, by: { appState.roomId(for: $0) })
        let sortedRoomIds = grouped.keys.sorted { idA, idB in
            let nameA = appState.room(byId: idA)?.name ?? idA
            let nameB = appState.room(byId: idB)?.name ?? idB
            return nameA.localizedCaseInsensitiveCompare(nameB) == .orderedAscending
        }

        return VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(LightQuickFilter.allCases) { f in
                        let count: Int = {
                            switch f {
                            case .all:      return baseZones.count
                            case .on:       return baseZones.filter { (appState.zoneLevels[$0.href] ?? 0) > 0 }.count
                            case .linked:   return baseZones.filter { appState.linkedLightGroup(for: $0.href) != nil }.count
                            case .unplaced: return baseZones.filter { appState.combinedFixtures(for: $0.href).isEmpty }.count
                            }
                        }()
                        let active = lightFilter == f
                        Button {
                            lightFilter = f
                        } label: {
                            HStack(spacing: 3) {
                                Text(f.rawValue)
                                Text("\(count)")
                                    .foregroundStyle(active ? Color.black.opacity(0.75) : Color.secondary)
                            }
                            .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(active ? Color.amberAccent : Color.white.opacity(0.06), in: Capsule())
                            .foregroundStyle(active ? Color.black : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
            }

            Divider()

            List {
                ForEach(sortedRoomIds, id: \.self) { rid in
                    let rName = appState.room(byId: rid)?.name ?? (grouped[rid]?.first?.areaName ?? rid)
                    Section {
                        ForEach(grouped[rid] ?? []) { zone in
                            SidebarZoneRow(zone: zone)
                        }
                    } header: {
                        EditableRoomSectionHeader(roomId: rid, roomName: rName)
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }
}

// MARK: - Sidebar Compact Multi-Gang Wallbox Row (1 clean row per physical wallbox!)

private struct SidebarMultiGangGroupView: View {
    @Environment(AppState.self) private var appState
    let devices: [LutronKeypadDevice]

    var body: some View {
        let lead = devices.first(where: { $0.isPrimaryKeypad && !$0.isOccupancySensor }) ?? devices[0]
        let isPlaced = appState.gangPin(for: lead) != nil
        let isSelected: Bool = {
            if case .keypad(let sel) = appState.selection {
                return devices.contains { $0.href == sel }
            }
            return false
        }()
        let isPlacingThis: Bool = {
            if case .keypad(let h) = appState.placementTarget {
                return devices.contains { $0.href == h }
            }
            return false
        }()
        let hasKeypad = devices.contains { $0.isPrimaryKeypad && !$0.isOccupancySensor }
        let hasMirror = devices.contains { appState.mirrorGroup(for: $0.href) != nil }
        let hasMedia = devices.contains { appState.media(for: $0.href).hasAnyImage }
        let accent: Color = hasKeypad ? .cyan : .green
        let pinColor: Color = isPlacingThis ? .amberAccent : (isPlaced ? accent : .secondary)

        let summaryText: String = {
            let kpCount = devices.filter { $0.isPrimaryKeypad && !$0.isOccupancySensor }.count
            let dimCount = devices.filter { $0.isWallDimmer && !$0.isPrimaryKeypad }.count
            var parts: [String] = []
            if kpCount > 0 { parts.append("\(kpCount) Keypad\(kpCount == 1 ? "" : "s")") }
            if dimCount > 0 { parts.append("\(dimCount) Dimmer\(dimCount == 1 ? "" : "s")") }
            if parts.isEmpty { return "\(devices.count) Controls" }
            return parts.joined(separator: " + ")
        }()

        HStack(spacing: 8) {
            // Crisp mini multi-gang wallplate icon reflecting exact left-to-right order!
            HStack(spacing: 1.5) {
                ForEach(devices) { dev in
                    let isKp = dev.isPrimaryKeypad && !dev.isOccupancySensor
                    RoundedRectangle(cornerRadius: 1.2)
                        .fill(isKp ? Color.cyan.opacity(isPlaced ? 0.9 : 0.55) : Color.green.opacity(isPlaced ? 0.9 : 0.55))
                        .frame(width: 4, height: 10)
                }
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 2.5)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(accent.opacity(isSelected ? 0.9 : 0.35), lineWidth: 0.8).allowsHitTesting(false))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(appState.gangDisplayName(for: devices))
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text("\(devices.count)g")
                        .font(.system(size: 8.5, weight: .bold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(accent.opacity(0.18), in: Capsule())
                        .foregroundStyle(accent)
                    if hasMirror {
                        Image(systemName: "infinity")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.cyan)
                    }
                    if hasMedia {
                        Image(systemName: "photo.fill")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.secondary)
                    }
                }
                Text(summaryText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                appState.placementTarget = isPlacingThis ? nil : .keypad(lead.href)
            } label: {
                Image(systemName: isPlaced ? "mappin.circle.fill" : "mappin.and.ellipse")
                    .foregroundStyle(pinColor)
            }
            .buttonStyle(.plain)
            .help(isPlaced ? "Move this \(devices.count)-gang wallbox on the floor plan" : "Place this \(devices.count)-gang wallbox on the floor plan")
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .listRowBackground(isSelected ? accent.opacity(0.20) : Color.clear)
        .onTapGesture {
            appState.selection = .keypad(lead.href)
            appState.selectedButtonHref = lead.programmedButtons.first?.href
        }
        .contextMenu {
            ForEach(Array(devices.enumerated()), id: \.element.href) { idx, dev in
                Button("Slot \(idx + 1): \(appState.displayName(for: dev))") {
                    appState.selection = .keypad(dev.href)
                    appState.selectedButtonHref = dev.programmedButtons.first?.href
                }
            }
            Divider()
            Button(isPlaced ? "Move Wallbox on Floor Plan" : "Place Wallbox on Floor Plan") {
                appState.viewMode = .floorPlan
                appState.placementTarget = .keypad(lead.href)
            }
            if isPlaced {
                Button("Remove Wallbox Pin", role: .destructive) {
                    appState.removeKeypadPin(lead.href)
                }
            }
        }
    }
}

// MARK: - Sidebar Rows

private struct SidebarKeypadRow: View {
    @Environment(AppState.self) private var appState
    let kp: LutronKeypadDevice
    var showRoomPrefix: Bool = false
    var hidePinButton: Bool = false

    var body: some View {
        let siblings = appState.wallboxSiblings(for: kp)
        let gangCount = siblings.count
        let isPlaced = appState.gangPin(for: kp) != nil
        let isPlacingThis = appState.placementTarget == .keypad(kp.href)
        let isPico = kp.deviceType.lowercased().contains("pico")
        let isDimmerOnly = kp.isWallDimmer && !kp.isPrimaryKeypad
        let isSensor = kp.isOccupancySensor
        let isOccupied = isSensor && appState.isOccupied(kp)
        let isMirrored = appState.mirrorGroup(for: kp.href) != nil
        let hasMedia = appState.media(for: kp.href).hasAnyImage
        let cleanType = kp.deviceType.replacingOccurrences(of: "Keypad", with: "")
        let accent: Color = isSensor ? (isOccupied ? .green : .teal) : (isDimmerOnly ? .green : .cyan)
        let pinColor: Color = isPlacingThis ? .amberAccent : (isPlaced ? accent : .secondary)
        let candidates = appState.gangCandidates(for: kp)

        let subtitle: String = {
            let roomPrefix = showRoomPrefix ? "\(appState.roomName(for: kp)) · " : ""
            if isSensor {
                let occ = appState.occupancyStatus(for: kp)
                let bat = appState.sensorBattery[kp.href].map { " · Battery \($0)" } ?? ""
                return roomPrefix + "Motion Sensor · \(occ)\(bat)"
            }
            if isDimmerOnly {
                let loadNames = kp.localZoneHrefs.compactMap { appState.zoneByHref[$0]?.name }.joined(separator: ", ")
                return roomPrefix + (loadNames.isEmpty ? "Wall Dimmer · \(kp.name)" : "Dimmer → \(loadNames)")
            }
            return roomPrefix + "\(kp.programmedButtons.count) btns · \(cleanType)"
        }()

        let rowIcon: String = {
            if isSensor { return "figure.walk.motion" }
            if isDimmerOnly { return "slider.vertical.3" }
            return isPico ? "rectangle.portrait" : "rectangle.grid.1x2.fill"
        }()

        HStack(spacing: 8) {
            Image(systemName: rowIcon)
                .foregroundStyle((isPlaced || isOccupied) ? accent : Color.secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(appState.displayName(for: kp))
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    if gangCount > 1 && !hidePinButton {
                        Text("\(gangCount)g")
                            .font(.system(size: 8.5, weight: .bold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.cyan.opacity(0.18), in: Capsule())
                            .foregroundStyle(.cyan)
                    }
                    if isMirrored {
                        Image(systemName: "infinity")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.cyan)
                    }
                    if hasMedia {
                        Image(systemName: "photo.fill")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.secondary)
                    }
                }
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if !hidePinButton {
                Button {
                    appState.placementTarget = isPlacingThis ? nil : .keypad(kp.href)
                } label: {
                    Image(systemName: isPlaced ? "mappin.circle.fill" : "mappin.and.ellipse")
                        .foregroundStyle(pinColor)
                }
                .buttonStyle(.plain)
                .help(isPlaced ? "Move on floor plan" : "Place on floor plan")
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .listRowBackground(appState.selection == .keypad(kp.href) ? accent.opacity(0.20) : Color.clear)
        .onTapGesture {
            appState.selection = .keypad(kp.href)
            appState.selectedButtonHref = nil
        }
        .contextMenu {
            if !candidates.isEmpty {
                Menu("Group in Multi-Gang with…") {
                    ForEach(candidates) { other in
                        Button("\(appState.displayName(for: other))") {
                            appState.groupIntoWallbox(deviceHref: kp.href, partnerHref: other.href)
                        }
                    }
                }
            }
            if gangCount > 1 {
                Button("Remove from \(gangCount)-Gang Box") {
                    appState.ungroupFromWallbox(deviceHref: kp.href)
                }
            }
            Divider()
            Button(isPlaced ? "Move Pin on Floor Plan" : "Place on Floor Plan") {
                appState.viewMode = .floorPlan
                appState.placementTarget = .keypad(kp.href)
            }
            if isPlaced {
                Button("Remove Pin from Plan", role: .destructive) {
                    appState.removeKeypadPin(kp.href)
                }
            }
        }
    }
}

private struct SidebarZoneRow: View {
    @Environment(AppState.self) private var appState
    let zone: LutronZone
    var showRoomPrefix: Bool = false

    var body: some View {
        let primaryHref = appState.primaryZoneHref(for: zone.href)
        let lvl = appState.zoneLevels[primaryHref] ?? 0
        let zFixtures = appState.combinedFixtures(for: zone.href)
        let isPlaced = !zFixtures.isEmpty
        let isPlacingThis: Bool = {
            if case .fixture(let zh, _) = appState.placementTarget {
                return appState.primaryZoneHref(for: zh) == primaryHref
            }
            return false
        }()
        let hasMedia = appState.media(for: primaryHref).hasAnyImage
        let isLinkedLight = appState.linkedLightGroup(for: zone.href) != nil
        let ctrlCount = appState.combinedControllers(for: zone.href).count
        let bulbColor: Color = lvl > 0 ? .amberAccent : .secondary
        let pinColor: Color = isPlacingThis ? .amberAccent : (isPlaced ? Color.amberAccent.opacity(0.85) : .secondary)
        let btnLabel = ctrlCount == 1 ? "button" : "buttons"
        let roomPrefix = showRoomPrefix ? "\(appState.roomName(for: zone)) · " : ""

        HStack(spacing: 8) {
            Button {
                appState.toggleZone(primaryHref)
            } label: {
                Image(systemName: lvl > 0 ? "lightbulb.fill" : "lightbulb")
                    .foregroundStyle(bulbColor)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if isLinkedLight {
                        Image(systemName: "infinity")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.amberAccent)
                    }
                    Text(appState.lightDisplayName(for: zone))
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    if zFixtures.count > 1 {
                        Text("×\(zFixtures.count)")
                            .font(.system(size: 8.5, weight: .bold))
                            .padding(.horizontal, 4)
                            .background(Color.amberAccent.opacity(0.2), in: Capsule())
                            .foregroundStyle(.amberAccent)
                    }
                    if hasMedia {
                        Image(systemName: "photo.fill")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.secondary)
                    }
                }
                Text("\(roomPrefix)\(lvl)% · \(ctrlCount) \(btnLabel)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()

            Button {
                appState.placementTarget = isPlacingThis ? nil : .fixture(zoneHref: primaryHref, kind: .downlight)
            } label: {
                Image(systemName: isPlaced ? "mappin.circle.fill" : "mappin.and.ellipse")
                    .foregroundStyle(pinColor)
            }
            .buttonStyle(.plain)
            .help(isPlaced ? "Add another dot on floor plan" : "Place light dot on floor plan")
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .listRowBackground(appState.selection == .zone(primaryHref) ? Color.amberAccent.opacity(0.20) : Color.clear)
        .onTapGesture {
            appState.selection = .zone(primaryHref)
            appState.selectedButtonHref = nil
        }
    }
}

private struct SidebarRoomRow: View {
    @Environment(AppState.self) private var appState
    let room: DimwitRoom

    @State private var isEditing = false
    @State private var isHovered = false
    @State private var draftName = ""

    var body: some View {
        let roomZones = appState.displayZones.filter { appState.roomId(for: $0) == room.id }
        let lightZones = roomZones.filter { !appState.isFanOrUnsafeToPulse($0) }
        let litCount = lightZones.filter { (appState.zoneLevels[$0.href] ?? 0) > 0 }.count
        let live = appState.roomLiveAverage(forRoom: room.id)
        let presetCount = appState.roomPresets(forRoom: room.id).count
        let isSelected = appState.selection == .area(room.id) || appState.focusedRoomId == room.id

        HStack(spacing: 8) {
            Button {
                appState.setRoomLiveLevel(roomId: room.id, level: live.anyOn ? 0 : 100, immediate: true)
            } label: {
                ZStack {
                    if live.anyOn {
                        Circle()
                            .fill(Color.orange.opacity(0.22 + 0.25 * Double(live.avgPercent) / 100.0))
                            .frame(width: 22, height: 22)
                    }
                    Circle()
                        .fill(live.anyOn ? Color.orange : Color.secondary.opacity(0.28))
                        .frame(width: 9, height: 9)
                }
                .frame(width: 22, height: 22)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(live.anyOn ? "Turn off \(room.name)" : "Turn on \(room.name)")

            if isEditing {
                TextField("Room Name", text: $draftName)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .onSubmit { commit() }
                Button("Save") { commit() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                Button {
                    isEditing = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2)
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(room.name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    if live.anyOn {
                        Text("\(litCount) on · \(live.avgPercent)%")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.orange.opacity(0.9))
                            .monospacedDigit()
                    } else {
                        let count = roomZones.count
                        Text(count == 0 ? "No lights" : "All off · \(count) \(count == 1 ? "light" : "lights")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if isHovered {
                    Button {
                        draftName = room.name
                        isEditing = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(room.isNativeRA3 ? "Rename Room on RA3" : "Rename Room")
                } else if presetCount > 0 {
                    Text("\(presetCount)")
                        .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.amberAccent.opacity(0.9))
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Color.amberAccent.opacity(0.14), in: Capsule())
                        .help("\(presetCount) saved Room Preset\(presetCount == 1 ? "" : "s")")
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            isSelected
                ? Color.accentColor.opacity(0.22)
                : (isHovered ? Color.white.opacity(0.055) : Color.clear),
            in: RoundedRectangle(cornerRadius: 7)
        )
        .contentShape(RoundedRectangle(cornerRadius: 7))
        .onHover { isHovered = $0 }
        .onTapGesture {
            if !isEditing {
                appState.focusRoom(room.id)
            }
        }
    }

    private func commit() {
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        isEditing = false
        guard !name.isEmpty, name != room.name else { return }
        Task { await appState.renameRoom(id: room.id, to: name) }
    }
}

struct EditableRoomSectionHeader: View {
    @Environment(AppState.self) private var appState
    let roomId: String
    let roomName: String

    @State private var isEditing = false
    @State private var draft = ""
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            if isEditing {
                TextField("Room Name", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.mini)
                    .onSubmit { commit() }
                    .onExitCommand { isEditing = false }
                Button("Save") { commit() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                Button {
                    isEditing = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9))
                }
                .buttonStyle(.plain)
            } else {
                Text(roomName)
                    .lineLimit(1)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        draft = roomName
                        isEditing = true
                    }
                    .onTapGesture(count: 1) {
                        appState.selection = .area(roomId)
                        appState.selectedButtonHref = nil
                    }
                Spacer()
                Button {
                    draft = roomName
                    isEditing = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 10))
                        .foregroundStyle(isHovered ? Color.primary : Color.secondary.opacity(0.6))
                }
                .buttonStyle(.plain)
                .help("Rename '\(roomName)' (syncs to RA3)")
            }
        }
        .onHover { isHovered = $0 }
    }

    private func commit() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        isEditing = false
        guard !trimmed.isEmpty, trimmed != roomName else { return }
        Task { await appState.renameRoom(id: roomId, to: trimmed) }
    }
}
