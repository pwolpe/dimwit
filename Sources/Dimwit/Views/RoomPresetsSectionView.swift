import SwiftUI

// MARK: - Room Inspector: Live Preset Strip + Inline Editor + Auto-Discovery

struct RoomPresetsSectionView: View {
    @Environment(AppState.self) private var appState
    let room: DimwitRoom

    @State private var editingPresetId: UUID? = nil
    @State private var activeRibbonPresetId: UUID? = nil
    @State private var showSnapshotPopover = false
    @State private var snapshotName = ""
    @State private var showDiscovered = false

    var body: some View {
        let presets = appState.roomPresets(forRoom: room.id)
        let discovered = appState.discoveredRoomPresets(forRoom: room.id)

        VStack(alignment: .leading, spacing: 10) {
            // Section Header
            HStack(spacing: 6) {
                Text("PRESETS (\(presets.count))")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.9)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    snapshotName = suggestedSnapshotName(existing: presets)
                    showSnapshotPopover = true
                } label: {
                    Label("Snapshot Room", systemImage: "camera.aperture")
                        .font(.caption2.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .tint(.amberAccent)
                .help("Save this room's current live light levels as a reusable Preset")
                .popover(isPresented: $showSnapshotPopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Save \(room.name) Preset")
                            .font(.headline)
                        Text("Captures this room's current live light levels so you can play it anytime or snap it into any button or scene.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        TextField("e.g. Bright, Dinner, Lounge, Bedtime", text: $snapshotName)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { commitSnapshot() }
                        HStack {
                            Spacer()
                            Button("Cancel") { showSnapshotPopover = false }
                                .controlSize(.small)
                            Button("Save Preset") { commitSnapshot() }
                                .buttonStyle(.borderedProminent)
                                .tint(.amberAccent)
                                .controlSize(.small)
                                .disabled(snapshotName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(14)
                    .frame(width: 280)
                }
            }

            // Saved Preset Pills (live match halo + one-click play + inline edit!)
            if !presets.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(presets) { preset in
                        roomPresetPill(preset)
                    }
                }

                // Instant clickable "Used by" ribbon for the active/clicked preset (zero extra clicks!)
                let ribbonPreset: RoomPreset? = {
                    if let activeId = activeRibbonPresetId,
                       let match = presets.first(where: { $0.id == activeId }) {
                        return match
                    }
                    return presets.first(where: { appState.isRoomPresetLiveMatch($0) })
                }()

                if editingPresetId == nil, let rp = ribbonPreset {
                    let usages = appState.usages(of: rp.id)
                    if !usages.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 5) {
                                Image(systemName: rp.autoSymbol)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.amberAccent)
                                Text("\(rp.name) · used by")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    withAnimation(.snappy(duration: 0.16)) {
                                        editingPresetId = rp.id
                                    }
                                } label: {
                                    Text("Edit")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(.cyan)
                                }
                                .buttonStyle(.plain)
                            }

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 5)], alignment: .leading, spacing: 5) {
                                ForEach(usages) { usage in
                                    let isScene: Bool = {
                                        if case .scene = usage.kind { return true }
                                        return false
                                    }()
                                    Button {
                                        switch usage.kind {
                                        case .scene(let id):
                                            appState.selection = .behavior(id)
                                        case .button(let kpHref, let btnHref, let slot):
                                            appState.selection = .keypad(kpHref)
                                            appState.selectedButtonHref = btnHref
                                            appState.selectedSlot = slot
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: isScene ? "sparkles" : "square.grid.2x2")
                                                .font(.system(size: 9))
                                                .foregroundStyle(isScene ? Color.purple : Color.cyan)
                                            Text(usage.title)
                                                .font(.system(size: 10, weight: .medium))
                                                .foregroundStyle(.primary.opacity(0.92))
                                                .lineLimit(1)
                                            Spacer(minLength: 2)
                                            Image(systemName: "arrow.up.right")
                                                .font(.system(size: 8))
                                                .foregroundStyle(.tertiary)
                                        }
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 4)
                                        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 6))
                                    }
                                    .buttonStyle(.plain)
                                    .help("\(usage.title) (\(usage.subtitle)) — Click to inspect")
                                }
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(Color.amberAccent.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.amberAccent.opacity(0.20), lineWidth: 0.8)
                                .allowsHitTesting(false)
                        )
                    }
                }
            }

            // Inline Expanded Editor for selected RoomPreset
            if let editId = editingPresetId,
               let preset = appState.roomPresetById[editId],
               preset.roomId == room.id {
                RoomPresetInlineEditorCard(
                    preset: preset,
                    room: room,
                    onClose: {
                        withAnimation(.snappy(duration: 0.18)) {
                            editingPresetId = nil
                            if appState.focusedRoomPresetId == editId {
                                appState.focusedRoomPresetId = nil
                            }
                        }
                    }
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // ✨ Auto-Discovery (quiet collapsed disclosure by default — zero nagging!)
            if !discovered.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Button {
                            withAnimation(.snappy(duration: 0.16)) {
                                showDiscovered.toggle()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "sparkles")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(showDiscovered ? Color.cyan : Color.secondary)
                                Text("\(discovered.count) setting\(discovered.count == 1 ? "" : "s") found in buttons")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(showDiscovered ? Color.primary.opacity(0.9) : Color.secondary)
                                Spacer(minLength: 4)
                                Image(systemName: showDiscovered ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if showDiscovered && discovered.count > 1 {
                            Button("Save All") {
                                withAnimation(.snappy(duration: 0.2)) {
                                    for item in discovered {
                                        appState.promoteDiscoveredPreset(item, autoLink: true)
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                            .tint(.cyan)
                            .controlSize(.mini)
                            .help("Promote all \(discovered.count) discovered settings into \(room.name) Presets and auto-link matching buttons")
                        }
                    }

                    if showDiscovered {
                        VStack(spacing: 5) {
                            ForEach(discovered) { item in
                                discoveredRow(item)
                            }
                        }
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, showDiscovered ? 9 : 6)
                .background(showDiscovered ? Color.cyan.opacity(0.06) : Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(showDiscovered ? Color.cyan.opacity(0.22) : Color.white.opacity(0.07), lineWidth: 0.9)
                        .allowsHitTesting(false)
                )
            }
        }
        .onAppear {
            if let focused = appState.focusedRoomPresetId,
               appState.roomPresetById[focused]?.roomId == room.id {
                editingPresetId = focused
            }
        }
        .onChange(of: appState.focusedRoomPresetId) { _, newId in
            if let newId, appState.roomPresetById[newId]?.roomId == room.id {
                withAnimation(.snappy(duration: 0.18)) {
                    editingPresetId = newId
                }
            }
        }
        .onDisappear {
            appState.hoveredPresetPreviewTargets = nil
        }
    }

    private func commitSnapshot() {
        let trimmed = snapshotName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let created = appState.snapshotRoomPreset(roomId: room.id, name: trimmed)
        showSnapshotPopover = false
        withAnimation(.snappy(duration: 0.18)) {
            editingPresetId = created.id
        }
    }

    private func suggestedSnapshotName(existing: [RoomPreset]) -> String {
        let live = appState.roomLiveAverage(forRoom: room.id)
        let taken = Set(existing.map { $0.name.lowercased() })
        let candidates: [String]
        if !live.anyOn {
            candidates = ["Off", "Dark"]
        } else if live.avgPercent >= 70 {
            candidates = ["Bright", "Day", "Full"]
        } else if live.avgPercent >= 30 {
            candidates = ["Dinner", "Evening", "Medium"]
        } else {
            candidates = ["Lounge", "Low", "Night", "Dim"]
        }
        for c in candidates where !taken.contains(c.lowercased()) {
            return c
        }
        return ""
    }

    @ViewBuilder
    private func roomPresetPill(_ preset: RoomPreset) -> some View {
        let isLive = appState.isRoomPresetLiveMatch(preset)
        let isEditing = editingPresetId == preset.id
        let usageCount = appState.usages(of: preset.id).count
        let iconColor: Color = isLive ? .amberAccent : (preset.isAllOff ? .secondary : .primary.opacity(0.85))
        let subColor: Color = isLive ? .amberAccent.opacity(0.9) : .secondary
        let bgColor: Color = isLive ? .amberAccent.opacity(0.18) : (isEditing ? .cyan.opacity(0.12) : .white.opacity(0.055))
        let borderColor: Color = isLive ? .amberAccent.opacity(0.75) : (isEditing ? .cyan.opacity(0.6) : .white.opacity(0.10))
        let subtitle = usageCount > 0 ? "\(usageCount) linked" : "\(preset.targets.count) light\(preset.targets.count == 1 ? "" : "s")"

        HStack(spacing: 5) {
            Button {
                activeRibbonPresetId = preset.id
                appState.activateRoomPreset(preset)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: preset.autoSymbol)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(iconColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(preset.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 9))
                            .foregroundStyle(subColor)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Click to activate \(room.name) · \(preset.name) live")

            Button {
                withAnimation(.snappy(duration: 0.16)) {
                    editingPresetId = isEditing ? nil : preset.id
                }
            } label: {
                Image(systemName: isEditing ? "chevron.up" : "pencil")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(isEditing ? Color.cyan : (isLive ? Color.amberAccent.opacity(0.9) : Color.secondary))
                    .frame(width: 21, height: 21)
                    .background(Color.white.opacity(isEditing ? 0.14 : 0.07), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Rename, edit levels, or view linked buttons for '\(preset.name)'")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(bgColor, in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(borderColor, lineWidth: isLive || isEditing ? 1.3 : 0.8)
                .allowsHitTesting(false)
        )
        .shadow(color: isLive ? Color.amberAccent.opacity(0.28) : .clear, radius: 6)
        .contextMenu {
            let presetPin = HomePin.roomPreset(preset.id)
            let isPinned = appState.isPinnedToHome(presetPin)
            Button {
                appState.activateRoomPreset(preset)
            } label: {
                Label("Run '\(preset.name)' Live", systemImage: "play.fill")
            }
            Button {
                appState.toggleHomePin(presetPin)
            } label: {
                Label(isPinned ? "Unpin from Home" : "Pin to Home", systemImage: isPinned ? "star.slash" : "star")
            }
            Button {
                withAnimation(.snappy(duration: 0.16)) {
                    editingPresetId = preset.id
                }
            } label: {
                Label("Rename / Edit Preset…", systemImage: "pencil")
            }
            Divider()
            Button(role: .destructive) {
                appState.deleteRoomPreset(preset.id)
                if editingPresetId == preset.id { editingPresetId = nil }
            } label: {
                Label("Delete Preset", systemImage: "trash")
            }
        }
        .onHover { hovering in
            appState.hoveredPresetPreviewTargets = hovering ? preset.targets : nil
        }
    }

    @ViewBuilder
    private func discoveredRow(_ item: DiscoveredRoomPreset) -> some View {
        let allOff = item.targets.allSatisfy { $0.kind == .dimmed ? $0.level == 0 : !$0.switchedOn }
        let symbol = RoomPreset.inferredSymbol(for: item.suggestedName, isAllOff: allOff)
        let levelsSummary = item.targets.prefix(3).map { t -> String in
            let name = appState.zoneByHref[t.zoneHref].map { appState.lightDisplayName(for: $0) } ?? ""
            let val = t.kind == .dimmed ? "\(t.level)%" : (t.switchedOn ? "On" : "Off")
            return "\(name) \(val)"
        }.joined(separator: " · ")

        HStack(spacing: 7) {
            Button {
                appState.previewTargetsLive(item.targets)
                appState.statusBanner = "Previewing \(room.name) · \(item.suggestedName)"
                appState.clearStatusBannerSoon()
            } label: {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(allOff ? Color.secondary : Color.cyan)
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.06), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Preview these levels live in \(room.name)")

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(item.suggestedName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Text("· \(item.callerCount) caller\(item.callerCount == 1 ? "" : "s")")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Color.cyan.opacity(0.9))
                        .lineLimit(1)
                }
                Text(levelsSummary + (item.targets.count > 3 ? " +\(item.targets.count - 3)" : ""))
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if !item.sourceLabels.isEmpty {
                    Text("From: \(item.sourceLabels.prefix(3).joined(separator: ", "))")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Button("Save") {
                withAnimation(.snappy(duration: 0.18)) {
                    _ = appState.promoteDiscoveredPreset(item, autoLink: true)
                }
            }
            .buttonStyle(.bordered)
            .tint(.cyan)
            .controlSize(.mini)
            .help("Save as '\(room.name) · \(item.suggestedName)' and auto-link matching buttons")
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
        .onHover { hovering in
            appState.hoveredPresetPreviewTargets = hovering ? item.targets : nil
        }
    }
}

// MARK: - Inline RoomPreset Editor Card (Trim-Protected Sliders + Used-By Provenance + Fan-Out Save)

private struct RoomPresetInlineEditorCard: View {
    @Environment(AppState.self) private var appState
    let preset: RoomPreset
    let room: DimwitRoom
    let onClose: () -> Void

    @State private var draft: RoomPreset
    @State private var isDirty = false
    @State private var livePreview = true

    init(preset: RoomPreset, room: DimwitRoom, onClose: @escaping () -> Void) {
        self.preset = preset
        self.room = room
        self.onClose = onClose
        self._draft = State(initialValue: preset)
    }

    var body: some View {
        let usages = appState.usages(of: preset.id)
        let roomZones = appState.displayZones.filter { appState.roomId(for: $0) == room.id }
        let presentZoneHrefs = Set(draft.targets.map(\.zoneHref))
        let addableZones = roomZones.filter { !presentZoneHrefs.contains($0.href) }

        VStack(alignment: .leading, spacing: 10) {
            // Header: Name + Live Play + Close
            HStack(spacing: 6) {
                Image(systemName: draft.autoSymbol)
                    .foregroundStyle(.amberAccent)
                    .font(.caption.bold())
                TextField("Preset Name", text: $draft.name)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.weight(.semibold))
                    .onChange(of: draft.name) { _, _ in isDirty = true }

                Button {
                    appState.activateRoomPreset(draft)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Test this preset live in \(room.name)")

                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            // Quick utility bar: Live Preview pill + Capture + Add Light
            HStack(spacing: 6) {
                Toggle(isOn: $livePreview) {
                    Label("Live", systemImage: livePreview ? "bolt.fill" : "bolt.slash")
                        .font(.caption2.weight(.medium))
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)
                .tint(livePreview ? .green : .secondary)
                .controlSize(.mini)

                Spacer()

                Button {
                    draft.targets = appState.capturedLiveTargets(from: draft.targets)
                    isDirty = true
                } label: {
                    Label("Capture", systemImage: "camera.aperture")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Update these targets from the room's current live brightness")

                if !addableZones.isEmpty {
                    Menu {
                        ForEach(addableZones) { z in
                            Button(appState.lightDisplayName(for: z)) {
                                let lvl = appState.zoneLevels[z.href] ?? 50
                                let newT = z.isSwitched
                                    ? BehaviorTarget(zoneHref: z.href, kind: .switched, level: lvl > 0 ? 100 : 0, switchedOn: lvl > 0, fadeTime: "0", delayTime: "0")
                                    : BehaviorTarget(zoneHref: z.href, kind: .dimmed, level: lvl, switchedOn: lvl > 0, fadeTime: "2", delayTime: "0")
                                draft.targets.append(newT)
                                isDirty = true
                            }
                        }
                    } label: {
                        Label("Add", systemImage: "plus")
                            .font(.caption2)
                    }
                    .controlSize(.mini)
                }
            }

            // Sliders for each target in this RoomPreset (keyed by stable zoneHref so removing never crashes!)
            if draft.targets.isEmpty {
                Text("No lights in this preset yet. Click **+ Add** above.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 6) {
                    ForEach(draft.targets, id: \.zoneHref) { target in
                        presetTargetRow(target)
                    }
                }
            }

            // Used-By Provenance Chips
            if !usages.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("USED BY (\(usages.count))")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 5)], alignment: .leading, spacing: 5) {
                        ForEach(usages) { usage in
                            Button {
                                navigate(to: usage)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: isSceneUsage(usage) ? "sparkles" : "square.grid.2x2")
                                        .font(.system(size: 9))
                                        .foregroundStyle(isSceneUsage(usage) ? Color.purple : Color.cyan)
                                    Text(usage.title)
                                        .font(.system(size: 10, weight: .medium))
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 8))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .help("\(usage.title) (\(usage.subtitle)) — Click to inspect")
                        }
                    }
                }
                .padding(.top, 2)
            }

            // Save / Delete footer
            HStack(spacing: 6) {
                Button(role: .destructive) {
                    appState.deleteRoomPreset(preset.id)
                    onClose()
                } label: {
                    Image(systemName: "trash")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Delete preset (any linked scenes keep their current light levels)")

                Spacer()

                if isDirty {
                    Button("Reset") {
                        draft = preset
                        isDirty = false
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        let toSave = draft
                        isDirty = false
                        Task { await appState.saveRoomPresetAndPushAll(toSave) }
                    } label: {
                        HStack(spacing: 4) {
                            if appState.isSyncing { ProgressView().controlSize(.mini) }
                            Text(usages.isEmpty ? "Save Preset" : "Save & Sync (\(usages.count))")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.amberAccent)
                    .controlSize(.small)
                    .disabled(appState.isSyncing || draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.cyan.opacity(0.35), lineWidth: 1)
                .allowsHitTesting(false)
        )
        .onChange(of: preset) { _, newVal in
            if !isDirty { draft = newVal }
        }
        .id(preset.id)
    }

    private func isSceneUsage(_ u: RoomPresetUsage) -> Bool {
        if case .scene = u.kind { return true }
        return false
    }

    private func navigate(to usage: RoomPresetUsage) {
        switch usage.kind {
        case .scene(let id):
            appState.selection = .behavior(id)
        case .button(let kpHref, let btnHref, let slot):
            appState.selection = .keypad(kpHref)
            appState.selectedButtonHref = btnHref
            appState.selectedSlot = slot
        }
    }

    @ViewBuilder
    private func presetTargetRow(_ fallbackTarget: BehaviorTarget) -> some View {
        let zh = fallbackTarget.zoneHref
        let t = draft.targets.first(where: { $0.zoneHref == zh }) ?? fallbackTarget
        let zone = appState.zoneByHref[zh]
        let label = zone.map { appState.lightDisplayName(for: $0) } ?? zh
        let trim = appState.lowEndTrim(for: zh)
        let isBelowTrim = t.kind == .dimmed && t.level > 0 && (trim.map { t.level < $0 } ?? false)

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                if isBelowTrim, let trim {
                    Text("< \(trim)% min")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.orange.opacity(0.18), in: Capsule())
                }
                Spacer()
                if t.kind == .dimmed {
                    Text(t.level == 0 ? "Off" : "\(t.level)%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(t.level > 0 ? Color.amberAccent : Color.secondary)
                        .frame(width: 34, alignment: .trailing)
                } else {
                    Toggle("", isOn: Binding(
                        get: { draft.targets.first(where: { $0.zoneHref == zh })?.switchedOn ?? fallbackTarget.switchedOn },
                        set: { newVal in
                            if let idx = draft.targets.firstIndex(where: { $0.zoneHref == zh }) {
                                draft.targets[idx].switchedOn = newVal
                                draft.targets[idx].level = newVal ? 100 : 0
                                isDirty = true
                                if livePreview {
                                    appState.setLiveZoneLevel(zh, level: newVal ? 100 : 0, immediate: true)
                                }
                            }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                }
                Button {
                    draft.targets.removeAll { $0.zoneHref == zh }
                    isDirty = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Remove \(label) from this preset (leave untouched)")
            }

            if t.kind == .dimmed {
                Slider(
                    value: Binding(
                        get: { Double(draft.targets.first(where: { $0.zoneHref == zh })?.level ?? fallbackTarget.level) },
                        set: { raw in
                            guard let idx = draft.targets.firstIndex(where: { $0.zoneHref == zh }) else { return }
                            var v = Int(raw.rounded())
                            if let trim, v > 0 && v < trim {
                                v = v < (trim / 2) ? 0 : trim
                            }
                            draft.targets[idx].level = v
                            draft.targets[idx].switchedOn = v > 0
                            isDirty = true
                            if livePreview {
                                appState.setLiveZoneLevel(zh, level: v)
                            }
                        }
                    ),
                    in: 0...100,
                    step: 1
                )
                .tint(isBelowTrim ? .orange : .amberAccent)
                .controlSize(.mini)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
    }
}

// MARK: - Reusable Snap-Together Bound Room Preset Card (Used in Button & Scene Inspectors)

struct BoundRoomPresetCard: View {
    @Environment(AppState.self) private var appState
    let binding: RoomPresetBinding
    let onSwapPreset: (UUID) -> Void
    let onDetachToCustom: () -> Void
    let onRemoveRoom: (() -> Void)?

    var body: some View {
        let roomName = appState.room(byId: binding.roomId)?.name ?? "Room"
        let activePreset = appState.roomPresetById[binding.presetId]
        let roomPresets = appState.roomPresets(forRoom: binding.roomId)
        let discovered = appState.discoveredRoomPresets(forRoom: binding.roomId)
        let usageCount = activePreset.map { appState.usages(of: $0.id).count } ?? 0

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: activePreset?.autoSymbol ?? "lightbulb.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle((activePreset?.isAllOff ?? false) ? Color.secondary : Color.amberAccent)

                Text(roomName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)

                Menu {
                    Section("\(roomName) Presets") {
                        ForEach(roomPresets) { rp in
                            Button {
                                onSwapPreset(rp.id)
                            } label: {
                                if rp.id == binding.presetId {
                                    Label(rp.name, systemImage: "checkmark")
                                } else {
                                    Label(rp.name, systemImage: rp.autoSymbol)
                                }
                            }
                        }
                    }
                    if !discovered.isEmpty {
                        Section("From \(roomName) Buttons") {
                            ForEach(discovered) { item in
                                let allOff = item.targets.allSatisfy { $0.kind == .dimmed ? $0.level == 0 : !$0.switchedOn }
                                let sym = RoomPreset.inferredSymbol(for: item.suggestedName, isAllOff: allOff)
                                Button {
                                    let created = appState.promoteDiscoveredPreset(item, autoLink: true)
                                    onSwapPreset(created.id)
                                } label: {
                                    Label(item.suggestedName, systemImage: sym)
                                }
                            }
                        }
                    }
                    Divider()
                    if let activePreset {
                        Button {
                            appState.focusedRoomPresetId = activePreset.id
                            appState.selection = .area(binding.roomId)
                        } label: {
                            Label(
                                usageCount > 1 ? "Edit '\(activePreset.name)' (updates \(usageCount))" : "Edit '\(activePreset.name)' Preset…",
                                systemImage: "slider.horizontal.3"
                            )
                        }
                    }
                    Button {
                        onDetachToCustom()
                    } label: {
                        Label("Detach to Custom Sliders", systemImage: "arrow.triangle.branch")
                    }
                    if let onRemoveRoom {
                        Divider()
                        Button(role: .destructive) {
                            onRemoveRoom()
                        } label: {
                            Label("Remove \(roomName)", systemImage: "trash")
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(activePreset?.name ?? "Missing Preset")
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.amberAccent.opacity(0.16), in: Capsule())
                    .overlay(Capsule().stroke(Color.amberAccent.opacity(0.45), lineWidth: 0.9).allowsHitTesting(false))
                    .foregroundStyle(.amberAccent)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Swap \(roomName) preset, edit preset globally, or detach to custom sliders")

                Spacer(minLength: 4)

                if let activePreset {
                    Button {
                        appState.focusedRoomPresetId = activePreset.id
                        appState.selection = .area(binding.roomId)
                    } label: {
                        Text(usageCount > 1 ? "Edit · \(usageCount)" : "Edit")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.cyan)
                    }
                    .buttonStyle(.plain)
                    .help("Open \(roomName) · \(activePreset.name) editor")
                }
            }

            // Compact read-only target chips so you immediately see what lights are inside
            if let activePreset, !activePreset.targets.isEmpty {
                let summary = activePreset.targets.map { t -> String in
                    let name = appState.zoneByHref[t.zoneHref].map { appState.lightDisplayName(for: $0) } ?? t.zoneHref
                    let val = t.kind == .dimmed ? (t.level == 0 ? "Off" : "\(t.level)%") : (t.switchedOn ? "On" : "Off")
                    return "\(name) \(val)"
                }.joined(separator: " · ")

                Text(summary)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(Color.amberAccent.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.amberAccent.opacity(0.24), lineWidth: 0.9)
                .allowsHitTesting(false)
        )
        .onHover { hovering in
            appState.hoveredPresetPreviewTargets = hovering ? activePreset?.targets : nil
        }
    }
}
