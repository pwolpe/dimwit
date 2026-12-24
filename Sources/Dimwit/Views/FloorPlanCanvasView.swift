import SwiftUI
import AppKit

/// High-frame-rate interactive 2D architectural floor plan for your home with:
/// - Multi-fixture shared circuits (downlights, monopoints, directional sconces, pendants, linear LED strips)
/// - All wallboxes, keypads, Picos & hidden Maestro dimmers
/// - Hardwired local-load Circuits overlay, Mirrored Keypad bridges, and Violet Shared-Scene arcs
/// - Hover Illustration / Real Photo preview thumbnails
/// - Visual Scene Painting directly on the floor plan
struct FloorPlanCanvasView: View {
    @Environment(AppState.self) private var appState

    @State private var zoom: CGFloat = 1.0
    @State private var pan: CGSize = .zero
    @State private var dragStartPan: CGSize?
    @State private var hoveredZoneHref: String?
    @State private var hoveredKeypadHref: String?
    @State private var placementHoverSnap: BlueprintSnapResult?
    @State private var activeDragSnap: BlueprintSnapResult?
    @State private var showGrid: Bool = true
    @State private var showLabels: Bool = true

    var body: some View {
        @Bindable var state = appState

        GeometryReader { geo in
            let transform = PlanTransform(
                bounds: appState.apartment.bounds,
                viewport: geo.size,
                zoom: zoom,
                pan: pan
            )
            let isLayoutUnlocked = appState.isEditingFloorPlanLayout
                || appState.photoMapperSession != nil
                || appState.placementTarget != nil
            let hoverSummary: HoverXRaySummary? = {
                guard appState.paintingSession == nil, appState.placementTarget == nil, appState.previewButtonHref == nil else { return nil }
                if let zh = hoveredZoneHref {
                    return appState.hoverSummary(forZone: zh)
                }
                if let kh = hoveredKeypadHref {
                    return appState.hoverSummary(forKeypad: kh)
                }
                return nil
            }()
            let previewMap = appState.previewButtonTargets
            let isPreviewingButton = previewMap != nil
            let activeSceneTargets: [String: Int]? = {
                if let pMap = previewMap { return pMap }
                guard hoverSummary == nil, appState.paintingSession == nil else { return nil }
                switch appState.selection {
                case .keypad(let kh):
                    guard let btnHref = appState.selectedButtonHref,
                          let btn = appState.buttonByHref[btnHref],
                          btn.deviceHref == kh,
                          let pHref = appState.presetHref(for: btn, slot: appState.selectedSlot),
                          let assigns = appState.assignmentsByPreset[pHref], !assigns.isEmpty else { return nil }
                    var m: [String: Int] = [:]
                    for a in assigns { m[a.zoneHref] = a.kind == .dimmed ? (a.level ?? 0) : ((a.switchedOn ?? false) ? 100 : 0) }
                    return m
                case .behavior(let bid):
                    guard let beh = appState.behaviorById[bid], !beh.targets.isEmpty else { return nil }
                    var m: [String: Int] = [:]
                    for t in beh.targets { m[t.zoneHref] = t.kind == .dimmed ? t.level : (t.switchedOn ? 100 : 0) }
                    return m
                default:
                    return nil
                }
            }()

            ZStack {
                Color(red: 0.085, green: 0.095, blue: 0.115)
                    .ignoresSafeArea()

                // 1. Hardware-accelerated SwiftUI Canvas for architecture, circuits, links & live Hover X-Ray
                Canvas { ctx, _ in
                    drawGrid(in: &ctx, t: transform)
                    drawRooms(in: &ctx, t: transform, sceneTargets: activeSceneTargets)
                    drawFixtures(in: &ctx, t: transform)
                    drawWalls(in: &ctx, t: transform)
                    if showLabels {
                        drawRoomLabels(in: &ctx, t: transform)
                    }
                    drawSharedCircuitLoops(in: &ctx, t: transform)
                    if appState.showCircuitsOverlay {
                        drawHardwiredCircuits(in: &ctx, t: transform)
                    }
                    drawMirrorBridges(in: &ctx, t: transform)
                    drawLinkedLightBridges(in: &ctx, t: transform)
                    drawSharedSceneArcs(in: &ctx, t: transform)
                    if let xray = hoverSummary {
                        drawHoverXRay(xray, in: &ctx, t: transform)
                    } else if activeSceneTargets == nil {
                        drawSelectionHardwiredWires(in: &ctx, t: transform)
                    }
                    if let snap = activeDragSnap ?? placementHoverSnap {
                        let isPlacingLight: Bool = {
                            if case .fixture = appState.placementTarget { return true }
                            return false
                        }()
                        drawSnapGuides(
                            snap,
                            showGhost: activeDragSnap == nil && (appState.placementTarget != nil || appState.photoMapperSession != nil),
                            isLightGhost: isPlacingLight,
                            in: &ctx,
                            t: transform
                        )
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    let isPlacing = appState.placementTarget != nil
                        || (appState.photoMapperSession?.currentItem?.selectedWallboxId != nil)
                    guard isPlacing else {
                        if placementHoverSnap != nil { placementHoverSnap = nil }
                        return
                    }
                    switch phase {
                    case .active(let loc):
                        let rawPlan = transform.toPlan(loc)
                        let bypass = NSEvent.modifierFlags.contains(.option)
                        if let target = appState.placementTarget {
                            switch target {
                            case .fixture:
                                placementHoverSnap = appState.snapFixturePoint(rawPlan, bypassSnap: bypass)
                            case .keypad(let href):
                                let isSensor = appState.keypadByHref[href]?.isOccupancySensor ?? false
                                let excl = appState.keypadByHref[href].map { Set(appState.wallboxSiblings(for: $0).map(\.href)) } ?? [href]
                                placementHoverSnap = appState.snapWallControlPoint(rawPlan, excludingDeviceHrefs: excl, isSensor: isSensor, bypassSnap: bypass)
                            }
                        } else if appState.photoMapperSession?.currentItem?.selectedWallboxId != nil {
                            placementHoverSnap = appState.snapWallControlPoint(rawPlan, isSensor: false, bypassSnap: bypass)
                        }
                    case .ended:
                        placementHoverSnap = nil
                    }
                }
                .onTapGesture { location in
                    let planPt = transform.toPlan(location)
                    let bypass = NSEvent.modifierFlags.contains(.option)
                    if let pm = appState.photoMapperSession, pm.currentItem?.selectedWallboxId != nil {
                        let snapped = appState.snapWallControlPoint(planPt, isSensor: false, bypassSnap: bypass).point
                        appState.placeCurrentPhotoMapperItem(at: snapped)
                        placementHoverSnap = nil
                    } else if let target = appState.placementTarget {
                        appState.placePin(for: target, at: planPt, bypassSnap: bypass)
                        placementHoverSnap = nil
                    } else if appState.paintingSession != nil {
                        appState.paintingSession?.focusedZoneHref = nil
                    } else if let fpRoom = appState.floorPlanRoom(containingPlanPoint: planPt),
                              let firstRoom = appState.linkedRooms(forFloorPlanRoom: fpRoom.id).first {
                        appState.selection = .area(firstRoom.id)
                        appState.selectedButtonHref = nil
                    } else {
                        appState.selection = .none
                        appState.selectedButtonHref = nil
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 3)
                        .onChanged { value in
                            guard appState.placementTarget == nil else { return }
                            if dragStartPan == nil { dragStartPan = pan }
                            if let base = dragStartPan {
                                pan = CGSize(
                                    width: base.width + value.translation.width,
                                    height: base.height + value.translation.height
                                )
                            }
                        }
                        .onEnded { _ in
                            dragStartPan = nil
                        }
                )
                .gesture(
                    MagnificationGesture()
                        .onChanged { mag in
                            zoom = max(0.5, min(6.0, zoom * (1 + (mag - 1) * 0.18)))
                        }
                )

                // 2. Placed Multi-Fixture Pins (1..N physical fixtures per Lutron Zone!)
                let lightLinkCandidates: Set<String> = {
                    guard let src = appState.lightLinkPickSourceHref else { return [] }
                    return Set(appState.compatibleLinkedLightCandidates(for: src).map(\.href))
                }()

                ForEach(appState.zones) { zone in
                    let zFixtures = appState.fixtures(for: zone.href)
                    let isLinkedLight = appState.linkedLightGroup(for: zone.href) != nil
                    let isLightLinkCandidate = lightLinkCandidates.contains(zone.href)

                    let primaryHref = appState.primaryZoneHref(for: zone.href)
                    let primaryLabelId = appState.primaryLabelFixtureId(for: zone.href)
                    // On the floor plan, show this specific physical fixture's own name (e.g. Dining Pendant)
                    let displayLabel = zone.name

                    ForEach(zFixtures) { fx in
                        let screenPt = transform.toScreen(fx.midpoint)
                        let paintSession = appState.paintingSession
                        let paintedTarget = paintSession?.targetsByZone[zone.href]
                        let isPainting = paintSession != nil
                        let displayLevel: Int = {
                            if let pt = paintedTarget {
                                return pt.kind == .dimmed ? pt.level : (pt.switchedOn ? 100 : 0)
                            }
                            if let pMap = previewMap {
                                return pMap[zone.href] ?? 0
                            }
                            return isPainting ? 0 : (appState.zoneLevels[zone.href] ?? 0)
                        }()
                        let isXRayHighlighted = hoverSummary?.highlightedZones.contains(zone.href) ?? false
                        let highlightLabel: String? = {
                            if let pt = paintedTarget {
                                return pt.kind == .dimmed ? "\(pt.level)%" : (pt.switchedOn ? "On" : "Off")
                            }
                            if isPainting { return nil }
                            if let pMap = previewMap {
                                guard let pLvl = pMap[zone.href] else { return nil }
                                return pLvl > 0 ? (zone.isSwitched ? "On" : "\(pLvl)%") : "Off"
                            }
                            // When hovering something, suppress unrelated selection pills so only the hovered circuit whispers!
                            if hoverSummary != nil {
                                return isXRayHighlighted ? (zone.isSwitched ? (displayLevel > 0 ? "On" : "Off") : "\(displayLevel)%") : nil
                            }
                            // For large whole-home scenes when zoomed out, room tint carries the message without 18 overlapping pills!
                            if let st = activeSceneTargets, st.count >= 8 && zoom < 1.45 {
                                return nil
                            }
                            return appState.highlightedZones[zone.href]
                        }()

                        let isInFocusedRoom = appState.isZoneInFocusedRoom(zone.href)
                        let hasRoomFocus = appState.focusedRoomId != nil
                        let dimmedByRoomFocus = hasRoomFocus && !isInFocusedRoom && !isPainting && !isPreviewingButton && !isXRayHighlighted && appState.selection != .zone(primaryHref) && !isLightLinkCandidate
                        let lightMatchesMapFilter = appState.floorPlanPinFilter == .all
                            || appState.floorPlanPinFilter == .lights
                            || isPainting
                            || isPreviewingButton
                            || isLightLinkCandidate
                            || appState.selection == .zone(primaryHref)
                            || isXRayHighlighted

                        FixturePinView(
                            zone: zone,
                            displayName: displayLabel,
                            level: displayLevel,
                            isSelected: isPainting
                                ? (paintSession?.focusedZoneHref.map { appState.primaryZoneHref(for: $0) } == primaryHref)
                                : (hoverSummary == nil && (appState.selection == .zone(primaryHref) || appState.isLocatingZone(primaryHref))),
                            isLinkedLight: isLinkedLight,
                            isLinkCandidate: isLightLinkCandidate,
                            isPaintingMode: isPainting || isPreviewingButton,
                            isIncludedInPaint: isPainting ? (paintedTarget != nil) : (previewMap?[zone.href] != nil),
                            paintAccent: isPainting ? (paintSession?.accentColor ?? .amberAccent) : .cyan,
                            highlightTarget: highlightLabel,
                            isHovered: hoveredZoneHref == zone.href,
                            isDraggable: isLayoutUnlocked,
                            isZoomedIn: zoom >= 1.45,
                            showAlwaysLabel: isInFocusedRoom && zoom >= 1.45 && hoverSummary == nil,
                            isPrimaryLabelDot: fx.id == primaryLabelId,
                            onSelect: {
                                if let src = appState.lightLinkPickSourceHref, isLightLinkCandidate {
                                    appState.linkLights(sourceHref: src, partnerHref: zone.href)
                                } else if isPainting {
                                    appState.toggleZoneInPaint(zone.href)
                                } else {
                                    appState.selection = .zone(primaryHref)
                                    appState.selectedButtonHref = nil
                                }
                            },
                            onDoubleTap: {
                                if !isPainting {
                                    appState.toggleZone(primaryHref)
                                }
                            },
                            onDragSnap: { rawTranslation, bypass in
                                let rawScreen = CGPoint(x: screenPt.x + rawTranslation.width, y: screenPt.y + rawTranslation.height)
                                let rawPlan = transform.toPlan(rawScreen)
                                let snapped = appState.snapFixturePoint(rawPlan, excludingFixtureId: fx.id, bypassSnap: bypass)
                                activeDragSnap = snapped
                                let snappedScreen = transform.toScreen(snapped.point)
                                return CGSize(width: snappedScreen.x - screenPt.x, height: snappedScreen.y - screenPt.y)
                            },
                            onDragEnd: { translation, bypass in
                                activeDragSnap = nil
                                let finalScreen = CGPoint(x: screenPt.x + translation.width, y: screenPt.y + translation.height)
                                let newPlanPt = transform.toPlan(finalScreen)
                                appState.moveFixture(zoneHref: zone.href, fixtureId: fx.id, to: newPlanPt, bypassSnap: bypass)
                            }
                        )
                        .opacity(!lightMatchesMapFilter ? 0.16 : (dimmedByRoomFocus ? 0.28 : 1.0))
                        .allowsHitTesting(lightMatchesMapFilter)
                        .onHover { isOver in
                            if isOver {
                                hoveredZoneHref = zone.href
                            } else if hoveredZoneHref == zone.href {
                                hoveredZoneHref = nil
                            }
                        }
                        .position(screenPt)
                    }
                }

                // 3. Placed Wall Control Pins — deduplicated by multi-gang wallbox!
                let mirrorCandidates: Set<String> = {
                    guard let src = appState.mirrorPickSourceHref else { return [] }
                    return Set(appState.compatibleMirrorCandidates(for: src).map(\.href))
                }()
                let peerTags = appState.sharedScenePeerTags

                ForEach(appState.placedWallboxPins) { wbPin in
                    let keypad = wbPin.lead
                    let gangDevs = wbPin.devices
                    let screenPt = transform.toScreen(wbPin.pin.point)
                    let behaviorColors = linkedBehaviorColors(for: keypad)
                    let hasDrift = gangDevs.contains { keypadHasDrift($0) }
                    let isMirrored = gangDevs.contains { appState.mirrorGroup(for: $0.href) != nil }
                    let mirrorMatchDev = gangDevs.first { mirrorCandidates.contains($0.href) }
                    let isMirrorCandidate = mirrorMatchDev != nil
                    let sharedTag = gangDevs.compactMap { peerTags[$0.href] }.first
                    let isGangSelected: Bool = {
                        if case .keypad(let sel) = appState.selection {
                            return gangDevs.contains { $0.href == sel }
                        }
                        return false
                    }()
                    let isXRayHit = gangDevs.contains { hoverSummary?.highlightedKeypads.contains($0.href) ?? false }
                    let isGangHighlighted = (hoverSummary == nil && gangDevs.contains { appState.highlightedKeypads.contains($0.href) }) || isXRayHit
                    let isGangPulsing = gangDevs.contains {
                        appState.lastPressedKeypadHref == $0.href || appState.isLocatingDevice($0.href)
                    } || isMirrorCandidate
                    let isGangHovered = gangDevs.contains { hoveredKeypadHref == $0.href }
                    let hasKeypadInGang = gangDevs.contains { $0.isPrimaryKeypad && !$0.isOccupancySensor }
                    let hasDimmerInGang = gangDevs.contains { $0.isWallDimmer && !$0.isPrimaryKeypad }
                    let wallboxMatchesFilter: Bool = {
                        if isGangSelected || isGangHighlighted || isGangPulsing { return true }
                        switch appState.floorPlanPinFilter {
                        case .all:     return true
                        case .keypads: return hasKeypadInGang
                        case .dimmers: return hasDimmerInGang
                        case .lights:  return false
                        }
                    }()
                    let titleLabel = gangDevs.count > 1 ? appState.gangDisplayName(for: gangDevs) : appState.displayName(for: keypad)
                    let isHiddenBank = appState.isHiddenWallbox(gangDevs)
                    let wallboxDisplaySlots = appState.orderedWallboxSlots(for: gangDevs)
                    let isWbInFocusedRoom = appState.isWallboxInFocusedRoom(gangDevs)
                    let dimmedWbByRoomFocus = appState.focusedRoomId != nil && !isWbInFocusedRoom && !isGangSelected && !isGangHighlighted && !isGangPulsing && !isGangHovered

                    KeypadPinView(
                        keypad: keypad,
                        displaySlots: wallboxDisplaySlots,
                        displayTitle: titleLabel,
                        isOccupiedSensor: keypad.isOccupancySensor && appState.isOccupied(keypad),
                        isHiddenBank: isHiddenBank,
                        isZoomedIn: zoom >= 1.45,
                        showAlwaysLabel: isWbInFocusedRoom && zoom >= 1.45 && !isHiddenBank,
                        isSelected: isGangSelected,
                        isHighlighted: isGangHighlighted,
                        isPulsing: isGangPulsing,
                        isMirrored: isMirrored,
                        isMirrorCandidate: isMirrorCandidate,
                        sharedPeerTag: sharedTag,
                        hasDrift: hasDrift,
                        behaviorColors: behaviorColors,
                        isHovered: isGangHovered,
                        isDraggable: isLayoutUnlocked,
                        onSelect: {
                            if let src = appState.mirrorPickSourceHref, let matchDev = mirrorMatchDev {
                                appState.requestMirrorLink(sourceHref: src, targetHref: matchDev.href)
                            } else {
                                appState.selection = .keypad(keypad.href)
                                appState.selectedButtonHref = nil
                            }
                        },
                        onDragSnap: { rawTranslation, bypass in
                            let rawScreen = CGPoint(x: screenPt.x + rawTranslation.width, y: screenPt.y + rawTranslation.height)
                            let rawPlan = transform.toPlan(rawScreen)
                            let excl = Set(gangDevs.map(\.href))
                            let snapped = appState.snapWallControlPoint(rawPlan, excludingDeviceHrefs: excl, isSensor: keypad.isOccupancySensor, bypassSnap: bypass)
                            activeDragSnap = snapped
                            let snappedScreen = transform.toScreen(snapped.point)
                            return CGSize(width: snappedScreen.x - screenPt.x, height: snappedScreen.y - screenPt.y)
                        },
                        onDragEnd: { translation, bypass in
                            activeDragSnap = nil
                            let finalScreen = CGPoint(x: screenPt.x + translation.width, y: screenPt.y + translation.height)
                            let newPlanPt = transform.toPlan(finalScreen)
                            appState.moveKeypadPin(keypad.href, to: newPlanPt, bypassSnap: bypass)
                        }
                    )
                    .opacity(!wallboxMatchesFilter ? 0.14 : (dimmedWbByRoomFocus ? 0.28 : 1.0))
                    .allowsHitTesting(wallboxMatchesFilter)
                    .onHover { isOver in
                        if isOver {
                            hoveredKeypadHref = keypad.href
                        } else if gangDevs.contains(where: { hoveredKeypadHref == $0.href }) {
                            hoveredKeypadHref = nil
                        }
                    }
                    .position(screenPt)
                }

                // 4.0 Room Focus Top-Left Breadcrumb Pill (quick return to Whole Apartment!)
                if let focusedId = appState.focusedRoomId,
                   let focusedRoom = appState.room(byId: focusedId) {
                    let roomLights = appState.displayZones.filter { appState.roomId(for: $0) == focusedId }
                    let pinnedCount = roomLights.filter { !appState.combinedFixtures(for: $0.href).isEmpty }.count
                    VStack {
                        HStack {
                            HStack(spacing: 8) {
                                Button {
                                    appState.exitRoomFocus(clearSelection: false)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                                            .font(.caption2.weight(.semibold))
                                        Text("Whole Plan")
                                            .font(.caption.weight(.semibold))
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .help("Zoom back out to the entire apartment (Esc)")

                                Button {
                                    appState.selection = .area(focusedId)
                                    appState.selectedButtonHref = nil
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(focusedRoom.name)
                                            .font(.caption.bold())
                                            .foregroundStyle(.cyan)
                                        if !roomLights.isEmpty {
                                            Text("· \(pinnedCount)/\(roomLights.count) pinned")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                .help("Show \(focusedRoom.name) checklist in Inspector")
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(Capsule().stroke(Color.cyan.opacity(0.45), lineWidth: 1))
                            .shadow(color: .black.opacity(0.35), radius: 8)

                            Spacer()
                        }
                        .padding(.leading, 14)
                        .padding(.top, 14)
                        Spacer()
                    }
                }

                // 4a. Visual Scene Painting Banner & Floating Quick Slider
                if let sess = appState.paintingSession {
                    VStack {
                        HStack(spacing: 10) {
                            Image(systemName: "paintbrush.pointed.fill")
                                .foregroundStyle(sess.accentColor)
                            Text("Painting **\(sess.title)** · \(sess.targetsByZone.count) light\(sess.targetsByZone.count == 1 ? "" : "s")")
                                .font(.callout)
                            Text("Click lights on the plan")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("Cancel") {
                                appState.cancelPaintSession()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            Button("Save to RA3") {
                                Task { await appState.commitPaintSession() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(sess.accentColor)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(sess.accentColor.opacity(0.75), lineWidth: 1.4))
                        .shadow(radius: 12)
                        .padding(.top, 14)

                        Spacer()

                        if let focusHref = sess.focusedZoneHref,
                           let target = sess.targetsByZone[focusHref],
                           let zone = appState.zoneByHref[focusHref] {
                            let primaryHref = appState.primaryZoneHref(for: focusHref)
                            PaintZoneFloatingBar(
                                title: appState.lightFullDisplayName(for: zone),
                                target: target,
                                lowEndTrim: appState.lowEndTrim(for: primaryHref),
                                previewImage: appState.preferredPreviewImage(for: primaryHref)?.image,
                                onUpdate: { appState.updatePaintedTarget($0) },
                                onRemove: { appState.removeZoneFromPaint(focusHref) }
                            )
                            .padding(.bottom, 58)
                        }
                    }
                }

                // 4a1. Photo Mapper Floating Placement Banner
                if let pm = appState.photoMapperSession,
                   let item = pm.currentItem,
                   let wbId = item.selectedWallboxId,
                   let box = appState.wallbox(byId: wbId) {
                    let rName = box.devices.first.map { appState.roomName(for: $0) } ?? box.areaName
                    VStack {
                        HStack(spacing: 10) {
                            Image(systemName: "photo.stack.fill")
                                .foregroundStyle(.cyan)
                            Text("Click floor plan to place **\(rName) · \(box.name)**")
                                .font(.callout)
                            Text("(\(pm.currentIndex + 1)/\(pm.items.count))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("Skip") {
                                appState.skipCurrentPhotoMapperItem()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.cyan.opacity(0.75), lineWidth: 1.4))
                        .shadow(radius: 12)
                        .padding(.top, 14)
                        Spacer()
                    }
                }

                // 4a2. Active Locate / Step-Through Floating Banner
                if let locate = appState.locateSession {
                    locateBanner(locate)
                }

                // 4b. Point-and-Click Mirror Mode Banner
                if let srcHref = appState.mirrorPickSourceHref, let srcKp = appState.keypadByHref[srcHref] {
                    let candidates = appState.compatibleMirrorCandidates(for: srcHref)
                    VStack {
                        HStack(spacing: 10) {
                            Image(systemName: "infinity")
                                .foregroundStyle(.cyan)
                                .fontWeight(.bold)
                            Text("Click a pulsing keypad to link with **\(appState.displayName(for: srcKp))**")
                                .font(.callout)
                            if !candidates.isEmpty {
                                Menu("Or pick…") {
                                    ForEach(candidates) { c in
                                        Button("\(appState.roomName(for: c)) · \(appState.displayName(for: c))") {
                                            appState.requestMirrorLink(sourceHref: srcHref, targetHref: c.href)
                                        }
                                    }
                                }
                                .controlSize(.small)
                            }
                            Button("Cancel") {
                                appState.mirrorPickSourceHref = nil
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.cyan.opacity(0.65), lineWidth: 1.2))
                        .shadow(radius: 10)
                        .padding(.top, 14)
                        Spacer()
                    }
                }

                // 4b2. Point-and-Click Link Light Banner
                if let srcHref = appState.lightLinkPickSourceHref, let srcZ = appState.zoneByHref[srcHref] {
                    let candidates = appState.compatibleLinkedLightCandidates(for: srcHref)
                    VStack {
                        HStack(spacing: 10) {
                            Image(systemName: "infinity")
                                .foregroundStyle(.amberAccent)
                                .fontWeight(.bold)
                            Text("Click a pulsing light to link with **\(srcZ.name)**")
                                .font(.callout)
                            if !candidates.isEmpty {
                                Menu("Or pick…") {
                                    ForEach(candidates) { c in
                                        Button("\(appState.roomName(for: c)) · \(c.name)") {
                                            appState.linkLights(sourceHref: srcHref, partnerHref: c.href)
                                        }
                                    }
                                }
                                .controlSize(.small)
                            }
                            Button("Cancel") {
                                appState.lightLinkPickSourceHref = nil
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.amberAccent.opacity(0.65), lineWidth: 1.2))
                        .shadow(radius: 10)
                        .padding(.top, 14)
                        Spacer()
                    }
                }

                // 4c. Placement Mode Banner (single-click architectural placement)
                if let target = appState.placementTarget {
                    VStack {
                        HStack(spacing: 10) {
                            Image(systemName: "mappin.and.ellipse")
                                .foregroundStyle(.amberAccent)
                            Text("Click on the floor plan to place **\(placementLabel(for: target))**")
                                .font(.callout)
                            Text("· Hold ⌥ to free-place")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("Cancel") {
                                appState.placementTarget = nil
                                placementHoverSnap = nil
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.amberAccent.opacity(0.6), lineWidth: 1))
                        .shadow(radius: 10)
                        .padding(.top, 14)
                        Spacer()
                    }
                } else if appState.isEditingFloorPlanLayout
                            && appState.photoMapperSession == nil
                            && appState.paintingSession == nil
                            && appState.locateSession == nil {
                    VStack {
                        HStack(spacing: 10) {
                            Image(systemName: "lock.open.fill")
                                .foregroundStyle(.amberAccent)
                            Text("Editing Layout — Drag lights & controls into place")
                                .font(.callout)
                            Button("Lock Layout") {
                                appState.isEditingFloorPlanLayout = false
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.amberAccent)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.amberAccent.opacity(0.6), lineWidth: 1))
                        .shadow(radius: 10)
                        .padding(.top, 14)
                        Spacer()
                    }
                }

                // 4d. Blueprint Preview Top Pill (when hovering any button on faceplate or Floor Plan bar!)
                if let pBtnHref = appState.previewButtonHref,
                   let pBtn = appState.buttonByHref[pBtnHref],
                   let pKp = appState.keypadByHref[pBtn.deviceHref],
                   let pMap = previewMap {
                    let litCount = pMap.values.filter { $0 > 0 }.count
                    let offCount = pMap.count - litCount
                    VStack {
                        HStack(spacing: 8) {
                            Image(systemName: "eye.fill")
                                .foregroundStyle(.cyan)
                            Text("Previewing **\(appState.displayName(for: pKp)) · \(pBtn.displayLabel)**")
                                .font(.callout)
                            Text("· \(litCount) lit\(offCount > 0 ? ", \(offCount) off" : "")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.cyan.opacity(0.65), lineWidth: 1.2))
                        .shadow(radius: 10)
                        .padding(.top, 14)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }

                // 4e. Floor Plan Interactive Keypad Button Bar (hover any button right on the blueprint to preview!)
                if case .keypad(let selKpHref) = appState.selection,
                   let selKp = appState.keypadByHref[selKpHref],
                   selKp.isPrimaryKeypad,
                   !selKp.programmedButtons.isEmpty,
                   appState.paintingSession == nil,
                   appState.placementTarget == nil,
                   appState.photoMapperSession == nil {
                    VStack {
                        Spacer()
                        FloorPlanKeypadButtonBar(keypad: selKp)
                            .padding(.bottom, 58)
                    }
                }

                // 4f. Live Hover X-Ray Plain-English Explanation Card (bottom-left, never blocks pins!)
                if let xray = hoverSummary {
                    VStack {
                        Spacer()
                        HStack {
                            HoverXRayCardView(summary: xray)
                                .transition(.opacity.combined(with: .move(edge: .bottom)))
                            Spacer()
                        }
                        .padding(.leading, 14)
                        .padding(.bottom, 58)
                    }
                    .allowsHitTesting(false)
                }

                // 5. Floating Bottom HUD Controls (Zoom / Fit / Grid / Labels / Lock / Circuits)
                VStack {
                    Spacer()
                    HStack {
                        HStack(spacing: 6) {
                            Button {
                                withAnimation(.snappy(duration: 0.18)) {
                                    zoom = max(0.5, zoom / 1.25)
                                }
                            } label: {
                                Image(systemName: "minus.magnifyingglass")
                            }
                            .buttonStyle(.borderless)

                            Text("\(Int(zoom * 100))%")
                                .font(.caption.monospacedDigit())
                                .frame(width: 40)

                            Button {
                                withAnimation(.snappy(duration: 0.18)) {
                                    zoom = min(6.0, zoom * 1.25)
                                }
                            } label: {
                                Image(systemName: "plus.magnifyingglass")
                            }
                            .buttonStyle(.borderless)

                            Divider().frame(height: 14)

                            Button("Fit") {
                                appState.exitRoomFocus(clearSelection: false)
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) {
                                    zoom = 1.0
                                    pan = .zero
                                }
                            }
                            .buttonStyle(.borderless)
                            .font(.caption.weight(.medium))

                            Divider().frame(height: 14)

                            Toggle(isOn: $showGrid) {
                                Image(systemName: "grid")
                            }
                            .toggleStyle(.button)
                            .buttonStyle(.borderless)
                            .help("Toggle 5' Architectural Grid")

                            Toggle(isOn: $showLabels) {
                                Image(systemName: "tag")
                            }
                            .toggleStyle(.button)
                            .buttonStyle(.borderless)
                            .help("Toggle Room Labels")

                            Divider().frame(height: 14)

                            Toggle(isOn: $state.isEditingFloorPlanLayout) {
                                Label(
                                    appState.isEditingFloorPlanLayout ? "Editing" : "Locked",
                                    systemImage: appState.isEditingFloorPlanLayout ? "lock.open.fill" : "lock.fill"
                                )
                                .font(.caption2.weight(.medium))
                            }
                            .toggleStyle(.button)
                            .buttonStyle(.borderless)
                            .foregroundStyle(appState.isEditingFloorPlanLayout ? Color.amberAccent : Color.secondary)
                            .help("Unlock to drag lights & switches on the floor plan; lock to prevent accidental moves")

                            Divider().frame(height: 14)

                            Toggle(isOn: $state.showCircuitsOverlay) {
                                Label("Wiring", systemImage: "bolt.horizontal.fill")
                                    .font(.caption2.weight(.medium))
                            }
                            .toggleStyle(.button)
                            .buttonStyle(.borderless)
                            .foregroundStyle(appState.showCircuitsOverlay ? Color.green : Color.secondary)
                            .help("Show all hardwired dimmer → light electrical lines")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))

                        Spacer()

                        // Crisp Map Pin Filter (All | Keypads | Dimmers | Lights)
                        HStack(spacing: 3) {
                            ForEach(FloorPlanPinFilter.allCases) { mf in
                                let active = appState.floorPlanPinFilter == mf
                                Button {
                                    appState.floorPlanPinFilter = mf
                                } label: {
                                    Text(mf.rawValue)
                                        .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3.5)
                                        .background(active ? Color.cyan.opacity(0.85) : Color.clear, in: Capsule())
                                        .foregroundStyle(active ? Color.black : Color.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3.5)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
                        .help("Filter which pins are highlighted on the floor plan")
                    }
                    .padding(14)
                }

                ScrollWheelZoomMonitor { deltaY in
                    let factor: CGFloat = deltaY > 0 ? 1.08 : 0.925
                    zoom = max(0.5, min(6.0, zoom * factor))
                }
                .allowsHitTesting(false)
            }
            .coordinateSpace(name: "floorplan-space")
            .onExitCommand {
                if appState.photoMapperSession != nil {
                    appState.cancelPhotoMapper()
                } else if appState.locateSession != nil {
                    appState.stopLocate()
                } else if appState.paintingSession != nil {
                    appState.cancelPaintSession()
                } else if appState.lightLinkPickSourceHref != nil {
                    appState.lightLinkPickSourceHref = nil
                } else if appState.mirrorPickSourceHref != nil {
                    appState.mirrorPickSourceHref = nil
                } else if appState.placementTarget != nil {
                    appState.placementTarget = nil
                } else if appState.focusedRoomId != nil {
                    appState.exitRoomFocus(clearSelection: false)
                } else {
                    appState.selection = .none
                    appState.selectedButtonHref = nil
                }
            }
            .onAppear {
                if let rid = appState.focusedRoomId {
                    animateToRoom(rid, viewport: geo.size)
                }
            }
            .onChange(of: appState.selection) { _, newSel in
                switch newSel {
                case .area(let rid):
                    if appState.floorPlanBounds(forRoom: rid) != nil {
                        if appState.focusedRoomId != rid {
                            appState.focusedRoomId = rid
                        }
                        animateToRoom(rid, viewport: geo.size)
                    } else if appState.focusedRoomId != nil {
                        appState.focusedRoomId = nil
                        animateToRoom(nil, viewport: geo.size)
                    }
                case .zone(let zHref):
                    if appState.focusedRoomId != nil,
                       !appState.isZoneInFocusedRoom(zHref) {
                        appState.focusedRoomId = nil
                        animateToRoom(nil, viewport: geo.size)
                    }
                case .keypad(let kHref):
                    if let focused = appState.focusedRoomId,
                       let kp = appState.keypadByHref[kHref],
                       appState.roomId(for: kp) != focused {
                        appState.focusedRoomId = nil
                        animateToRoom(nil, viewport: geo.size)
                    }
                case .none, .behavior:
                    if appState.focusedRoomId != nil {
                        appState.focusedRoomId = nil
                        animateToRoom(nil, viewport: geo.size)
                    }
                }
            }
            .onChange(of: appState.focusedRoomId) { _, newRoomId in
                animateToRoom(newRoomId, viewport: geo.size)
            }
        }
    }

    private func animateToRoom(_ roomId: String?, viewport: CGSize) {
        guard let roomId,
              let rect = appState.floorPlanBounds(forRoom: roomId),
              viewport.width > 80, viewport.height > 80 else {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) {
                zoom = 1.0
                pan = .zero
            }
            return
        }

        let b = appState.apartment.bounds
        let pad: CGFloat = 36
        let availW = max(1, viewport.width - pad * 2)
        let availH = max(1, viewport.height - pad * 2)
        let fitScale = min(availW / CGFloat(b.width), availH / CGFloat(b.height))

        let desiredScale = min(
            max(1, viewport.width - 76) / rect.width,
            max(1, viewport.height - 128) / rect.height
        )
        let targetZoom = max(1.25, min(4.2, desiredScale / fitScale))
        let actualScale = fitScale * targetZoom

        let boundsMidX = CGFloat(b.minX + b.width / 2.0)
        let boundsMidY = CGFloat(b.minY + b.height / 2.0)
        let targetPan = CGSize(
            width: (boundsMidX - rect.midX) * actualScale,
            height: (rect.midY - boundsMidY) * actualScale
        )

        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
            zoom = targetZoom
            pan = targetPan
        }
    }

    // MARK: - Active Locate / Step-Through Floating Banner

    @ViewBuilder
    private func locateBanner(_ session: ActiveLocateSession) -> some View {
        VStack {
            HStack(spacing: 10) {
                switch session.mode {
                case .device(_, let title):
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .foregroundStyle(.cyan)
                    Text("Flashing LEDs on **\(title)**")
                        .font(.callout)
                    Button("Stop") {
                        appState.stopLocate()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                    .controlSize(.small)

                case .zones(_, let title):
                    Image(systemName: "rays")
                        .foregroundStyle(.amberAccent)
                    Text("Pulsing **\(title)**")
                        .font(.callout)
                    Button("Stop & Restore") {
                        appState.stopLocate()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.amberAccent)
                    .controlSize(.small)

                case .stepThrough(let btnTitle, let list, let idx):
                    let curHref = list[idx]
                    let curName = appState.zoneByHref[curHref].map { appState.lightFullDisplayName(for: $0) } ?? curHref
                    Image(systemName: "rays")
                        .foregroundStyle(.amberAccent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(btnTitle) · **\(idx + 1) of \(list.count)**")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(curName)
                            .font(.callout.bold())
                            .foregroundStyle(.amberAccent)
                    }
                    if list.count > 1 {
                        Button {
                            appState.stepThroughPrev()
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Previous light")

                        Button {
                            appState.stepThroughNext()
                        } label: {
                            HStack(spacing: 3) {
                                Text("Next")
                                Image(systemName: "chevron.right")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.amberAccent)
                        .controlSize(.small)
                    }
                    Button("Inspect") {
                        appState.selection = .zone(curHref)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Open this light in the inspector to rename or place it")

                    Button("Stop") {
                        appState.stopLocate()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule().stroke(
                    session.activeDeviceHref != nil ? Color.cyan.opacity(0.75) : Color.amberAccent.opacity(0.75),
                    lineWidth: 1.4
                )
            )
            .shadow(radius: 12)
            .padding(.top, 14)

            Spacer()
        }
    }

    // MARK: - Helper Queries

    private func placementLabel(for target: PlacementTarget) -> String {
        switch target {
        case .fixture(let href, let kind):
            let name = appState.zoneByHref[href].map { appState.lightFullDisplayName(for: $0) } ?? href
            return "\(name) (\(kind.rawValue))"
        case .keypad(let href):
            if let kp = appState.keypadByHref[href] {
                return appState.displayName(for: kp)
            }
            return href
        }
    }

    private func linkedBehaviorColors(for keypad: LutronKeypadDevice) -> [Color] {
        var colors: [Color] = []
        var seen = Set<UUID>()
        for btn in keypad.buttons {
            for slot in [PresetSlot.primary, PresetSlot.secondary] {
                if let ptr = appState.pointer(for: btn.href, slot: slot),
                   seen.insert(ptr.behaviorId).inserted,
                   let beh = appState.behaviorById[ptr.behaviorId] {
                    colors.append(beh.swiftColor)
                }
            }
        }
        return colors
    }

    private func keypadHasDrift(_ keypad: LutronKeypadDevice) -> Bool {
        for btn in keypad.buttons {
            for slot in [PresetSlot.primary, PresetSlot.secondary] {
                if appState.syncState(for: btn.href, slot: slot).isDrifted {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Architectural & Lighting Drawing

    private func drawGrid(in ctx: inout GraphicsContext, t: PlanTransform) {
        guard showGrid else { return }
        let b = appState.apartment.bounds
        let step: Double = 5.0
        var path = Path()

        var x = ceil(b.minX / step) * step
        while x <= b.maxX {
            path.move(to: t.toScreen(CGPoint(x: x, y: b.minY)))
            path.addLine(to: t.toScreen(CGPoint(x: x, y: b.maxY)))
            x += step
        }
        var y = ceil(b.minY / step) * step
        while y <= b.maxY {
            path.move(to: t.toScreen(CGPoint(x: b.minX, y: y)))
            path.addLine(to: t.toScreen(CGPoint(x: b.maxX, y: y)))
            y += step
        }
        ctx.stroke(path, with: .color(Color.white.opacity(0.045)), lineWidth: 0.75)
    }

    private func drawRooms(in ctx: inout GraphicsContext, t: PlanTransform, sceneTargets: [String: Int]? = nil) {
        let selectedRoomId: String? = {
            if let pm = appState.photoMapperSession,
               let wbId = pm.currentItem?.selectedWallboxId,
               let box = appState.wallbox(byId: wbId),
               let firstDev = box.devices.first {
                return appState.roomId(for: firstDev)
            }
            if case .area(let rid) = appState.selection { return rid }
            return nil
        }()

        // Precompute per-floor-plan-room scene blast radius when previewing/selecting a button or linked button
        var roomSceneAvg: [String: (affectedCount: Int, avgLevel: Int, anyOn: Bool)] = [:]
        if let targets = sceneTargets, !targets.isEmpty {
            for room in appState.apartment.rooms {
                let linkedIds = Set(appState.userStore.floorPlanRoomLinks[room.id] ?? [])
                guard !linkedIds.isEmpty else { continue }
                let roomTargetLevels = targets.compactMap { (zh, lvl) -> Int? in
                    guard let z = appState.zoneByHref[zh] else { return nil }
                    return linkedIds.contains(appState.roomId(for: z)) ? lvl : nil
                }
                if !roomTargetLevels.isEmpty {
                    let anyOn = roomTargetLevels.contains { $0 > 0 }
                    let lit = roomTargetLevels.filter { $0 > 0 }
                    let avg = lit.isEmpty ? 0 : Int((Double(lit.reduce(0, +)) / Double(lit.count)).rounded())
                    roomSceneAvg[room.id] = (roomTargetLevels.count, avg, anyOn)
                }
            }
        }

        for room in appState.apartment.rooms {
            let pts = room.cgPolygon.map { t.toScreen($0) }
            guard pts.count >= 3 else { continue }
            var path = Path()
            path.move(to: pts[0])
            for pt in pts.dropFirst() { path.addLine(to: pt) }
            path.closeSubpath()

            ctx.fill(path, with: .color(roomFillColor(room.category)))

            if let targets = sceneTargets, !targets.isEmpty {
                // Clean Room-Level Blast Radius tinting (zero spiderweb lines!)
                if let stats = roomSceneAvg[room.id] {
                    if stats.anyOn {
                        let alpha = 0.10 + (Double(stats.avgLevel) / 100.0) * 0.22
                        ctx.fill(path, with: .color(Color.amberAccent.opacity(alpha)))
                        ctx.stroke(path, with: .color(Color.amberAccent.opacity(0.72)), lineWidth: 1.8)
                    } else {
                        ctx.fill(path, with: .color(Color.cyan.opacity(0.10)))
                        ctx.stroke(path, with: .color(Color.cyan.opacity(0.55)), style: StrokeStyle(lineWidth: 1.4, dash: [4, 3]))
                    }
                } else {
                    // Untouched room dims quietly so blast radius pops in 0.2s!
                    ctx.fill(path, with: .color(Color(red: 0.045, green: 0.052, blue: 0.068).opacity(0.52)))
                    ctx.stroke(path, with: .color(Color.white.opacity(0.05)), lineWidth: 0.5)
                }
                continue
            }

            // Living blueprint glow: softly illuminate rooms based on real-time RA3 brightness & occupancy!
            let live = appState.roomLiveBrightness(forFloorPlanRoom: room.id)
            if live.anyOn {
                let glowAlpha = 0.04 + live.brightness * 0.14
                ctx.fill(path, with: .color(Color.amberAccent.opacity(glowAlpha)))
            }
            if live.isOccupied {
                ctx.fill(path, with: .color(Color.green.opacity(0.05)))
            }

            let focusedFPIds = appState.focusedFloorPlanRoomIds()
            let isRoomFocused = focusedFPIds.contains(room.id)
            let isRoomSelected = selectedRoomId.map {
                (appState.userStore.floorPlanRoomLinks[room.id] ?? []).contains($0)
            } ?? false

            if !focusedFPIds.isEmpty && !isRoomFocused {
                ctx.fill(path, with: .color(Color(red: 0.055, green: 0.062, blue: 0.080).opacity(0.46)))
            }

            if isRoomFocused || isRoomSelected {
                ctx.stroke(path, with: .color(Color.cyan.opacity(0.88)), lineWidth: isRoomFocused ? 2.4 : 2.0)
            } else if live.isOccupied {
                ctx.stroke(path, with: .color(Color.green.opacity(0.65)), lineWidth: 1.4)
            } else {
                ctx.stroke(path, with: .color(Color.white.opacity(0.06)), lineWidth: 0.5)
            }
        }
    }

    private func roomFillColor(_ category: String) -> Color {
        switch category {
        case "living":      return Color(red: 0.145, green: 0.160, blue: 0.195)
        case "bedroom":     return Color(red: 0.135, green: 0.148, blue: 0.185)
        case "bath":        return Color(red: 0.125, green: 0.165, blue: 0.190)
        case "circulation": return Color(red: 0.130, green: 0.142, blue: 0.172)
        case "utility":     return Color(red: 0.115, green: 0.128, blue: 0.155)
        case "outdoor":     return Color(red: 0.105, green: 0.145, blue: 0.140)
        case "core":        return Color(red: 0.065, green: 0.072, blue: 0.088)
        default:            return Color(red: 0.12, green: 0.13, blue: 0.16)
        }
    }

    private func drawFixtures(in ctx: inout GraphicsContext, t: PlanTransform) {
        for fx in appState.apartment.fixtures {
            let r = t.toScreenRect(fx.rect)
            let path = Path(roundedRect: r, cornerRadius: fx.kind == "toilet" ? min(r.width, r.height) * 0.4 : 2)
            ctx.fill(path, with: .color(Color.white.opacity(0.045)))
            ctx.stroke(path, with: .color(Color.white.opacity(0.16)), lineWidth: 0.8)
        }
    }

    private func drawWalls(in ctx: inout GraphicsContext, t: PlanTransform) {
        for wall in appState.apartment.walls {
            let wallRect = t.toScreenRect(wall.rect)
            let fillColor: Color
            switch wall.kind {
            case "exterior": fillColor = Color(red: 0.55, green: 0.62, blue: 0.72)
            case "core":     fillColor = Color(red: 0.40, green: 0.45, blue: 0.54)
            case "glass":    fillColor = Color.cyan.opacity(0.35)
            default:         fillColor = Color(red: 0.44, green: 0.50, blue: 0.60)
            }
            ctx.fill(Path(wallRect), with: .color(fillColor))

            guard let openings = wall.openings else { continue }
            for op in openings {
                let opPlanRect: CGRect
                if wall.isHorizontal {
                    opPlanRect = CGRect(
                        x: min(wall.x1, wall.x2) + op.offset,
                        y: min(wall.y1, wall.y2),
                        width: op.width,
                        height: abs(wall.y2 - wall.y1)
                    )
                } else {
                    opPlanRect = CGRect(
                        x: min(wall.x1, wall.x2),
                        y: min(wall.y1, wall.y2) + op.offset,
                        width: abs(wall.x2 - wall.x1),
                        height: op.width
                    )
                }
                let opScreen = t.toScreenRect(opPlanRect)
                if op.kind == "window" {
                    ctx.fill(Path(opScreen), with: .color(Color(red: 0.14, green: 0.25, blue: 0.34)))
                    ctx.stroke(Path(opScreen), with: .color(Color.cyan.opacity(0.55)), lineWidth: 1.0)
                } else {
                    ctx.fill(Path(opScreen), with: .color(Color(red: 0.13, green: 0.145, blue: 0.175)))
                }
            }
        }
    }

    private func drawRoomLabels(in ctx: inout GraphicsContext, t: PlanTransform) {
        for room in appState.apartment.rooms {
            guard room.category != "core" || !room.name.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            let pt = t.toScreen(room.labelPoint)
            let polyPts = room.cgPolygon.map { t.toScreen($0) }
            let minX = polyPts.map(\.x).min() ?? (pt.x - 40)
            let maxX = polyPts.map(\.x).max() ?? (pt.x + 40)
            let roomW = max(36, (maxX - minX) - 10)

            let linked = appState.linkedRooms(forFloorPlanRoom: room.id)
            let live = appState.roomLiveBrightness(forFloorPlanRoom: room.id)
            let title: String = {
                if let custom = appState.userStore.customFloorPlanRoomNames[room.id], !custom.isEmpty {
                    return custom
                }
                if !linked.isEmpty {
                    return linked.map(\.name).joined(separator: " / ").uppercased()
                }
                return appState.displayName(forFloorPlanRoom: room)
            }()

            let baseSize = max(7.5, min(11.5, t.scale * 0.64))
            let fontSize = roomW < 82 ? min(baseSize, 8.2) : baseSize
            let labelOpacity: Double = room.category == "core" ? 0.22 : (live.anyOn ? 0.68 : 0.34)

            // Word-wrap long room names cleanly inside narrow rooms (e.g. bathrooms & closets)
            let maxCharsPerLine = max(8, Int((roomW / max(4.5, fontSize * 0.62)).rounded(.down)))
            let words = title.split(separator: " ").map(String.init)
            var lines: [String] = []
            for word in words {
                if let last = lines.last, last.count + 1 + word.count <= maxCharsPerLine {
                    lines[lines.count - 1] = "\(last) \(word)"
                } else {
                    lines.append(word)
                }
            }
            if lines.isEmpty { lines = [title] }

            let lineHeight = fontSize * 1.22
            let totalH = CGFloat(lines.count) * lineHeight
            let startY = pt.y - totalH / 2 + lineHeight / 2

            for (idx, line) in lines.enumerated() {
                let resolved = ctx.resolve(
                    Text(line)
                        .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(labelOpacity))
                )
                ctx.draw(resolved, at: CGPoint(x: pt.x, y: startY + CGFloat(idx) * lineHeight), anchor: .center)
            }

            if live.anyOn && t.scale > 8 {
                let sub = ctx.resolve(
                    Text("\(live.avgPercent)%")
                        .font(.system(size: max(7.0, fontSize - 1.2), weight: .bold, design: .rounded))
                        .foregroundStyle(Color.amberAccent.opacity(0.82))
                )
                ctx.draw(sub, at: CGPoint(x: pt.x, y: startY + CGFloat(lines.count) * lineHeight + 1), anchor: .center)
            }
        }
    }

    /// Draws live Blueprint Preview beams from the previewed keypad (and its linked twins!) to its lights.
    private func drawButtonPreviewBeams(previewTargets: [String: Int], in ctx: inout GraphicsContext, t: PlanTransform) {
        guard let btnHref = appState.previewButtonHref,
              let btn = appState.buttonByHref[btnHref] else { return }
        let sourceKeypads: [String] = {
            if let mg = appState.mirrorGroup(for: btn.deviceHref) {
                return mg.keypadHrefs
            }
            return [btn.deviceHref]
        }()

        for kpHref in sourceKeypads {
            guard let kpPin = appState.userStore.keypadPins[kpHref] else { continue }
            let kpPt = t.toScreen(kpPin.point)
            for (zHref, lvl) in previewTargets {
                let isLit = lvl > 0
                let color: Color = isLit ? .amberAccent : .cyan
                for fx in appState.fixtures(for: zHref) {
                    let zPt = t.toScreen(fx.midpoint)
                    let mid = CGPoint(x: (kpPt.x + zPt.x) / 2, y: (kpPt.y + zPt.y) / 2)
                    let dx = zPt.x - kpPt.x
                    let dy = zPt.y - kpPt.y
                    let ctrl = CGPoint(x: mid.x - dy * 0.08, y: mid.y + dx * 0.08)
                    var curve = Path()
                    curve.move(to: kpPt)
                    curve.addQuadCurve(to: zPt, control: ctrl)
                    ctx.stroke(curve, with: .color(color.opacity(isLit ? 0.24 : 0.12)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                    ctx.stroke(curve, with: .color(color.opacity(isLit ? 0.85 : 0.45)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [5, 4]))
                }
            }
        }
    }

    /// Draws live Hover X-Ray: electric-green hardwired wires (with ⚡ badge), wireless cyan beams, and link bridges!
    private func drawHoverXRay(_ xray: HoverXRaySummary, in ctx: inout GraphicsContext, t: PlanTransform) {
        // 1. Wireless RA3 keypad/sensor → light beams (soft dashed cyan)
        for pair in xray.wirelessPairs {
            guard let kpPin = appState.userStore.keypadPins[pair.deviceHref] else { continue }
            let kpPt = t.toScreen(kpPin.point)
            for fx in appState.fixtures(for: pair.zoneHref) {
                let zPt = t.toScreen(fx.midpoint)
                let mid = CGPoint(x: (kpPt.x + zPt.x) / 2, y: (kpPt.y + zPt.y) / 2)
                let dx = zPt.x - kpPt.x
                let dy = zPt.y - kpPt.y
                let ctrl = CGPoint(x: mid.x - dy * 0.08, y: mid.y + dx * 0.08)

                var curve = Path()
                curve.move(to: kpPt)
                curve.addQuadCurve(to: zPt, control: ctrl)

                ctx.stroke(curve, with: .color(Color.cyan.opacity(0.20)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                ctx.stroke(curve, with: .color(Color.cyan.opacity(0.82)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [5, 4]))
            }
        }

        // 2. Violet dashed arcs to keypads sharing a Linked Button
        if let srcPin = appState.userStore.keypadPins[xray.entityKey] {
            let srcPt = t.toScreen(srcPin.point)
            let arcColor = Color(red: 0.68, green: 0.52, blue: 0.98)
            for peerHref in xray.buttonPeerKeypadHrefs {
                guard let peerPin = appState.userStore.keypadPins[peerHref] else { continue }
                let dstPt = t.toScreen(peerPin.point)
                let dx = dstPt.x - srcPt.x
                let dy = dstPt.y - srcPt.y
                let ctrl = CGPoint(x: (srcPt.x + dstPt.x) / 2 - dy * 0.14, y: (srcPt.y + dstPt.y) / 2 + dx * 0.14)
                var arc = Path()
                arc.move(to: srcPt)
                arc.addQuadCurve(to: dstPt, control: ctrl)
                ctx.stroke(arc, with: .color(arcColor.opacity(0.26)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                ctx.stroke(arc, with: .color(arcColor.opacity(0.92)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, dash: [6, 4]))
            }
        }

        // 3. Physical hardwired electrical wires (ONE clean wire per circuit -> nearest fixture dot + ⚡ badge!)
        for pair in xray.hardwiredPairs {
            guard let devPin = appState.userStore.keypadPins[pair.deviceHref],
                  let anchorPlan = appState.circuitAnchorPoint(for: pair.zoneHref, nearestTo: devPin.point) else { continue }
            let srcPt = t.toScreen(devPin.point)
            let dstPt = t.toScreen(anchorPlan)
            var wire = Path()
            wire.move(to: srcPt)
            wire.addLine(to: dstPt)

            let glowAlpha = pair.isPrimary ? 0.34 : 0.16
            let lineAlpha = pair.isPrimary ? 0.96 : 0.55
            let width: CGFloat = pair.isPrimary ? 2.4 : 1.5
            ctx.stroke(wire, with: .color(Color.green.opacity(glowAlpha)), style: StrokeStyle(lineWidth: width + 4.5, lineCap: .round))
            ctx.stroke(wire, with: .color(Color.green.opacity(lineAlpha)), style: StrokeStyle(lineWidth: width, lineCap: .round))

            if pair.isPrimary && hypot(dstPt.x - srcPt.x, dstPt.y - srcPt.y) > 26 {
                let mid = CGPoint(x: (srcPt.x + dstPt.x) / 2, y: (srcPt.y + dstPt.y) / 2)
                let badge = CGRect(x: mid.x - 9, y: mid.y - 9, width: 18, height: 18)
                ctx.fill(Path(ellipseIn: badge), with: .color(Color.black.opacity(0.88)))
                ctx.stroke(Path(ellipseIn: badge), with: .color(Color.green.opacity(0.95)), lineWidth: 1.2)
                let bolt = ctx.resolve(Text("⚡").font(.system(size: 9.5)))
                ctx.draw(bolt, at: mid, anchor: .center)
            }
        }
    }

    /// Always show ONE clean green hardwired wire per circuit for the currently selected light or dimmer/hybrid keypad.
    private func drawSelectionHardwiredWires(in ctx: inout GraphicsContext, t: PlanTransform) {
        var pairs: [(String, String)] = []
        switch appState.selection {
        case .zone(let primaryHref):
            let memberHrefs = appState.linkedLightGroup(for: primaryHref)?.zoneHrefs ?? [primaryHref]
            for zh in memberHrefs {
                for ctrl in appState.allWallControls where ctrl.localZoneHrefs.contains(zh) {
                    pairs.append((ctrl.href, zh))
                }
                for comp in appState.wiredCompanions(forZone: zh) {
                    pairs.append((comp.anchor.href, zh))
                }
            }
        case .keypad(let devHref):
            if let kp = appState.keypadByHref[devHref] {
                let sibs = appState.wallboxSiblings(for: kp)
                for dev in sibs {
                    for zh in dev.localZoneHrefs {
                        pairs.append((kp.href, zh))
                    }
                }
                for p in appState.passiveSlots(for: sibs) where p.kind == .wiredCompanion {
                    if let tz = p.targetZoneHref {
                        pairs.append((kp.href, tz))
                    }
                }
            }
        default:
            break
        }
        var seenPairs = Set<String>()
        for (devHref, zh) in pairs {
            guard seenPairs.insert("\(devHref)::\(zh)").inserted,
                  let devPin = appState.userStore.keypadPins[devHref],
                  let anchorPlan = appState.circuitAnchorPoint(for: zh, nearestTo: devPin.point) else { continue }
            let srcPt = t.toScreen(devPin.point)
            let dstPt = t.toScreen(anchorPlan)
            var wire = Path()
            wire.move(to: srcPt)
            wire.addLine(to: dstPt)
            ctx.stroke(wire, with: .color(Color.green.opacity(0.28)), style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
            ctx.stroke(wire, with: .color(Color.green.opacity(0.90)), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))

            if hypot(dstPt.x - srcPt.x, dstPt.y - srcPt.y) > 26 {
                let mid = CGPoint(x: (srcPt.x + dstPt.x) / 2, y: (srcPt.y + dstPt.y) / 2)
                let badge = CGRect(x: mid.x - 8.5, y: mid.y - 8.5, width: 17, height: 17)
                ctx.fill(Path(ellipseIn: badge), with: .color(Color.black.opacity(0.86)))
                ctx.stroke(Path(ellipseIn: badge), with: .color(Color.green.opacity(0.9)), lineWidth: 1.1)
                let bolt = ctx.resolve(Text("⚡").font(.system(size: 9)))
                ctx.draw(bolt, at: mid, anchor: .center)
            }
        }
    }

    /// Connects multiple physical fixtures wired to the same Lutron Zone (shared circuit loop).
    private func drawSharedCircuitLoops(in ctx: inout GraphicsContext, t: PlanTransform) {
        for zone in appState.zones {
            let list = appState.fixtures(for: zone.href)
            guard list.count >= 2 else { continue }
            let isActive = appState.selection == .zone(zone.href)
                || hoveredZoneHref == zone.href
                || appState.highlightedZones[zone.href] != nil
                || appState.paintingSession?.targetsByZone[zone.href] != nil
                || appState.showCircuitsOverlay
            guard isActive else { continue }

            var path = Path()
            let pts = list.map { t.toScreen($0.midpoint) }
            path.move(to: pts[0])
            for pt in pts.dropFirst() { path.addLine(to: pt) }

            ctx.stroke(
                path,
                with: .color(Color.amberAccent.opacity(appState.selection == .zone(zone.href) ? 0.65 : 0.35)),
                style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [4, 4])
            )
        }
    }

    /// Draws hardwired local-load lines (ONE wire per circuit -> nearest fixture dot) when Wiring overlay is toggled ON.
    private func drawHardwiredCircuits(in ctx: inout GraphicsContext, t: PlanTransform) {
        for ctrl in appState.allWallControls where !ctrl.localZoneHrefs.isEmpty {
            guard let pin = appState.userStore.keypadPins[ctrl.href] else { continue }
            let srcPt = t.toScreen(pin.point)
            for zHref in ctrl.localZoneHrefs {
                guard let anchorPlan = appState.circuitAnchorPoint(for: zHref, nearestTo: pin.point) else { continue }
                let dstPt = t.toScreen(anchorPlan)
                var path = Path()
                path.move(to: srcPt)
                path.addLine(to: dstPt)
                ctx.stroke(
                    path,
                    with: .color(Color.green.opacity(0.62)),
                    style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                )
            }
        }
        // Wired 3-Way Companion traveler wires (subtle dashed green!)
        for slot in appState.userStore.passiveSlots where slot.kind == .wiredCompanion {
            guard let zHref = slot.targetZoneHref,
                  let pin = appState.userStore.keypadPins[slot.anchorDeviceHref],
                  let anchorPlan = appState.circuitAnchorPoint(for: zHref, nearestTo: pin.point) else { continue }
            let srcPt = t.toScreen(pin.point)
            let dstPt = t.toScreen(anchorPlan)
            var path = Path()
            path.move(to: srcPt)
            path.addLine(to: dstPt)
            ctx.stroke(
                path,
                with: .color(Color.green.opacity(0.55)),
                style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [5, 3])
            )
        }
    }

    private func drawMirrorBridges(in ctx: inout GraphicsContext, t: PlanTransform) {
        for group in appState.userStore.mirrorGroups {
            let pts: [CGPoint] = group.keypadHrefs.compactMap { href in
                appState.userStore.keypadPins[href].map { t.toScreen($0.point) }
            }
            guard pts.count >= 2 else { continue }

            let isGroupActive: Bool = {
                if let kh = hoveredKeypadHref, group.keypadHrefs.contains(kh) { return true }
                if case .keypad(let sel) = appState.selection {
                    return group.keypadHrefs.contains(sel)
                }
                return false
            }()

            let col = group.swiftColor
            for i in 0..<(pts.count - 1) {
                let p1 = pts[i]
                let p2 = pts[i + 1]
                let dx = p2.x - p1.x
                let dy = p2.y - p1.y
                let len = max(1, hypot(dx, dy))
                let nx = -dy / len
                let ny = dx / len
                let mid = CGPoint(x: (p1.x + p2.x) / 2 + nx * 16, y: (p1.y + p2.y) / 2 + ny * 16)

                var strandA = Path()
                strandA.move(to: p1)
                strandA.addQuadCurve(to: p2, control: CGPoint(x: mid.x + nx * 2.5, y: mid.y + ny * 2.5))

                var strandB = Path()
                strandB.move(to: p1)
                strandB.addQuadCurve(to: p2, control: CGPoint(x: mid.x - nx * 2.5, y: mid.y - ny * 2.5))

                ctx.stroke(strandA, with: .color(col.opacity(isGroupActive ? 0.35 : 0.14)), lineWidth: isGroupActive ? 6 : 4)
                ctx.stroke(strandA, with: .color(col.opacity(isGroupActive ? 0.92 : 0.55)), lineWidth: isGroupActive ? 1.6 : 1.1)
                ctx.stroke(strandB, with: .color(col.opacity(isGroupActive ? 0.65 : 0.32)), lineWidth: 1.0)

                let apex = CGPoint(
                    x: 0.25 * p1.x + 0.5 * mid.x + 0.25 * p2.x,
                    y: 0.25 * p1.y + 0.5 * mid.y + 0.25 * p2.y
                )
                let badgeRect = CGRect(x: apex.x - 10, y: apex.y - 8, width: 20, height: 16)
                ctx.fill(Path(roundedRect: badgeRect, cornerRadius: 8), with: .color(Color.black.opacity(0.85)))
                ctx.stroke(Path(roundedRect: badgeRect, cornerRadius: 8), with: .color(col.opacity(isGroupActive ? 0.95 : 0.6)), lineWidth: 1)
                let sym = ctx.resolve(Text("∞").font(.system(size: 11, weight: .bold)).foregroundStyle(col))
                ctx.draw(sym, at: apex, anchor: .center)
            }
        }
    }

    /// Draws warm golden double-strand ∞ bridges connecting Linked Lights on the Floor Plan.
    private func drawLinkedLightBridges(in ctx: inout GraphicsContext, t: PlanTransform) {
        for group in appState.userStore.linkedLightGroups {
            let pts: [CGPoint] = group.zoneHrefs.compactMap { zh in
                appState.fixtures(for: zh).first.map { t.toScreen($0.midpoint) }
            }
            guard pts.count >= 2 else { continue }

            let isActive: Bool = {
                if let zh = hoveredZoneHref, group.zoneHrefs.contains(zh) { return true }
                if let kh = hoveredKeypadHref, let kp = appState.keypadByHref[kh],
                   kp.localZoneHrefs.contains(where: { group.zoneHrefs.contains($0) }) { return true }
                if case .zone(let sel) = appState.selection {
                    return group.zoneHrefs.contains(sel)
                }
                return false
            }()

            let col = group.swiftColor
            for i in 0..<(pts.count - 1) {
                let p1 = pts[i]
                let p2 = pts[i + 1]
                let dx = p2.x - p1.x
                let dy = p2.y - p1.y
                let len = max(1, hypot(dx, dy))
                let nx = -dy / len
                let ny = dx / len
                let mid = CGPoint(x: (p1.x + p2.x) / 2 + nx * 14, y: (p1.y + p2.y) / 2 + ny * 14)

                var strandA = Path()
                strandA.move(to: p1)
                strandA.addQuadCurve(to: p2, control: CGPoint(x: mid.x + nx * 2.2, y: mid.y + ny * 2.2))

                var strandB = Path()
                strandB.move(to: p1)
                strandB.addQuadCurve(to: p2, control: CGPoint(x: mid.x - nx * 2.2, y: mid.y - ny * 2.2))

                ctx.stroke(strandA, with: .color(col.opacity(isActive ? 0.35 : 0.16)), lineWidth: isActive ? 5.5 : 3.5)
                ctx.stroke(strandA, with: .color(col.opacity(isActive ? 0.95 : 0.60)), lineWidth: isActive ? 1.6 : 1.1)
                ctx.stroke(strandB, with: .color(col.opacity(isActive ? 0.65 : 0.32)), lineWidth: 1.0)

                let apex = CGPoint(
                    x: 0.25 * p1.x + 0.5 * mid.x + 0.25 * p2.x,
                    y: 0.25 * p1.y + 0.5 * mid.y + 0.25 * p2.y
                )
                let badgeRect = CGRect(x: apex.x - 10, y: apex.y - 8, width: 20, height: 16)
                ctx.fill(Path(roundedRect: badgeRect, cornerRadius: 8), with: .color(Color.black.opacity(0.85)))
                ctx.stroke(Path(roundedRect: badgeRect, cornerRadius: 8), with: .color(col.opacity(isActive ? 0.95 : 0.65)), lineWidth: 1)
                let sym = ctx.resolve(Text("∞").font(.system(size: 11, weight: .bold)).foregroundStyle(col))
                ctx.draw(sym, at: apex, anchor: .center)
            }
        }
    }

    private func drawSharedSceneArcs(in ctx: inout GraphicsContext, t: PlanTransform) {
        guard case .keypad(let srcHref) = appState.selection,
              let srcPin = appState.userStore.keypadPins[srcHref] else { return }
        let peerTags = appState.sharedScenePeerTags
        guard !peerTags.isEmpty else { return }

        let srcPt = t.toScreen(srcPin.point)
        let arcColor = Color(red: 0.68, green: 0.52, blue: 0.98)

        for peerHref in peerTags.keys {
            guard let peerPin = appState.userStore.keypadPins[peerHref] else { continue }
            let dstPt = t.toScreen(peerPin.point)
            let dx = dstPt.x - srcPt.x
            let dy = dstPt.y - srcPt.y
            let ctrl = CGPoint(x: (srcPt.x + dstPt.x) / 2 - dy * 0.14, y: (srcPt.y + dstPt.y) / 2 + dx * 0.14)

            var arc = Path()
            arc.move(to: srcPt)
            arc.addQuadCurve(to: dstPt, control: ctrl)

            ctx.stroke(arc, with: .color(arcColor.opacity(0.28)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            ctx.stroke(arc, with: .color(arcColor.opacity(0.92)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [6, 4]))
        }
    }

    private func drawConnectionBeams(in ctx: inout GraphicsContext, t: PlanTransform) {
        guard appState.paintingSession == nil else { return }
        let highlightedZones = appState.highlightedZones
        let highlightedKeypads = appState.highlightedKeypads
        guard !highlightedZones.isEmpty && !highlightedKeypads.isEmpty else { return }

        let beamColor: Color
        if case .behavior(let behId) = appState.selection, let beh = appState.behaviorById[behId] {
            beamColor = beh.swiftColor
        } else if case .zone = appState.selection {
            beamColor = .cyan
        } else {
            beamColor = .amberAccent
        }

        for kpHref in highlightedKeypads {
            guard let kpPin = appState.userStore.keypadPins[kpHref] else { continue }
            let kpScreen = t.toScreen(kpPin.point)
            for zHref in highlightedZones.keys {
                for fx in appState.fixtures(for: zHref) {
                    let zScreen = t.toScreen(fx.midpoint)
                    var line = Path()
                    line.move(to: kpScreen)
                    let mid = CGPoint(x: (kpScreen.x + zScreen.x) / 2, y: (kpScreen.y + zScreen.y) / 2)
                    let dx = zScreen.x - kpScreen.x
                    let dy = zScreen.y - kpScreen.y
                    let ctrl = CGPoint(x: mid.x - dy * 0.08, y: mid.y + dx * 0.08)
                    line.addQuadCurve(to: zScreen, control: ctrl)

                    ctx.stroke(line, with: .color(beamColor.opacity(0.25)), style: StrokeStyle(lineWidth: 4.0, lineCap: .round))
                    ctx.stroke(line, with: .color(beamColor.opacity(0.80)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [5, 4]))
                }
            }
        }
    }

    /// Draws Figma/Keynote-style Magnetic Blueprint Snap Guides and placement ghost preview.
    private func drawSnapGuides(
        _ snap: BlueprintSnapResult,
        showGhost: Bool,
        isLightGhost: Bool,
        in ctx: inout GraphicsContext,
        t: PlanTransform
    ) {
        let pt = t.toScreen(snap.point)

        for guide in snap.guides {
            let p1 = t.toScreen(guide.from)
            let p2 = t.toScreen(guide.to)
            var path = Path()
            path.move(to: p1)
            path.addLine(to: p2)

            switch guide.kind {
            case .roomCenter:
                ctx.stroke(path, with: .color(Color.cyan.opacity(0.55)), style: StrokeStyle(lineWidth: 1.1, dash: [5, 4]))
            case .wallHug:
                ctx.stroke(path, with: .color(Color.green.opacity(0.62)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            case .alignSibling:
                ctx.stroke(path, with: .color(Color.amberAccent.opacity(0.85)), style: StrokeStyle(lineWidth: 1.15, dash: [3, 3]))
                var diamond = Path()
                diamond.move(to: CGPoint(x: p1.x, y: p1.y - 4))
                diamond.addLine(to: CGPoint(x: p1.x + 4, y: p1.y))
                diamond.addLine(to: CGPoint(x: p1.x, y: p1.y + 4))
                diamond.addLine(to: CGPoint(x: p1.x - 4, y: p1.y))
                diamond.closeSubpath()
                ctx.fill(diamond, with: .color(Color.amberAccent))
            }
        }

        let ghostAccent: Color = isLightGhost ? .amberAccent : .cyan
        if showGhost {
            let ringRect = CGRect(x: pt.x - 10, y: pt.y - 10, width: 20, height: 20)
            ctx.fill(Path(ellipseIn: ringRect), with: .color(ghostAccent.opacity(0.22)))
            ctx.stroke(Path(ellipseIn: ringRect), with: .color(ghostAccent.opacity(0.95)), lineWidth: 1.6)
            let coreRect = CGRect(x: pt.x - 3.5, y: pt.y - 3.5, width: 7, height: 7)
            ctx.fill(Path(ellipseIn: coreRect), with: .color(ghostAccent))
        }

        if let badge = snap.badge, !badge.isEmpty {
            let labelY = pt.y - 22
            let text = ctx.resolve(
                Text(badge)
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white)
            )
            let estW = CGFloat(badge.count) * 5.6 + 14
            let pill = CGRect(x: pt.x - estW / 2, y: labelY - 9, width: estW, height: 18)
            ctx.fill(Path(roundedRect: pill, cornerRadius: 9), with: .color(Color.black.opacity(0.86)))
            ctx.stroke(Path(roundedRect: pill, cornerRadius: 9), with: .color(ghostAccent.opacity(0.7)), lineWidth: 0.9)
            ctx.draw(text, at: CGPoint(x: pt.x, y: labelY), anchor: .center)
        }
    }
}

// MARK: - Plan Coordinate Transform

struct PlanTransform {
    let bounds: PlanBounds
    let viewport: CGSize
    let scale: CGFloat
    let originX: CGFloat
    let originY: CGFloat

    init(bounds: PlanBounds, viewport: CGSize, zoom: CGFloat, pan: CGSize) {
        self.bounds = bounds
        self.viewport = viewport
        let pad: CGFloat = 36
        let availW = max(1, viewport.width - pad * 2)
        let availH = max(1, viewport.height - pad * 2)
        let fitScale = min(availW / CGFloat(bounds.width), availH / CGFloat(bounds.height))
        self.scale = fitScale * zoom

        let planPxW = CGFloat(bounds.width) * scale
        let planPxH = CGFloat(bounds.height) * scale
        self.originX = (viewport.width - planPxW) / 2 + pan.width
        self.originY = (viewport.height - planPxH) / 2 + pan.height
    }

    func toScreen(_ pt: CGPoint) -> CGPoint {
        let sx = originX + (pt.x - CGFloat(bounds.minX)) * scale
        let sy = originY + (CGFloat(bounds.maxY) - pt.y) * scale
        return CGPoint(x: sx, y: sy)
    }

    func toPlan(_ screenPt: CGPoint) -> CGPoint {
        let px = CGFloat(bounds.minX) + (screenPt.x - originX) / scale
        let py = CGFloat(bounds.maxY) - (screenPt.y - originY) / scale
        return CGPoint(x: px, y: py)
    }

    func toScreenRect(_ rect: CGRect) -> CGRect {
        let tl = toScreen(CGPoint(x: rect.minX, y: rect.maxY))
        let br = toScreen(CGPoint(x: rect.maxX, y: rect.minY))
        return CGRect(x: tl.x, y: tl.y, width: br.x - tl.x, height: br.y - tl.y)
    }
}

// MARK: - Subtle Architectural Light Dot Pin

private struct FixturePinView: View {
    let zone: LutronZone
    let displayName: String
    let level: Int
    let isSelected: Bool
    let isLinkedLight: Bool
    let isLinkCandidate: Bool
    let isPaintingMode: Bool
    let isIncludedInPaint: Bool
    let paintAccent: Color
    let highlightTarget: String?
    let isHovered: Bool
    let isDraggable: Bool
    var isZoomedIn: Bool = false
    var showAlwaysLabel: Bool = false
    var isPrimaryLabelDot: Bool = true
    let onSelect: () -> Void
    let onDoubleTap: () -> Void
    let onDragSnap: (CGSize, Bool) -> CGSize
    let onDragEnd: (CGSize, Bool) -> Void

    @State private var dragOffset: CGSize = .zero

    var body: some View {
        let intensity = Double(level) / 100.0
        let isOn = level > 0
        let isHighlighted = highlightTarget != nil
        let isActive = isSelected || isHovered || isHighlighted || isLinkCandidate || (isPaintingMode && isIncludedInPaint)
        let glowColor: Color = (isPaintingMode && isIncludedInPaint) ? paintAccent : .amberAccent
        let dimmedForPaint = isPaintingMode && !isIncludedInPaint
        let dotSize: CGFloat = {
            if isSelected { return 15 }
            if isActive { return 13 }
            if isZoomedIn { return isOn ? 11 : 9 }
            return isOn ? 7.5 : 6.5
        }()
        let baseFill: Color = isOn ? glowColor : Color(red: 0.20, green: 0.23, blue: 0.29)
        let borderCol: Color = isSelected ? .white : (isHighlighted ? glowColor : (isDraggable ? Color.amberAccent.opacity(0.65) : Color.white.opacity(isOn ? 0.45 : 0.28)))
        let bw: CGFloat = isSelected ? 2.0 : (isHighlighted ? 1.6 : 0.9)
        let haloDia: CGFloat = (isZoomedIn || isActive) ? 34 : 17
        let haloPeakOpacity: Double = (isZoomedIn || isActive) ? (0.30 * intensity + 0.08) : (0.20 * intensity + 0.05)

        ZStack {
            if isLinkCandidate {
                Circle()
                    .stroke(Color.amberAccent, lineWidth: 2.6)
                    .frame(width: 36, height: 36)
                    .background(Color.amberAccent.opacity(0.16), in: Circle())
                    .allowsHitTesting(false)
            }

            // Crisp, restrained warm glow (tiny glint when zoomed out, richer halo when zoomed in or active!)
            if isOn {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                glowColor.opacity(haloPeakOpacity),
                                glowColor.opacity(0.0)
                            ],
                            center: .center,
                            startRadius: 1,
                            endRadius: haloDia / 2
                        )
                    )
                    .frame(width: haloDia, height: haloDia)
                    .allowsHitTesting(false)
            }

            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        Circle()
                            .fill(baseFill)
                            .frame(width: dotSize, height: dotSize)
                            .overlay(Circle().stroke(borderCol, lineWidth: bw))
                            .shadow(color: isOn ? glowColor.opacity(isActive ? 0.50 : 0.25) : .clear, radius: isActive ? 4 : 1.5)
                        // Subtle bright filament center when lit
                        if isOn {
                            Circle()
                                .fill(Color.white.opacity(0.50 * intensity + 0.2))
                                .frame(width: dotSize * 0.34, height: dotSize * 0.34)
                        }
                    }
                    .opacity(dimmedForPaint ? 0.32 : ((isOn || isActive || isZoomedIn) ? 1.0 : 0.55))

                    if isLinkedLight && isActive {
                        Text("∞")
                            .font(.system(size: 7.5, weight: .black))
                            .foregroundStyle(.black)
                            .frame(width: 11, height: 11)
                            .background(Color.amberAccent, in: Circle())
                            .offset(x: 5, y: -5)
                    }
                }

                if isPrimaryLabelDot && (showAlwaysLabel || isHovered || isSelected || isHighlighted || isLinkCandidate || (isPaintingMode && isIncludedInPaint)) {
                    HStack(spacing: 3) {
                        Text(isLinkCandidate ? "Link: \(displayName)" : displayName)
                            .lineLimit(1)
                        if let tgt = highlightTarget, !isSelected {
                            Text(isPaintingMode ? tgt : tgt)
                                .foregroundStyle(glowColor)
                                .fontWeight(.bold)
                        } else if isPaintingMode && !isIncludedInPaint {
                            Text("+ Add")
                                .foregroundStyle(.cyan)
                                .fontWeight(.bold)
                        } else {
                            Text(zone.isSwitched ? (isOn ? "On" : "Off") : "\(level)%")
                                .foregroundStyle(isOn ? glowColor : Color.secondary)
                        }
                    }
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.84), in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.6))
                    .fixedSize()
                }
            }
        }
        .offset(dragOffset)
        .animation(.easeOut(duration: 0.12), value: isActive)
        .onTapGesture(count: 2) { onDoubleTap() }
        .onTapGesture(count: 1) { onSelect() }
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { val in
                    guard isDraggable else { return }
                    let bypass = NSEvent.modifierFlags.contains(.option)
                    dragOffset = onDragSnap(val.translation, bypass)
                }
                .onEnded { val in
                    guard isDraggable else { return }
                    let bypass = NSEvent.modifierFlags.contains(.option)
                    let tr = val.translation
                    dragOffset = .zero
                    onDragEnd(tr, bypass)
                },
            including: isDraggable ? .all : .subviews
        )
    }
}

// MARK: - Floor Plan Floating Keypad Button Bar (Hover right on the blueprint to preview any button!)

private struct FloorPlanKeypadButtonBar: View {
    @Environment(AppState.self) private var appState
    let keypad: LutronKeypadDevice

    var body: some View {
        let buttons = keypad.programmedButtons.sorted { $0.buttonNumber < $1.buttonNumber }
        HStack(spacing: 6) {
            Text(appState.displayName(for: keypad))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Divider().frame(height: 16)

            ForEach(buttons) { btn in
                buttonPill(btn)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.cyan.opacity(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 12)
    }

    @ViewBuilder
    private func buttonPill(_ btn: LutronButton) -> some View {
        let isSelected = appState.selectedButtonHref == btn.href
        let isPreviewing = appState.previewButtonHref == btn.href
        let count = btn.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0]?.count } ?? 0
        let labelText = btn.engraving.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "#\(btn.buttonNumber)"
            : btn.displayLabel
        let bgColor: Color = isPreviewing ? Color.cyan.opacity(0.24) : (isSelected ? Color.white.opacity(0.14) : Color.white.opacity(0.05))
        let strokeColor: Color = isPreviewing ? Color.cyan : (isSelected ? Color.white.opacity(0.35) : Color.white.opacity(0.10))
        let strokeW: CGFloat = isPreviewing ? 1.4 : 0.8
        let countColor: Color = isPreviewing ? .cyan : .secondary
        let playColor: Color = isPreviewing ? .amberAccent : .secondary

        HStack(spacing: 4) {
            Text(labelText)
                .font(.caption.weight(isSelected || isPreviewing ? .semibold : .medium))
                .lineLimit(1)
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 9, weight: .bold).monospacedDigit())
                    .foregroundStyle(countColor)
            }
            Button {
                appState.pressButtonLive(btn.href)
            } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(playColor)
            }
            .buttonStyle(.plain)
            .help("Press \(labelText) live on RA3")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(bgColor, in: Capsule())
        .overlay(Capsule().stroke(strokeColor, lineWidth: strokeW))
        .contentShape(Capsule())
        .onTapGesture {
            appState.selectedButtonHref = btn.href
            appState.selectedSlot = .primary
        }
        .onHover { isOver in
            if isOver {
                appState.previewButtonHref = btn.href
                appState.previewSlot = .primary
            } else if appState.previewButtonHref == btn.href {
                appState.previewButtonHref = nil
            }
        }
    }
}

// MARK: - Live Hover X-Ray Plain-English Card (Bottom-Left)

private struct HoverXRayCardView: View {
    let summary: HoverXRaySummary

    private var accentColor: Color {
        switch summary.roleColorName {
        case "green": return .green
        case "cyan": return .cyan
        case "teal": return .teal
        default: return .amberAccent
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Circle()
                    .fill(accentColor)
                    .frame(width: 8, height: 8)
                Text(summary.title)
                    .font(.callout.bold())
                    .lineLimit(1)
                Text(summary.roleBadge)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(accentColor.opacity(0.16), in: Capsule())
                Spacer(minLength: 4)
                Text(summary.subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if let elec = summary.electricityLine {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.green)
                        .frame(width: 13)
                        .padding(.top, 2)
                    Text(elec)
                        .font(.caption)
                        .foregroundStyle(.primary.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let link = summary.linkLine {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "infinity")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(summary.roleColorName == "amber" ? Color.amberAccent : Color.cyan)
                        .frame(width: 13)
                        .padding(.top, 2)
                    Text(link)
                        .font(.caption)
                        .foregroundStyle(.primary.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let wireless = summary.wirelessLine {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 10))
                        .foregroundStyle(.cyan)
                        .frame(width: 13)
                        .padding(.top, 2)
                    Text(wireless)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 10) {
                HStack(spacing: 3) {
                    Rectangle().fill(Color.green).frame(width: 12, height: 2)
                    Text("Hardwired ⚡")
                }
                HStack(spacing: 3) {
                    Rectangle().fill(Color.amberAccent).frame(width: 12, height: 2)
                    Text("Linked ∞")
                }
                HStack(spacing: 3) {
                    Rectangle().fill(Color.cyan.opacity(0.8)).frame(width: 12, height: 1.5)
                    Text("Wireless")
                }
                Spacer()
                Text("Click to inspect & view photos")
                    .foregroundStyle(.tertiary)
            }
            .font(.system(size: 9.5))
            .foregroundStyle(.secondary)
            .padding(.top, 2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: 420, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(accentColor.opacity(0.45), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 12)
    }
}

// MARK: - Floating Visual Scene Paint Bar (Bottom Center during Painting)

private struct PaintZoneFloatingBar: View {
    let title: String
    let target: BehaviorTarget
    var lowEndTrim: Int? = nil
    let previewImage: NSImage?
    let onUpdate: (BehaviorTarget) -> Void
    let onRemove: () -> Void

    private func clampedLevel(_ raw: Int) -> Int {
        let c = max(0, min(100, raw))
        if c > 0, let minTrim = lowEndTrim, c < minTrim { return minTrim }
        return c
    }

    var body: some View {
        HStack(spacing: 12) {
            if let img = previewImage {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.bold())
                if target.kind == .dimmed {
                    HStack(spacing: 5) {
                        Button {
                            var copy = target
                            let next = target.level - 1
                            if let minTrim = lowEndTrim, target.level == minTrim {
                                copy.level = 0
                            } else {
                                copy.level = clampedLevel(next)
                            }
                            onUpdate(copy)
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 9, weight: .bold))
                                .frame(width: 18, height: 18)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Slider(
                            value: Binding(
                                get: { Double(target.level) },
                                set: {
                                    var copy = target
                                    copy.level = clampedLevel(Int($0.rounded()))
                                    onUpdate(copy)
                                }
                            ),
                            in: 0...100,
                            step: 1
                        )
                        .tint(.amberAccent)
                        .frame(width: 135)

                        Button {
                            var copy = target
                            if let minTrim = lowEndTrim, target.level == 0 {
                                copy.level = minTrim
                            } else {
                                copy.level = clampedLevel(target.level + 1)
                            }
                            onUpdate(copy)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 9, weight: .bold))
                                .frame(width: 18, height: 18)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Text("\(target.level)%")
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(.amberAccent)
                            .frame(width: 34, alignment: .trailing)
                    }
                } else {
                    Toggle(target.switchedOn ? "On" : "Off", isOn: Binding(
                        get: { target.switchedOn },
                        set: {
                            var copy = target
                            copy.switchedOn = $0
                            onUpdate(copy)
                        }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            }

            Button(role: .destructive, action: onRemove) {
                Label("Remove", systemImage: "trash")
                    .font(.caption2)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.amberAccent.opacity(0.55), lineWidth: 1))
        .shadow(radius: 12)
    }
}

// MARK: - Wallbox / Keypad / Dimmer Pin

private struct KeypadPinView: View {
    let keypad: LutronKeypadDevice
    let displaySlots: [AppState.WallboxDisplaySlot]
    let displayTitle: String
    var isOccupiedSensor: Bool = false
    var isHiddenBank: Bool = false
    var isZoomedIn: Bool = false
    var showAlwaysLabel: Bool = false
    let isSelected: Bool
    let isHighlighted: Bool
    let isPulsing: Bool
    let isMirrored: Bool
    let isMirrorCandidate: Bool
    let sharedPeerTag: String?
    let hasDrift: Bool
    let behaviorColors: [Color]
    let isHovered: Bool
    let isDraggable: Bool
    let onSelect: () -> Void
    let onDragSnap: (CGSize, Bool) -> CGSize
    let onDragEnd: (CGSize, Bool) -> Void

    @State private var dragOffset: CGSize = .zero

    private var gangCount: Int { displaySlots.count }

    var body: some View {
        let isSensor = keypad.isOccupancySensor
        let isDimmerOnly = gangCount == 1 && keypad.isWallDimmer && !keypad.isPrimaryKeypad
        let isActive = isSelected || isHovered || isHighlighted || isPulsing || isMirrorCandidate || sharedPeerTag != nil || hasDrift
        let baseAccent: Color = isSensor ? (isOccupiedSensor ? .green : .teal) : (isDimmerOnly ? .green : .cyan)
        let bodyFill: Color = {
            if isSelected { return baseAccent }
            if isSensor && isOccupiedSensor { return Color.green.opacity(0.28) }
            if sharedPeerTag != nil { return Color.purple.opacity(0.45) }
            if isHighlighted { return baseAccent.opacity(0.32) }
            return isActive ? Color(red: 0.16, green: 0.21, blue: 0.28) : Color(red: 0.12, green: 0.15, blue: 0.20).opacity(0.85)
        }()
        let bodyStroke: Color = {
            if isSelected { return Color.white }
            if sharedPeerTag != nil { return Color.purple }
            if isHighlighted || isMirrored || isOccupiedSensor { return baseAccent }
            if isDraggable { return Color.amberAccent.opacity(0.75) }
            return baseAccent.opacity(isActive ? 0.80 : 0.42)
        }()
        let strokeW: CGFloat = (isSelected || sharedPeerTag != nil || isMirrorCandidate) ? 2.0 : (isActive || isOccupiedSensor ? 1.2 : 0.85)
        let barCount = min(4, max(2, keypad.programmedButtons.count))
        let barColor: Color = isSelected ? Color.black.opacity(0.75) : Color.white.opacity(isActive ? 0.80 : 0.45)
        let shadowColor: Color = isActive ? baseAccent.opacity(0.45) : Color.clear

        ZStack {
            if isPulsing {
                let pulseRingColor: Color = isMirrorCandidate ? Color.cyan : Color.cyan.opacity(0.85)
                let pulseFill: Color = isMirrorCandidate ? Color.cyan.opacity(0.16) : Color.clear
                Circle()
                    .stroke(pulseRingColor, lineWidth: isMirrorCandidate ? 3 : 2.2)
                    .frame(width: isMirrorCandidate ? 44 : 36, height: isMirrorCandidate ? 44 : 36)
                    .background(pulseFill, in: Circle())
                    .allowsHitTesting(false)
            }

            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    if isSensor {
                        let dia: CGFloat = isActive ? 18 : (isZoomedIn ? 14 : 10)
                        Circle()
                            .fill(bodyFill)
                            .frame(width: dia, height: dia)
                            .overlay(Circle().stroke(bodyStroke, lineWidth: strokeW))
                            .overlay(
                                Image(systemName: "figure.walk.motion")
                                    .font(.system(size: isActive ? 8.5 : (isZoomedIn ? 7 : 5.5), weight: .bold))
                                    .foregroundStyle(isSelected ? Color.black : (isOccupiedSensor ? Color.green : Color.white.opacity(isActive ? 0.92 : 0.60)))
                            )
                            .shadow(color: shadowColor, radius: isActive ? 4 : 0)
                    } else if gangCount > 1 {
                        // Sleek horizontal Multi-Gang Wallplate showing each slot side-by-side!
                        let slotW: CGFloat = isActive ? 8 : (isZoomedIn ? 6 : 4)
                        let slotH: CGFloat = isActive ? 16 : (isZoomedIn ? 11.5 : 7.5)
                        let padH: CGFloat = isActive ? 4 : (isZoomedIn ? 3 : 2.2)
                        let padV: CGFloat = isActive ? 3.5 : (isZoomedIn ? 2.5 : 1.8)
                        HStack(spacing: isActive ? 2.5 : 1.8) {
                            ForEach(displaySlots) { slot in
                                let slotFill: Color = {
                                    switch slot {
                                    case .rf(let dev):
                                        let isKpSlot = dev.isPrimaryKeypad && !dev.isOccupancySensor
                                        return isSelected
                                            ? Color.black.opacity(0.65)
                                            : (isKpSlot ? Color.cyan.opacity(isActive ? 0.85 : 0.65) : Color.green.opacity(isActive ? 0.85 : 0.60))
                                    case .passive(let p):
                                        if p.kind == .wiredCompanion {
                                            return isSelected ? Color.black.opacity(0.45) : Color.green.opacity(isActive ? 0.50 : 0.35)
                                        }
                                        return Color.white.opacity(isActive ? 0.20 : 0.14)
                                    }
                                }()
                                RoundedRectangle(cornerRadius: 1.4)
                                    .fill(slotFill)
                                    .frame(width: slotW, height: slotH)
                            }
                        }
                        .padding(.horizontal, padH)
                        .padding(.vertical, padV)
                        .background(bodyFill, in: RoundedRectangle(cornerRadius: isActive ? 4.5 : 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: isActive ? 4.5 : 3)
                                .stroke(
                                    bodyStroke,
                                    style: isHiddenBank && !isActive
                                        ? StrokeStyle(lineWidth: 0.9, dash: [2.5, 2])
                                        : StrokeStyle(lineWidth: strokeW)
                                )
                        )
                        .shadow(color: shadowColor, radius: isActive ? 5 : 0)
                    } else {
                        let w: CGFloat = isActive ? (isDimmerOnly ? 14 : 18) : (isDimmerOnly ? 9 : 11)
                        let h: CGFloat = isActive ? 22 : 13
                        RoundedRectangle(cornerRadius: isActive ? 4 : 2.5)
                            .fill(bodyFill)
                            .frame(width: w, height: h)
                            .overlay(
                                RoundedRectangle(cornerRadius: isActive ? 4 : 2.5)
                                    .stroke(bodyStroke, lineWidth: strokeW)
                            )
                            .overlay {
                                if isActive {
                                    if isDimmerOnly {
                                        RoundedRectangle(cornerRadius: 1.5)
                                            .fill(barColor)
                                            .frame(width: 5, height: 10)
                                    } else {
                                        VStack(spacing: 2.0) {
                                            ForEach(0..<barCount, id: \.self) { _ in
                                                Capsule()
                                                    .fill(barColor)
                                                    .frame(width: 9, height: 1.8)
                                            }
                                        }
                                    }
                                } else {
                                    // Subtle architectural tick when idle
                                    Capsule()
                                        .fill(barColor)
                                        .frame(width: isDimmerOnly ? 3 : 5, height: isDimmerOnly ? 5 : 1.5)
                                }
                            }
                            .shadow(color: shadowColor, radius: isActive ? 5 : 0)
                    }

                    if hasDrift {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 7, height: 7)
                            .overlay(Circle().stroke(Color.black, lineWidth: 1))
                            .offset(x: 3, y: -3)
                    } else if isActive && isMirrored {
                        Text("∞")
                            .font(.system(size: 7.5, weight: .black))
                            .foregroundStyle(.black)
                            .frame(width: 10, height: 10)
                            .background(Color.cyan, in: Circle())
                            .offset(x: 4, y: -4)
                    } else if isActive && gangCount > 1 {
                        Text("\(gangCount)g")
                            .font(.system(size: 6.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 3)
                            .background(Color.black.opacity(0.85), in: Capsule())
                            .offset(x: 5, y: -4)
                    } else if isActive, let firstColor = behaviorColors.first {
                        Circle()
                            .fill(firstColor)
                            .frame(width: 6.5, height: 6.5)
                            .overlay(Circle().stroke(Color.black, lineWidth: 1))
                            .offset(x: 3, y: -3)
                    }
                }
                .opacity(isActive ? 1.0 : (isHiddenBank ? 0.34 : 0.72))

                if let tag = sharedPeerTag {
                    Text(tag)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.purple.opacity(0.90), in: Capsule())
                        .fixedSize()
                } else if showAlwaysLabel || isHovered || isSelected || isHighlighted || isPulsing || isMirrorCandidate {
                    Text(isMirrorCandidate ? "Link: \(displayTitle)" : displayTitle)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.85), in: Capsule())
                        .overlay(Capsule().stroke(baseAccent.opacity(0.55), lineWidth: 0.7))
                        .fixedSize()
                }
            }
        }
        .offset(dragOffset)
        .animation(.easeOut(duration: 0.14), value: isActive)
        .onTapGesture { onSelect() }
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { val in
                    guard isDraggable else { return }
                    let bypass = NSEvent.modifierFlags.contains(.option)
                    dragOffset = onDragSnap(val.translation, bypass)
                }
                .onEnded { val in
                    guard isDraggable else { return }
                    let bypass = NSEvent.modifierFlags.contains(.option)
                    let tr = val.translation
                    dragOffset = .zero
                    onDragEnd(tr, bypass)
                },
            including: isDraggable ? .all : .subviews
        )
    }
}

private struct ScrollWheelZoomMonitor: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.start(in: view, onScroll: onScroll)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private var monitor: Any?
        func start(in view: NSView, onScroll: @escaping (CGFloat) -> Void) {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak view] event in
                guard let view, let win = view.window, event.window === win else { return event }
                let locInView = view.convert(event.locationInWindow, from: nil)
                guard view.bounds.contains(locInView) else { return event }
                if abs(event.scrollingDeltaY) > 0.5 && (event.modifierFlags.contains(.command) || event.hasPreciseScrollingDeltas == false) {
                    onScroll(event.scrollingDeltaY)
                    return nil
                }
                return event
            }
        }
        deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}

extension Color {
    static let amberAccent = Color(red: 0.98, green: 0.72, blue: 0.22)
}

extension ShapeStyle where Self == Color {
    static var amberAccent: Color { Color.amberAccent }
}
