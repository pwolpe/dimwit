import SwiftUI

private struct NodeAnchorKey: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

enum ConnectionsFilter: String, CaseIterable, Identifiable {
    case all = "Everything"
    case linkedOnly = "Linked Only"

    var id: String { rawValue }
}

/// Interactive, Mermaid-inspired live architecture graph showing how Mirrored Keypads,
/// Individual Buttons, Shared Scenes, and Lights flow together across your home.
struct ConnectionsMapView: View {
    @Environment(AppState.self) private var appState

    @State private var filter: ConnectionsFilter = .all
    @State private var hoveredNodeId: String?

    var body: some View {
        let groupedItems = buildLeftColumnItems()
        let scenes = appState.userStore.behaviors.filter { appState.linkedButtons(for: $0.id).count >= 2 }
        let visibleZones = buildVisibleZones(scenes: scenes, leftItems: groupedItems)

        VStack(spacing: 0) {
            // Top filter & legend bar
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

                HStack(spacing: 14) {
                    Label("Hardwired", systemImage: "bolt.fill")
                        .foregroundStyle(.green)
                    Label("Linked Keypads", systemImage: "infinity")
                        .foregroundStyle(.cyan)
                    Label("Linked Buttons", systemImage: "infinity")
                        .foregroundStyle(.purple)
                    Label("Linked Lights", systemImage: "infinity")
                        .foregroundStyle(.amberAccent)
                }
                .font(.caption2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(red: 0.10, green: 0.11, blue: 0.135))

            Divider()

            // Main scrollable 3-column interactive node graph with live Bezier spline wires
            ScrollView([.vertical]) {
                HStack(alignment: .top, spacing: 56) {
                    // COLUMN 1: Keypads & Linked Keypads
                    VStack(alignment: .leading, spacing: 12) {
                        columnHeader("KEYPADS", subtitle: "\(appState.userStore.mirrorGroups.count) linked group\(appState.userStore.mirrorGroups.count == 1 ? "" : "s")")

                        if groupedItems.isEmpty {
                            emptyHint("No linked keypads or buttons yet. Select any keypad and click **Link…**, or select a button and click **Link Button…**.")
                        } else {
                            ForEach(groupedItems) { item in
                                leftColumnCard(item)
                            }
                        }
                    }
                    .frame(width: 245)

                    // COLUMN 2: Linked Buttons
                    VStack(alignment: .leading, spacing: 12) {
                        columnHeader("LINKED BUTTONS", subtitle: "\(scenes.count) group\(scenes.count == 1 ? "" : "s")")

                        if scenes.isEmpty {
                            emptyHint("Select any button on a keypad and choose **Link Button…** so buttons in different rooms stay in sync.")
                        } else {
                            ForEach(scenes) { scene in
                                sceneNodeCard(scene)
                            }
                        }
                    }
                    .frame(width: 195)

                    // COLUMN 3: Lights
                    VStack(alignment: .leading, spacing: 10) {
                        columnHeader("LIGHTS", subtitle: "\(visibleZones.count) shown")

                        let byRoomId = Dictionary(grouping: visibleZones, by: { appState.roomId(for: $0) })
                        let sortedIds = byRoomId.keys.sorted { a, b in
                            let na = appState.room(byId: a)?.name ?? a
                            let nb = appState.room(byId: b)?.name ?? b
                            return na.localizedCaseInsensitiveCompare(nb) == .orderedAscending
                        }
                        ForEach(sortedIds, id: \.self) { rid in
                            let rName = appState.room(byId: rid)?.name ?? (byRoomId[rid]?.first?.areaName ?? rid)
                            VStack(alignment: .leading, spacing: 5) {
                                EditableRoomSectionHeader(roomId: rid, roomName: rName)
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 4)

                                ForEach(byRoomId[rid] ?? []) { zone in
                                    lightNodeCard(zone)
                                }
                            }
                        }
                    }
                    .frame(width: 210)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .center)
                .backgroundPreferenceValue(NodeAnchorKey.self) { anchors in
                    GeometryReader { geo in
                        Canvas { ctx, _ in
                            drawGraphWires(
                                in: &ctx,
                                geo: geo,
                                anchors: anchors,
                                leftItems: groupedItems,
                                scenes: scenes
                            )
                        }
                    }
                }
            }
            .background(Color(red: 0.085, green: 0.095, blue: 0.115))
        }
    }

    // MARK: - Data Assembly

    private struct LeftGraphItem: Identifiable {
        let id: String
        let mirrorGroup: KeypadMirrorGroup?
        let keypads: [LutronKeypadDevice]

        var leadKeypad: LutronKeypadDevice { keypads[0] }
    }

    private func buildLeftColumnItems() -> [LeftGraphItem] {
        var items: [LeftGraphItem] = []
        var groupedHrefs = Set<String>()

        // 1. Mirrored Keypad Groups first (featured!)
        for group in appState.userStore.mirrorGroups {
            let members = group.keypadHrefs.compactMap { appState.keypadByHref[$0] }
            guard !members.isEmpty else { continue }
            for m in members { groupedHrefs.insert(m.href) }
            items.append(LeftGraphItem(id: "mirror::\(group.id.uuidString)", mirrorGroup: group, keypads: members))
        }

        // 2. Standalone keypads
        for kp in appState.primaryKeypads where !groupedHrefs.contains(kp.href) {
            if filter == .linkedOnly {
                let hasAnyShared = kp.buttons.contains { appState.pointer(for: $0.href, slot: .primary) != nil }
                if !hasAnyShared { continue }
            }
            items.append(LeftGraphItem(id: "kp::\(kp.href)", mirrorGroup: nil, keypads: [kp]))
        }
        return items
    }

    private func buildVisibleZones(scenes: [LightingBehavior], leftItems: [LeftGraphItem]) -> [LutronZone] {
        if filter == .all {
            return appState.displayZones
        }
        var activeZoneHrefs = Set<String>()
        for sc in scenes {
            for t in sc.targets { activeZoneHrefs.insert(appState.primaryZoneHref(for: t.zoneHref)) }
        }
        for grp in appState.userStore.linkedLightGroups {
            if let first = grp.zoneHrefs.first {
                activeZoneHrefs.insert(appState.primaryZoneHref(for: first))
            }
        }
        for item in leftItems {
            for btn in item.leadKeypad.programmedButtons {
                if let pHref = btn.primaryPresetHref {
                    for a in appState.assignmentsByPreset[pHref] ?? [] {
                        activeZoneHrefs.insert(appState.primaryZoneHref(for: a.zoneHref))
                    }
                }
            }
        }
        return appState.displayZones.filter { activeZoneHrefs.contains($0.href) }
    }

    // MARK: - Active Focus Chain (Hover or Selection Spotlight)

    private var activeFocusNode: String? {
        if let hoveredNodeId { return hoveredNodeId }
        switch appState.selection {
        case .none, .area:
            return nil
        case .zone(let zh):
            return "zone::\(appState.primaryZoneHref(for: zh))"
        case .behavior(let id):
            return "scene::\(id.uuidString)"
        case .keypad(let kh):
            if let btnHref = appState.selectedButtonHref {
                if let group = appState.mirrorGroup(for: kh),
                   let btn = appState.buttonByHref[btnHref] {
                    return "mbtn::\(group.id.uuidString)::\(btn.buttonNumber)"
                }
                return "btn::\(btnHref)"
            }
            if let group = appState.mirrorGroup(for: kh) {
                return "mirror::\(group.id.uuidString)"
            }
            return "kp::\(kh)"
        }
    }

    private func buttonAnchorId(item: LeftGraphItem, button: LutronButton) -> String {
        if let group = item.mirrorGroup {
            return "mbtn::\(group.id.uuidString)::\(button.buttonNumber)"
        }
        return "btn::\(button.href)"
    }

    // MARK: - Column Cards

    private func columnHeader(_ title: String, subtitle: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(.secondary)
            Spacer()
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.bottom, 2)
    }

    private func emptyHint(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.07), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
    }

    private func leftColumnCard(_ item: LeftGraphItem) -> some View {
        let isTwin = item.mirrorGroup != nil
        let accent: Color = item.mirrorGroup?.swiftColor ?? .cyan
        let isCardSelected: Bool = {
            if case .keypad(let sel) = appState.selection {
                return item.keypads.contains { $0.href == sel }
            }
            return false
        }()

        return VStack(alignment: .leading, spacing: 8) {
            // Card header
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
                            .lineLimit(2)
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
            }
            .onHover { hoveredNodeId = $0 ? item.id : nil }

            // Button rows inside card
            VStack(spacing: 4) {
                ForEach(item.leadKeypad.programmedButtons) { btn in
                    graphButtonRow(item: item, btn: btn)
                }
            }
        }
        .padding(11)
        .background(
            isTwin ? Color.cyan.opacity(0.07) : Color(red: 0.13, green: 0.145, blue: 0.175),
            in: RoundedRectangle(cornerRadius: 11)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(
                    isCardSelected ? accent : (isTwin ? accent.opacity(0.55) : Color.white.opacity(0.10)),
                    lineWidth: (isCardSelected || isTwin) ? 1.5 : 1
                )
        )
    }

    private func graphButtonRow(item: LeftGraphItem, btn: LutronButton) -> some View {
        let anchorId = buttonAnchorId(item: item, button: btn)
        let ptr = appState.pointer(for: btn.href, slot: .primary)
        let beh = ptr.flatMap { appState.behaviorById[$0.behaviorId] }
        let isSelectedBtn = appState.selectedButtonHref == btn.href
        let isHov = hoveredNodeId == anchorId
        let assignsCount = btn.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0]?.count } ?? 0
        let bgColor: Color = (isSelectedBtn || isHov) ? Color.cyan.opacity(0.18) : Color.white.opacity(0.045)
        let strokeColor: Color = (isSelectedBtn || isHov) ? Color.cyan.opacity(0.8) : (beh?.swiftColor.opacity(0.35) ?? Color.clear)

        return HStack(spacing: 6) {
            Text("#\(btn.buttonNumber)")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)
            Text(btn.displayLabel)
                .font(.caption.weight(.medium))
                .lineLimit(1)
            Spacer()
            if let beh {
                Circle()
                    .fill(beh.swiftColor)
                    .frame(width: 7, height: 7)
            } else if assignsCount > 0 {
                Text("\(assignsCount)")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(bgColor, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(strokeColor, lineWidth: 1))
        .anchorPreference(key: NodeAnchorKey.self, value: .bounds) { [anchorId: $0] }
        .contentShape(Rectangle())
        .onTapGesture {
            appState.selection = .keypad(item.leadKeypad.href)
            appState.selectedButtonHref = btn.href
            appState.selectedSlot = .primary
        }
        .onHover { hoveredNodeId = $0 ? anchorId : nil }
    }

    private func sceneNodeCard(_ scene: LightingBehavior) -> some View {
        let anchorId = "scene::\(scene.id.uuidString)"
        let links = appState.linkedButtons(for: scene.id)
        let isSelected = appState.selection == .behavior(scene.id)
        let isHov = hoveredNodeId == anchorId

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Circle()
                    .fill(scene.swiftColor)
                    .frame(width: 10, height: 10)
                    .shadow(color: scene.swiftColor.opacity(0.8), radius: 4)
                Text(scene.name)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Spacer()
            }
            Text("\(links.count) button\(links.count == 1 ? "" : "s") → \(scene.targets.count) light\(scene.targets.count == 1 ? "" : "s")")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            (isSelected || isHov) ? scene.swiftColor.opacity(0.18) : Color(red: 0.135, green: 0.145, blue: 0.18),
            in: RoundedRectangle(cornerRadius: 11)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(
                    (isSelected || isHov) ? scene.swiftColor : scene.swiftColor.opacity(0.45),
                    lineWidth: (isSelected || isHov) ? 1.8 : 1.1
                )
        )
        .anchorPreference(key: NodeAnchorKey.self, value: .bounds) { [anchorId: $0] }
        .contentShape(Rectangle())
        .onTapGesture {
            appState.selection = .behavior(scene.id)
        }
        .onHover { hoveredNodeId = $0 ? anchorId : nil }
    }

    private func lightNodeCard(_ zone: LutronZone) -> some View {
        let primaryHref = appState.primaryZoneHref(for: zone.href)
        let anchorId = "zone::\(primaryHref)"
        let lvl = appState.zoneLevels[primaryHref] ?? 0
        let linkedGrp = appState.linkedLightGroup(for: zone.href)
        let hardwired = appState.combinedHardwiredControls(for: zone.href)
        let isSelected = appState.selection == .zone(primaryHref)
        let isHov = hoveredNodeId == anchorId

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(lvl > 0 ? Color.amberAccent : Color.white.opacity(0.2))
                    .frame(width: 8, height: 8)
                    .shadow(color: lvl > 0 ? Color.amberAccent.opacity(0.8) : .clear, radius: 4)
                if linkedGrp != nil {
                    Image(systemName: "infinity")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.amberAccent)
                }
                Text(appState.lightDisplayName(for: zone))
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Spacer()
                Text(zone.isSwitched ? (lvl > 0 ? "On" : "Off") : "\(lvl)%")
                    .font(.caption2.bold().monospacedDigit())
                    .foregroundStyle(lvl > 0 ? Color.amberAccent : Color.secondary)
            }

            if let grp = linkedGrp {
                let names = grp.zoneHrefs.compactMap { appState.zoneByHref[$0]?.name }.joined(separator: " + ")
                Text(names)
                    .font(.system(size: 9))
                    .foregroundStyle(.amberAccent.opacity(0.85))
                    .lineLimit(1)
            }

            if !hardwired.isEmpty {
                let hwNames = hardwired.map { appState.displayName(for: $0) }.joined(separator: ", ")
                HStack(spacing: 3) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(.green)
                    Text(hwNames)
                        .font(.system(size: 9))
                        .foregroundStyle(.green.opacity(0.9))
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            (isSelected || isHov) ? Color.amberAccent.opacity(0.18) : Color(red: 0.13, green: 0.14, blue: 0.17),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke((isSelected || isHov) ? Color.amberAccent : (linkedGrp != nil ? Color.amberAccent.opacity(0.32) : Color.white.opacity(0.08)), lineWidth: 1)
        )
        .anchorPreference(key: NodeAnchorKey.self, value: .bounds) { [anchorId: $0] }
        .contentShape(Rectangle())
        .onTapGesture {
            appState.selection = .zone(primaryHref)
        }
        .onHover { hoveredNodeId = $0 ? anchorId : nil }
    }

    // MARK: - Bezier Wire Renderer

    private func drawGraphWires(
        in ctx: inout GraphicsContext,
        geo: GeometryProxy,
        anchors: [String: Anchor<CGRect>],
        leftItems: [LeftGraphItem],
        scenes: [LightingBehavior]
    ) {
        let focus = activeFocusNode

        func rect(_ id: String) -> CGRect? {
            anchors[id].map { geo[$0] }
        }

        // 1. Draw Button -> Shared Scene wires
        for item in leftItems {
            for btn in item.leadKeypad.programmedButtons {
                let bId = buttonAnchorId(item: item, button: btn)
                guard let bRect = rect(bId) else { continue }

                if let ptr = appState.pointer(for: btn.href, slot: .primary),
                   let beh = appState.behaviorById[ptr.behaviorId],
                   let sRect = rect("scene::\(beh.id.uuidString)") {
                    let sId = "scene::\(beh.id.uuidString)"
                    let isFocused = focus == nil
                        || focus == bId
                        || focus == item.id
                        || focus == sId
                        || (focus?.hasPrefix("zone::") == true && beh.targets.contains { "zone::\(appState.primaryZoneHref(for: $0.zoneHref))" == focus })
                    drawBezier(
                        in: &ctx,
                        from: CGPoint(x: bRect.maxX, y: bRect.midY),
                        to: CGPoint(x: sRect.minX, y: sRect.midY),
                        color: beh.swiftColor,
                        highlighted: isFocused,
                        dimmed: focus != nil && !isFocused
                    )
                } else {
                    // Direct Button -> Light wires (drawn cleanly when focused so the graph stays airy!)
                    let isButtonFocused = focus == bId || focus == item.id
                    let pHref = btn.primaryPresetHref
                    let assigns = pHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
                    var drawnZones = Set<String>()
                    for a in assigns {
                        let pZone = appState.primaryZoneHref(for: a.zoneHref)
                        guard drawnZones.insert(pZone).inserted else { continue }
                        let zId = "zone::\(pZone)"
                        let isZoneFocused = focus == zId
                        guard isButtonFocused || isZoneFocused else { continue }
                        guard let zRect = rect(zId) else { continue }
                        drawBezier(
                            in: &ctx,
                            from: CGPoint(x: bRect.maxX, y: bRect.midY),
                            to: CGPoint(x: zRect.minX, y: zRect.midY),
                            color: .amberAccent,
                            highlighted: true,
                            dimmed: false
                        )
                    }
                }
            }
        }

        // 2. Draw Shared Scene -> Light wires
        for scene in scenes {
            let sId = "scene::\(scene.id.uuidString)"
            guard let sRect = rect(sId) else { continue }
            let sceneLinkedFocus: Bool = {
                guard let focus else { return true }
                if focus == sId { return true }
                if focus.hasPrefix("btn::") || focus.hasPrefix("mbtn::") || focus.hasPrefix("mirror::") || focus.hasPrefix("kp::") {
                    // Check if focused item links to this scene
                    for item in leftItems {
                        for btn in item.leadKeypad.programmedButtons {
                            let bId = buttonAnchorId(item: item, button: btn)
                            if (focus == bId || focus == item.id),
                               appState.pointer(for: btn.href, slot: .primary)?.behaviorId == scene.id {
                                return true
                            }
                        }
                    }
                }
                return false
            }()

            var drawnZones = Set<String>()
            for target in scene.targets {
                let pZone = appState.primaryZoneHref(for: target.zoneHref)
                guard drawnZones.insert(pZone).inserted else { continue }
                let zId = "zone::\(pZone)"
                guard let zRect = rect(zId) else { continue }
                let isFocused = sceneLinkedFocus || focus == zId
                drawBezier(
                    in: &ctx,
                    from: CGPoint(x: sRect.maxX, y: sRect.midY),
                    to: CGPoint(x: zRect.minX, y: zRect.midY),
                    color: scene.swiftColor,
                    highlighted: isFocused,
                    dimmed: focus != nil && !isFocused
                )
            }
        }
    }

    private func drawBezier(
        in ctx: inout GraphicsContext,
        from p1: CGPoint,
        to p2: CGPoint,
        color: Color,
        highlighted: Bool,
        dimmed: Bool
    ) {
        let midX = (p1.x + p2.x) * 0.5
        var path = Path()
        path.move(to: p1)
        path.addCurve(
            to: p2,
            control1: CGPoint(x: midX, y: p1.y),
            control2: CGPoint(x: midX, y: p2.y)
        )

        if dimmed {
            ctx.stroke(path, with: .color(color.opacity(0.08)), lineWidth: 1.0)
        } else if highlighted {
            ctx.stroke(path, with: .color(color.opacity(0.24)), lineWidth: 4.5)
            ctx.stroke(path, with: .color(color.opacity(0.88)), lineWidth: 1.7)
        } else {
            ctx.stroke(path, with: .color(color.opacity(0.38)), lineWidth: 1.3)
        }
    }
}
