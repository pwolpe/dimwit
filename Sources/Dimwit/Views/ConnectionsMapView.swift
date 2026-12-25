import SwiftUI

enum ConnectionsFilter: String, CaseIterable, Identifiable {
    case all = "All Controls"
    case linkedOnly = "Linked Only"

    var id: String { rawValue }
}

/// Room-First Blast Radius & Links Explorer:
/// Replaces hairball node-and-cable spaghetti with instant room-level clarity:
/// Pick any keypad, button, or Linked Button on the left → immediately see its 1-line summary,
/// mini floor plan heat map, expandable Affected Room Cards, and Untouched Rooms strip on the right.
struct ConnectionsMapView: View {
    @Environment(AppState.self) private var appState

    @State private var filter: ConnectionsFilter = .all
    @State private var expandedRoomIds: Set<String> = []
    @State private var showUntouchedDetails: Bool = false

    private enum ActiveTarget {
        case behavior(LightingBehavior)
        case button(keypad: LutronKeypadDevice, button: LutronButton, slot: PresetSlot)
        case keypadOverview(keypad: LutronKeypadDevice, mirrorGroup: KeypadMirrorGroup?)
    }

    var body: some View {
        let leftItems = buildLeftColumnItems()
        let linkedBehaviors = appState.userStore.behaviors.filter { appState.linkedButtons(for: $0.id).count >= 2 }
        let activeTarget = resolveActiveTarget(leftItems: leftItems, linkedBehaviors: linkedBehaviors)
        let hasAPIKey = !GeminiCopilotService.loadAPIKey().isEmpty

        VStack(spacing: 0) {
            // Top bar
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    ForEach(ConnectionsFilter.allCases) { f in
                        Button {
                            filter = f
                        } label: {
                            Text(f.rawValue)
                                .font(.caption.weight(filter == f ? .semibold : .regular))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(filter == f ? Color.accentColor : Color.white.opacity(0.06), in: Capsule())
                                .foregroundStyle(filter == f ? Color.white : Color.primary.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                if hasAPIKey {
                    Button {
                        Task { await appState.generateAISceneSummaries(force: true) }
                    } label: {
                        HStack(spacing: 5) {
                            if appState.isGeneratingSceneSummaries {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "sparkles")
                                    .font(.caption2)
                            }
                            Text(appState.isGeneratingSceneSummaries ? "Summarizing…" : "AI Summaries")
                                .font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.purple.opacity(0.16), in: Capsule())
                        .overlay(Capsule().stroke(Color.purple.opacity(0.4), lineWidth: 0.9))
                        .foregroundStyle(.purple)
                    }
                    .buttonStyle(.plain)
                    .disabled(appState.isGeneratingSceneSummaries)
                    .help("Generate crisp 1-line plain-English summaries for every multi-light scene using Gemini")
                }

                Button {
                    appState.exportPrintableCheatSheet()
                } label: {
                    Label("Cheat Sheet", systemImage: "printer")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.06), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.9))
                }
                .buttonStyle(.plain)
                .help("Open a printable HTML cheat sheet of every keypad & button")

                HStack(spacing: 12) {
                    Label("Turning On", systemImage: "sun.max.fill")
                        .foregroundStyle(.amberAccent)
                    Label("Turning Off", systemImage: "moon.fill")
                        .foregroundStyle(.cyan)
                    Label("Linked", systemImage: "infinity")
                        .foregroundStyle(.purple)
                }
                .font(.caption2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(red: 0.10, green: 0.11, blue: 0.135))

            Divider()

            // Clean 2-Pane Split: Left Controls & Links | Right Room-First Blast Radius Stage
            HStack(spacing: 0) {
                // LEFT PANE: Keypads & Linked Buttons
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !linkedBehaviors.isEmpty {
                            VStack(alignment: .leading, spacing: 7) {
                                sectionLabel("LINKED BUTTONS", detail: "\(linkedBehaviors.count)")
                                ForEach(linkedBehaviors) { beh in
                                    linkedBehaviorRow(beh)
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            sectionLabel("KEYPADS", detail: "\(leftItems.count)")
                            if leftItems.isEmpty {
                                emptyCard("No linked keypads yet. Select any keypad and click **Link…** to keep two keypads in sync.")
                            } else {
                                ForEach(leftItems) { item in
                                    keypadListCard(item)
                                }
                            }
                        }
                    }
                    .padding(14)
                }
                .frame(width: 274)
                .background(Color(red: 0.095, green: 0.105, blue: 0.128))

                Divider()

                // RIGHT STAGE: Room-First Blast Radius Explorer
                ScrollView {
                    if let target = activeTarget {
                        rightStageView(for: target)
                            .padding(20)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "square.grid.2x2")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                            Text("Select a keypad or button on the left")
                                .font(.headline)
                            Text("See which rooms are affected, which stay untouched, and drill into any room on demand.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 360)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(red: 0.082, green: 0.092, blue: 0.112))
            }
        }
        .task {
            if !GeminiCopilotService.loadAPIKey().isEmpty {
                await appState.generateAISceneSummaries(force: false)
            }
        }
    }

    // MARK: - Data Assembly

    private struct LeftKeypadItem: Identifiable {
        let id: String
        let mirrorGroup: KeypadMirrorGroup?
        let keypads: [LutronKeypadDevice]
        var leadKeypad: LutronKeypadDevice { keypads[0] }
    }

    private func buildLeftColumnItems() -> [LeftKeypadItem] {
        var items: [LeftKeypadItem] = []
        var groupedHrefs = Set<String>()

        for group in appState.userStore.mirrorGroups {
            let members = group.keypadHrefs.compactMap { appState.keypadByHref[$0] }
            guard !members.isEmpty else { continue }
            for m in members { groupedHrefs.insert(m.href) }
            items.append(LeftKeypadItem(id: "mirror::\(group.id.uuidString)", mirrorGroup: group, keypads: members))
        }

        for kp in appState.primaryKeypads where !groupedHrefs.contains(kp.href) {
            if filter == .linkedOnly {
                let hasAnyShared = kp.buttons.contains { appState.pointer(for: $0.href, slot: .primary) != nil }
                if !hasAnyShared { continue }
            }
            items.append(LeftKeypadItem(id: "kp::\(kp.href)", mirrorGroup: nil, keypads: [kp]))
        }
        return items
    }

    private func resolveActiveTarget(leftItems: [LeftKeypadItem], linkedBehaviors: [LightingBehavior]) -> ActiveTarget? {
        switch appState.selection {
        case .behavior(let bid):
            if let beh = appState.behaviorById[bid] {
                return .behavior(beh)
            }
        case .keypad(let kh):
            if let kp = appState.keypadByHref[kh] {
                if let btnHref = appState.selectedButtonHref,
                   let btn = kp.programmedButtons.first(where: { $0.href == btnHref }) {
                    return .button(keypad: kp, button: btn, slot: appState.selectedSlot)
                }
                return .keypadOverview(keypad: kp, mirrorGroup: appState.mirrorGroup(for: kh))
            }
        default:
            break
        }
        // Smart default: show first button of first linked keypad, or first Linked Button, so the view is immediately informative
        if let firstItem = leftItems.first, let firstBtn = firstItem.leadKeypad.programmedButtons.first {
            return .button(keypad: firstItem.leadKeypad, button: firstBtn, slot: .primary)
        }
        if let firstBeh = linkedBehaviors.first {
            return .behavior(firstBeh)
        }
        return nil
    }

    private func assignments(for target: ActiveTarget) -> [PresetAssignment] {
        switch target {
        case .behavior(let beh):
            return beh.targets.map { t in
                PresetAssignment(
                    href: "",
                    presetHref: "",
                    zoneHref: t.zoneHref,
                    kind: t.kind,
                    level: t.level,
                    switchedOn: t.switchedOn,
                    fadeTime: t.fadeTime,
                    delayTime: t.delayTime
                )
            }
        case .button(_, let btn, let slot):
            guard let pHref = appState.presetHref(for: btn, slot: slot) else { return [] }
            return appState.assignmentsByPreset[pHref] ?? []
        case .keypadOverview:
            return []
        }
    }

    private func roomImpacts(for assigns: [PresetAssignment]) -> (affected: [BlastRadiusRoomImpact], untouched: [DimwitRoom]) {
        var byRoom: [String: [(zone: LutronZone, valueText: String, numericLevel: Int, isOn: Bool)]] = [:]
        var seenZones = Set<String>()

        for a in assigns {
            guard let z = appState.zoneByHref[a.zoneHref] else { continue }
            let primaryHref = appState.primaryZoneHref(for: z.href)
            guard seenZones.insert(primaryHref).inserted else { continue }
            let displayZone = appState.zoneByHref[primaryHref] ?? z
            let rid = appState.roomId(for: displayZone)
            let isOn = a.kind == .dimmed ? ((a.level ?? 0) > 0) : (a.switchedOn ?? false)
            let numeric = a.kind == .dimmed ? (a.level ?? 0) : ((a.switchedOn ?? false) ? 100 : 0)
            byRoom[rid, default: []].append((displayZone, a.summaryValue, numeric, isOn))
        }

        let affected: [BlastRadiusRoomImpact] = byRoom.map { (rid, list) in
            let rName = appState.room(byId: rid)?.name ?? list.first?.zone.areaName ?? rid
            let sortedEntries = list.sorted { a, b in
                if a.isOn != b.isOn { return a.isOn && !b.isOn }
                return appState.lightDisplayName(for: a.zone).localizedCaseInsensitiveCompare(appState.lightDisplayName(for: b.zone)) == .orderedAscending
            }
            return BlastRadiusRoomImpact(id: rid, roomName: rName, entries: sortedEntries)
        }.sorted { a, b in
            if a.anyOn != b.anyOn { return a.anyOn && !b.anyOn }
            if a.entries.count != b.entries.count { return a.entries.count > b.entries.count }
            return a.roomName.localizedCaseInsensitiveCompare(b.roomName) == .orderedAscending
        }

        let affectedIds = Set(affected.map(\.id))
        let untouched = appState.allRooms.filter { room in
            guard !affectedIds.contains(room.id) else { return false }
            return appState.displayZones.contains { appState.roomId(for: $0) == room.id }
        }
        return (affected, untouched)
    }

    private func roomCount(for btn: LutronButton) -> Int {
        guard let pHref = btn.primaryPresetHref, let list = appState.assignmentsByPreset[pHref] else { return 0 }
        return Set(list.compactMap { appState.zoneByHref[$0.zoneHref] }.map { appState.roomId(for: $0) }).count
    }

    // MARK: - Left Column Components

    private func sectionLabel(_ title: String, detail: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.0)
                .foregroundStyle(.secondary)
            Spacer()
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private func emptyCard(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
    }

    private func linkedBehaviorRow(_ beh: LightingBehavior) -> some View {
        let links = appState.linkedButtons(for: beh.id)
        let isSelected = appState.selection == .behavior(beh.id)
        let roomCnt = Set(beh.targets.compactMap { appState.zoneByHref[$0.zoneHref] }.map { appState.roomId(for: $0) }).count

        return Button {
            appState.selection = .behavior(beh.id)
            expandedRoomIds = []
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "infinity")
                    .font(.caption.bold())
                    .foregroundStyle(beh.swiftColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(beh.name)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("\(links.count) buttons → \(roomCnt) room\(roomCnt == 1 ? "" : "s")")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isSelected ? beh.swiftColor.opacity(0.18) : Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(isSelected ? beh.swiftColor : beh.swiftColor.opacity(0.35), lineWidth: isSelected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }

    private func keypadListCard(_ item: LeftKeypadItem) -> some View {
        let isTwin = item.mirrorGroup != nil
        let accent: Color = item.mirrorGroup?.swiftColor ?? .cyan
        let isCardSelected: Bool = {
            if case .keypad(let sel) = appState.selection, appState.selectedButtonHref == nil {
                return item.keypads.contains { $0.href == sel }
            }
            return false
        }()

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: isTwin ? "infinity" : "rectangle.grid.1x2.fill")
                    .font(.caption.bold())
                    .foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.mirrorGroup?.name ?? appState.displayName(for: item.leadKeypad))
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    if isTwin {
                        Text(item.keypads.map { appState.displayName(for: $0) }.joined(separator: " ⇄ "))
                            .font(.caption2)
                            .foregroundStyle(.cyan.opacity(0.9))
                            .lineLimit(1)
                    } else {
                        Text(appState.roomName(for: item.leadKeypad))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .contentShape(Rectangle())
            .onTapGesture {
                appState.selection = .keypad(item.leadKeypad.href)
                appState.selectedButtonHref = nil
                expandedRoomIds = []
            }

            VStack(spacing: 4) {
                ForEach(item.leadKeypad.programmedButtons) { btn in
                    let isSelectedBtn: Bool = {
                        if case .keypad(let sel) = appState.selection,
                           item.keypads.contains(where: { $0.href == sel }),
                           appState.selectedButtonHref == btn.href {
                            return true
                        }
                        return false
                    }()
                    let rCnt = roomCount(for: btn)
                    let beh = appState.pointer(for: btn.href, slot: .primary).flatMap { appState.behaviorById[$0.behaviorId] }

                    Button {
                        appState.selection = .keypad(item.leadKeypad.href)
                        appState.selectedButtonHref = btn.href
                        appState.selectedSlot = .primary
                        expandedRoomIds = []
                    } label: {
                        HStack(spacing: 6) {
                            Text("#\(btn.buttonNumber)")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Text(btn.displayLabel)
                                .font(.caption.weight(isSelectedBtn ? .semibold : .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if btn.isToggle {
                                Image(systemName: "arrow.2.squarepath")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(.orange)
                                    .help("Toggle button (requires Lutron Designer to convert to Scene)")
                            }
                            Spacer()
                            if let beh {
                                Circle()
                                    .fill(beh.swiftColor)
                                    .frame(width: 6.5, height: 6.5)
                            }
                            if rCnt > 0 {
                                Text("\(rCnt)r")
                                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(isSelectedBtn ? .cyan : .secondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color.white.opacity(isSelectedBtn ? 0.14 : 0.06), in: Capsule())
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5.5)
                        .background(isSelectedBtn ? Color.cyan.opacity(0.20) : Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(isSelectedBtn ? Color.cyan : Color.clear, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
        .background(isTwin ? Color.cyan.opacity(0.06) : Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 11))
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(isCardSelected ? accent : (isTwin ? accent.opacity(0.45) : Color.white.opacity(0.09)), lineWidth: isCardSelected ? 1.5 : 1)
        )
    }

    // MARK: - Right Stage: Room-First Blast Radius View

    @ViewBuilder
    private func rightStageView(for target: ActiveTarget) -> some View {
        switch target {
        case .keypadOverview(let kp, let mirrorGroup):
            keypadOverviewStage(keypad: kp, mirrorGroup: mirrorGroup)
        case .behavior, .button:
            let assigns = assignments(for: target)
            let (affectedRooms, untouchedRooms) = roomImpacts(for: assigns)
            let summaryText = appState.sceneSummary(for: assigns)
            let isAISummarized = appState.hasCachedAISummary(for: assigns)

            VStack(alignment: .leading, spacing: 16) {
                // 1. Header + Plain-English Summary
                targetHeaderCard(target: target, assigns: assigns, affectedRoomCount: affectedRooms.count, summaryText: summaryText, isAI: isAISummarized)

                // 2. Interactive Mini Blast-Radius Floor Plan Heat Map
                if !appState.apartment.rooms.isEmpty {
                    BlastRadiusMiniPlanView(
                        affectedRooms: affectedRooms,
                        expandedRoomIds: expandedRoomIds,
                        onSelectRoom: { rid in
                            withAnimation(.easeInOut(duration: 0.18)) {
                                if expandedRoomIds.contains(rid) {
                                    expandedRoomIds.remove(rid)
                                } else {
                                    expandedRoomIds.insert(rid)
                                }
                            }
                        }
                    )
                }

                // 3. Affected Rooms (Clean expandable Room Cards — drill down on demand!)
                if affectedRooms.isEmpty {
                    emptyCard("No lights are assigned to this button yet. Select it in the Inspector on the right to add lights.")
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("AFFECTED ROOMS (\(affectedRooms.count))")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .tracking(1.0)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(expandedRoomIds.count == affectedRooms.count ? "Collapse All" : "Expand All") {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    if expandedRoomIds.count == affectedRooms.count {
                                        expandedRoomIds.removeAll()
                                    } else {
                                        expandedRoomIds = Set(affectedRooms.map(\.id))
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.cyan)
                        }

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 10, alignment: .top)], spacing: 10) {
                            ForEach(affectedRooms) { impact in
                                roomImpactCard(impact)
                            }
                        }
                    }
                }

                // 4. Untouched Rooms Quiet Strip (instantly shows what stays safe!)
                if !untouchedRooms.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                showUntouchedDetails.toggle()
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "checkmark.shield.fill")
                                    .font(.caption)
                                    .foregroundStyle(.green.opacity(0.8))
                                Text("Untouched (\(untouchedRooms.count) room\(untouchedRooms.count == 1 ? "" : "s"))")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text("·")
                                    .foregroundStyle(.tertiary)
                                Text(untouchedRooms.map(\.name).joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(showUntouchedDetails ? nil : 1)
                                Spacer(minLength: 4)
                                Image(systemName: showUntouchedDetails ? "chevron.up" : "chevron.down")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.07), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func targetHeaderCard(
        target: ActiveTarget,
        assigns: [PresetAssignment],
        affectedRoomCount: Int,
        summaryText: String,
        isAI: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    switch target {
                    case .behavior(let beh):
                        let links = appState.linkedButtons(for: beh.id)
                        HStack(spacing: 8) {
                            Circle().fill(beh.swiftColor).frame(width: 10, height: 10)
                            Text(beh.name)
                                .font(.title3.bold())
                                .lineLimit(1)
                        }
                        HStack(spacing: 6) {
                            Label("Linked Button · \(links.count) synced", systemImage: "infinity")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(beh.swiftColor.opacity(0.18), in: Capsule())
                                .foregroundStyle(beh.swiftColor)
                                .fixedSize()
                        }
                        let syncedNames = links.map { item -> String in
                            let ov = item.pointer.hasOverrides ? " (+\(item.pointer.overrideCount))" : ""
                            return "\(appState.roomName(for: item.keypad)) · \(item.button.displayLabel)\(ov)"
                        }.joined(separator: "  ∞  ")
                        Text(syncedNames)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .button(let kp, let btn, _):
                        let mg = appState.mirrorGroup(for: kp.href)
                        let ptr = appState.pointer(for: btn.href, slot: .primary)
                        let beh = ptr.flatMap { appState.behaviorById[$0.behaviorId] }
                        Text("\(mg?.name ?? appState.displayName(for: kp)) · \(btn.displayLabel)")
                            .font(.title3.bold())
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            Text("\(affectedRoomCount) room\(affectedRoomCount == 1 ? "" : "s") · \(assigns.count) light\(assigns.count == 1 ? "" : "s")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize()

                            if mg != nil {
                                Label("Linked Keypad", systemImage: "infinity")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2.5)
                                    .background(Color.cyan.opacity(0.16), in: Capsule())
                                    .foregroundStyle(.cyan)
                                    .fixedSize()
                            }
                            if let beh {
                                let ovSuffix = (ptr?.hasOverrides ?? false) ? " +\(ptr!.overrideCount)" : ""
                                Label("\(beh.name)\(ovSuffix)", systemImage: "infinity")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2.5)
                                    .background(beh.swiftColor.opacity(0.18), in: Capsule())
                                    .foregroundStyle(beh.swiftColor)
                                    .fixedSize()
                            }
                        }

                        if let ptr, ptr.hasOverrides, let beh {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.triangle.branch")
                                    .font(.caption2)
                                    .foregroundStyle(.amberAccent)
                                Text("Inherits '\(beh.name)' · \(appState.overrideSummary(for: ptr))")
                                    .font(.caption2)
                                    .foregroundStyle(.amberAccent)
                                    .lineLimit(1)
                            }
                        }
                    case .keypadOverview:
                        EmptyView()
                    }
                }

                Spacer(minLength: 8)

                if case .button(_, let btn, _) = target {
                    Button {
                        appState.pressButtonLive(btn.href)
                    } label: {
                        Label("Press Live", systemImage: "play.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                    .controlSize(.small)
                    .fixedSize()
                }
            }

            // Crisp 1-line plain-English summary
            HStack(spacing: 7) {
                Image(systemName: isAI ? "sparkles" : "text.alignleft")
                    .font(.caption)
                    .foregroundStyle(isAI ? .purple : .secondary)
                Text(summaryText)
                    .font(.callout)
                    .foregroundStyle(.primary.opacity(0.92))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
        }
        .padding(14)
        .background(Color(red: 0.115, green: 0.125, blue: 0.152), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }

    private func roomImpactCard(_ impact: BlastRadiusRoomImpact) -> some View {
        let isExpanded = expandedRoomIds.contains(impact.id)
        let accent: Color = impact.anyOn ? .amberAccent : .cyan
        let barFraction: Double = impact.anyOn ? Double(impact.avgLitPercent) / 100.0 : 0.0

        return VStack(alignment: .leading, spacing: 8) {
            // Card Header (click anywhere to drill down!)
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    if isExpanded {
                        expandedRoomIds.remove(impact.id)
                    } else {
                        expandedRoomIds.insert(impact.id)
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(impact.anyOn ? Color.amberAccent : Color.cyan.opacity(0.65))
                            .frame(width: 8, height: 8)
                            .shadow(color: impact.anyOn ? Color.amberAccent.opacity(0.7) : .clear, radius: 3)
                        Text(impact.roomName)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer()
                        Text(impact.badgeText)
                            .font(.caption2.bold().monospacedDigit())
                            .foregroundStyle(accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.15), in: Capsule())
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }

                    HStack(spacing: 8) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.08))
                                if impact.anyOn {
                                    Capsule()
                                        .fill(Color.amberAccent.opacity(0.85))
                                        .frame(width: max(6, geo.size.width * barFraction))
                                }
                            }
                        }
                        .frame(height: 5)

                        Text("\(impact.entries.count) light\(impact.entries.count == 1 ? "" : "s")")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Expanded Light Drill-Down
            if isExpanded {
                Divider().opacity(0.45)
                VStack(spacing: 5) {
                    ForEach(impact.entries, id: \.zone.href) { item in
                        let primaryHref = appState.primaryZoneHref(for: item.zone.href)
                        let hw = appState.combinedHardwiredControls(for: item.zone.href)
                        let isLinked = appState.linkedLightGroup(for: item.zone.href) != nil

                        Button {
                            appState.selection = .zone(primaryHref)
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(item.isOn ? Color.amberAccent : Color.white.opacity(0.20))
                                    .frame(width: 6.5, height: 6.5)
                                if isLinked {
                                    Image(systemName: "infinity")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(.amberAccent)
                                }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(appState.lightDisplayName(for: item.zone))
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if let firstHw = hw.first {
                                        Text("⚡ \(appState.displayName(for: firstHw))")
                                            .font(.system(size: 9))
                                            .foregroundStyle(.green.opacity(0.85))
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Text(item.valueText)
                                    .font(.caption.bold().monospacedDigit())
                                    .foregroundStyle(item.isOn ? Color.amberAccent : Color.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(11)
        .background(Color(red: 0.115, green: 0.125, blue: 0.15), in: RoundedRectangle(cornerRadius: 11))
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(isExpanded ? accent.opacity(0.65) : accent.opacity(0.24), lineWidth: isExpanded ? 1.3 : 1)
        )
    }

    /// Clean side-by-side Button Comparison Matrix when a Keypad itself is selected!
    private func keypadOverviewStage(keypad: LutronKeypadDevice, mirrorGroup: KeypadMirrorGroup?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Image(systemName: mirrorGroup != nil ? "infinity" : "rectangle.grid.1x2.fill")
                        .foregroundStyle(.cyan)
                    Text(mirrorGroup?.name ?? appState.displayName(for: keypad))
                        .font(.title3.bold())
                }
                Text("Click any button below to inspect its room-by-room blast radius.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 8) {
                ForEach(keypad.programmedButtons) { btn in
                    let assigns = btn.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
                    let (affected, _) = roomImpacts(for: assigns)
                    let summary = appState.sceneSummary(for: assigns)
                    let isAI = appState.hasCachedAISummary(for: assigns)

                    Button {
                        appState.selection = .keypad(keypad.href)
                        appState.selectedButtonHref = btn.href
                        appState.selectedSlot = .primary
                        expandedRoomIds = []
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 8) {
                                Text("#\(btn.buttonNumber)")
                                    .font(.caption2.bold().monospaced())
                                    .foregroundStyle(.secondary)
                                Text(btn.displayLabel)
                                    .font(.callout.bold())
                                    .foregroundStyle(.primary)
                                Spacer()
                                Button {
                                    appState.pressButtonLive(btn.href)
                                } label: {
                                    Label("Press", systemImage: "play.fill")
                                        .font(.caption2.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }

                            HStack(spacing: 5) {
                                if isAI {
                                    Image(systemName: "sparkles")
                                        .font(.caption2)
                                        .foregroundStyle(.purple)
                                }
                                Text(summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }

                            if !affected.isEmpty {
                                HStack(spacing: 5) {
                                    ForEach(affected.prefix(5)) { room in
                                        let col: Color = room.anyOn ? .amberAccent : .cyan
                                        Text("\(room.roomName) · \(room.badgeText)")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(col)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(col.opacity(0.14), in: Capsule())
                                    }
                                    if affected.count > 5 {
                                        Text("+\(affected.count - 5) more")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(red: 0.115, green: 0.125, blue: 0.15), in: RoundedRectangle(cornerRadius: 11))
                        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.09), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Room Impact Model & Interactive Mini Blast-Radius Floor Plan Heat Map

fileprivate struct BlastRadiusRoomImpact: Identifiable {
    let id: String // DimwitRoom.id
    let roomName: String
    let entries: [(zone: LutronZone, valueText: String, numericLevel: Int, isOn: Bool)]

    var litCount: Int { entries.filter(\.isOn).count }
    var offCount: Int { entries.count - litCount }
    var anyOn: Bool { litCount > 0 }

    var avgLitPercent: Int {
        let lit = entries.filter(\.isOn)
        guard !lit.isEmpty else { return 0 }
        let sum = lit.map(\.numericLevel).reduce(0, +)
        return Int((Double(sum) / Double(lit.count)).rounded())
    }

    var badgeText: String {
        if !anyOn { return "All Off" }
        let litLevels = entries.filter(\.isOn).map(\.numericLevel)
        let lo = litLevels.min() ?? 0
        let hi = litLevels.max() ?? 100
        if offCount == 0 {
            return lo == hi ? "\(hi)%" : "\(lo)%–\(hi)%"
        }
        return "Avg \(avgLitPercent)% · \(offCount) off"
    }
}

private struct BlastRadiusMiniPlanView: View {
    @Environment(AppState.self) private var appState
    let affectedRooms: [BlastRadiusRoomImpact]
    let expandedRoomIds: Set<String>
    let onSelectRoom: (String) -> Void

    var body: some View {
        let impactByRoomId = Dictionary(uniqueKeysWithValues: affectedRooms.map { ($0.id, $0) })

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("SPATIAL BLAST RADIUS")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(1.0)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Click any glowing room to expand its lights below")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }

            GeometryReader { geo in
                let transform = PlanTransform(
                    bounds: appState.apartment.bounds,
                    viewport: geo.size,
                    zoom: 1.0,
                    pan: .zero
                )

                Canvas { ctx, _ in
                    // 1. Rooms tinted by scene blast radius
                    for room in appState.apartment.rooms {
                        let pts = room.cgPolygon.map { transform.toScreen($0) }
                        guard pts.count >= 3 else { continue }
                        var path = Path()
                        path.move(to: pts[0])
                        for pt in pts.dropFirst() { path.addLine(to: pt) }
                        path.closeSubpath()

                        let linkedIds = appState.userStore.floorPlanRoomLinks[room.id] ?? []
                        let matchedImpacts = linkedIds.compactMap { impactByRoomId[$0] }
                        let isSelected = linkedIds.contains { expandedRoomIds.contains($0) }

                        if room.category == "core" {
                            ctx.fill(path, with: .color(Color(red: 0.06, green: 0.068, blue: 0.085)))
                            continue
                        }

                        if !matchedImpacts.isEmpty {
                            let litImpacts = matchedImpacts.filter { $0.anyOn }
                            let anyOn = !litImpacts.isEmpty
                            let avgLit: Int = litImpacts.isEmpty ? 0 : (litImpacts.map { $0.avgLitPercent }.reduce(0, +) / litImpacts.count)
                            if anyOn {
                                let alpha = 0.14 + (Double(avgLit) / 100.0) * 0.28
                                ctx.fill(path, with: .color(Color.amberAccent.opacity(alpha)))
                                let borderCol: Color = isSelected ? Color.white : Color.amberAccent.opacity(0.85)
                                ctx.stroke(path, with: .color(borderCol), lineWidth: isSelected ? 2.0 : 1.3)
                            } else {
                                ctx.fill(path, with: .color(Color.cyan.opacity(0.14)))
                                let borderCol: Color = isSelected ? Color.white : Color.cyan.opacity(0.65)
                                ctx.stroke(path, with: .color(borderCol), style: StrokeStyle(lineWidth: isSelected ? 2.0 : 1.2, dash: [4, 3]))
                            }

                            // Crisp room target label centered inside rooms wide enough to fit cleanly (no overlapping hallway numbers!)
                            let bounds = path.boundingRect
                            if bounds.width >= 30 && bounds.height >= 18 {
                                let pt = transform.toScreen(room.labelPoint)
                                let labelStr = anyOn ? "\(avgLit)%" : "OFF"
                                let labelColor: Color = anyOn ? .amberAccent : .cyan
                                let resolved = ctx.resolve(
                                    Text(labelStr)
                                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(labelColor)
                                )
                                ctx.draw(resolved, at: pt, anchor: .center)
                            }
                        } else {
                            ctx.fill(path, with: .color(Color(red: 0.105, green: 0.115, blue: 0.140).opacity(0.75)))
                            ctx.stroke(path, with: .color(Color.white.opacity(0.06)), lineWidth: 0.5)
                        }
                    }

                    // 2. Crisp architectural walls
                    for wall in appState.apartment.walls {
                        let wr = transform.toScreenRect(wall.rect)
                        ctx.fill(Path(wr), with: .color(Color.white.opacity(wall.kind == "exterior" ? 0.34 : 0.20)))
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { loc in
                    let planPt = transform.toPlan(loc)
                    if let fpRoom = appState.floorPlanRoom(containingPlanPoint: planPt),
                       let linkedIds = appState.userStore.floorPlanRoomLinks[fpRoom.id],
                       let hitId = linkedIds.first(where: { impactByRoomId[$0] != nil }) {
                        onSelectRoom(hitId)
                    }
                }
            }
            .frame(height: 210)
            .background(Color(red: 0.072, green: 0.082, blue: 0.102), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
        .padding(12)
        .background(Color(red: 0.11, green: 0.12, blue: 0.145), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
}
