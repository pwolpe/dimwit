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

            ZStack {
                Color(red: 0.085, green: 0.095, blue: 0.115)
                    .ignoresSafeArea()

                // 1. Hardware-accelerated SwiftUI Canvas for architecture, LED strips, circuits, bridges & beams
                Canvas { ctx, _ in
                    drawGrid(in: &ctx, t: transform)
                    drawRooms(in: &ctx, t: transform)
                    drawFixtures(in: &ctx, t: transform)
                    drawWalls(in: &ctx, t: transform)
                    if showLabels {
                        drawRoomLabels(in: &ctx, t: transform)
                    }
                    drawLEDStrips(in: &ctx, t: transform)
                    drawSharedCircuitLoops(in: &ctx, t: transform)
                    if appState.showCircuitsOverlay {
                        drawHardwiredCircuits(in: &ctx, t: transform)
                    }
                    drawMirrorBridges(in: &ctx, t: transform)
                    drawLinkedLightBridges(in: &ctx, t: transform)
                    drawSharedSceneArcs(in: &ctx, t: transform)
                    drawConnectionBeams(in: &ctx, t: transform)
                    drawLinearPlacementPreview(in: &ctx, t: transform)
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    let planPt = transform.toPlan(location)
                    if let pm = appState.photoMapperSession, pm.currentItem?.selectedWallboxId != nil {
                        appState.placeCurrentPhotoMapperItem(at: planPt)
                    } else if let target = appState.placementTarget {
                        appState.placePin(for: target, at: planPt)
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
                    let displayLabel = appState.lightDisplayName(for: zone)

                    ForEach(zFixtures) { fx in
                        let screenPt = transform.toScreen(fx.midpoint)
                        let paintSession = appState.paintingSession
                        let paintedTarget = paintSession?.targetsByZone[zone.href]
                        let isPainting = paintSession != nil
                        let displayLevel: Int = {
                            if let pt = paintedTarget {
                                return pt.kind == .dimmed ? pt.level : (pt.switchedOn ? 100 : 0)
                            }
                            return isPainting ? 0 : (appState.zoneLevels[zone.href] ?? 0)
                        }()
                        let highlightLabel: String? = {
                            if let pt = paintedTarget {
                                return pt.kind == .dimmed ? "\(pt.level)%" : (pt.switchedOn ? "On" : "Off")
                            }
                            if isPainting { return nil }
                            return appState.highlightedZones[zone.href]
                        }()

                        FixturePinView(
                            zone: zone,
                            displayName: displayLabel,
                            fixture: fx,
                            level: displayLevel,
                            isSelected: isPainting
                                ? (paintSession?.focusedZoneHref.map { appState.primaryZoneHref(for: $0) } == primaryHref)
                                : (appState.selection == .zone(primaryHref) || appState.isLocatingZone(primaryHref)),
                            isLinkedLight: isLinkedLight,
                            isLinkCandidate: isLightLinkCandidate,
                            isPaintingMode: isPainting,
                            isIncludedInPaint: paintedTarget != nil,
                            paintAccent: paintSession?.accentColor ?? .amberAccent,
                            highlightTarget: highlightLabel,
                            isHovered: hoveredZoneHref == zone.href,
                            previewImage: appState.preferredPreviewImage(for: primaryHref)?.image,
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
                            onDragEnd: { translation in
                                let finalScreen = CGPoint(x: screenPt.x + translation.width, y: screenPt.y + translation.height)
                                let newPlanPt = transform.toPlan(finalScreen)
                                appState.moveFixture(zoneHref: zone.href, fixtureId: fx.id, to: newPlanPt)
                            }
                        )
                        .position(screenPt)
                        .onHover { hoveredZoneHref = $0 ? zone.href : nil }

                        // Draggable start & end handles for selected LED strips
                        if fx.kind.isLinear && appState.selection == .zone(primaryHref), let endPt = fx.endPoint {
                            let startScreen = transform.toScreen(fx.point)
                            let endScreen = transform.toScreen(endPt)
                            StripEndpointHandle(
                                onDragEnd: { tr in
                                    let finalPt = CGPoint(x: startScreen.x + tr.width, y: startScreen.y + tr.height)
                                    appState.moveFixtureEndpoint(zoneHref: zone.href, fixtureId: fx.id, isStart: true, to: transform.toPlan(finalPt))
                                }
                            )
                            .position(startScreen)

                            StripEndpointHandle(
                                onDragEnd: { tr in
                                    let finalPt = CGPoint(x: endScreen.x + tr.width, y: endScreen.y + tr.height)
                                    appState.moveFixtureEndpoint(zoneHref: zone.href, fixtureId: fx.id, isStart: false, to: transform.toPlan(finalPt))
                                }
                            )
                            .position(endScreen)
                        }
                    }
                }

                // 3. Placed Wall Control Pins (Keypads, Picos & Maestro Wall Dimmers!)
                let mirrorCandidates: Set<String> = {
                    guard let src = appState.mirrorPickSourceHref else { return [] }
                    return Set(appState.compatibleMirrorCandidates(for: src).map(\.href))
                }()
                let peerTags = appState.sharedScenePeerTags

                ForEach(appState.allWallControls) { keypad in
                    if let pin = appState.userStore.keypadPins[keypad.href] {
                        let screenPt = transform.toScreen(pin.point)
                        let behaviorColors = linkedBehaviorColors(for: keypad)
                        let hasDrift = keypadHasDrift(keypad)
                        let isMirrored = appState.mirrorGroup(for: keypad.href) != nil
                        let isMirrorCandidate = mirrorCandidates.contains(keypad.href)
                        let sharedTag = peerTags[keypad.href]
                        let gangCount = appState.wallboxSiblings(for: keypad).count

                        KeypadPinView(
                            keypad: keypad,
                            displayTitle: appState.displayName(for: keypad),
                            gangCount: gangCount,
                            isOccupiedSensor: keypad.isOccupancySensor && appState.isOccupied(keypad),
                            isSelected: appState.selection == .keypad(keypad.href),
                            isHighlighted: appState.highlightedKeypads.contains(keypad.href),
                            isPulsing: appState.lastPressedKeypadHref == keypad.href || isMirrorCandidate || appState.isLocatingDevice(keypad.href),
                            isMirrored: isMirrored,
                            isMirrorCandidate: isMirrorCandidate,
                            sharedPeerTag: sharedTag,
                            hasDrift: hasDrift,
                            behaviorColors: behaviorColors,
                            isHovered: hoveredKeypadHref == keypad.href,
                            previewImage: appState.preferredPreviewImage(for: keypad.href)?.image,
                            onSelect: {
                                if let src = appState.mirrorPickSourceHref, isMirrorCandidate {
                                    appState.requestMirrorLink(sourceHref: src, targetHref: keypad.href)
                                } else {
                                    appState.selection = .keypad(keypad.href)
                                    appState.selectedButtonHref = nil
                                }
                            },
                            onDragEnd: { translation in
                                let finalScreen = CGPoint(x: screenPt.x + translation.width, y: screenPt.y + translation.height)
                                let newPlanPt = transform.toPlan(finalScreen)
                                appState.moveKeypadPin(keypad.href, to: newPlanPt)
                            }
                        )
                        .position(screenPt)
                        .onHover { hoveredKeypadHref = $0 ? keypad.href : nil }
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

                // 4c. Placement Mode Banner (supports both point fixtures & 2-click linear LED strips!)
                if let target = appState.placementTarget {
                    VStack {
                        HStack(spacing: 10) {
                            Image(systemName: "mappin.and.ellipse")
                                .foregroundStyle(.amberAccent)
                            if case .fixture(_, let kind) = target, kind.isLinear {
                                Text(appState.linearDrawStart == nil
                                     ? "Click **start point** of **\(placementLabel(for: target))** LED strip"
                                     : "Now click **end point** of **\(placementLabel(for: target))** LED strip")
                                    .font(.callout)
                            } else {
                                Text("Click on the floor plan to place **\(placementLabel(for: target))**")
                                    .font(.callout)
                            }
                            Button("Cancel") {
                                appState.placementTarget = nil
                                appState.linearDrawStart = nil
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
                }

                // 5. Floating Bottom HUD Controls (Zoom / Fit / Grid / Labels / Hardwired Circuits)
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
                                withAnimation(.snappy(duration: 0.2)) {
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

                            Toggle(isOn: $state.showCircuitsOverlay) {
                                Label("Circuits", systemImage: "bolt.horizontal.fill")
                                    .font(.caption2.weight(.medium))
                            }
                            .toggleStyle(.button)
                            .buttonStyle(.borderless)
                            .foregroundStyle(appState.showCircuitsOverlay ? Color.green : Color.secondary)
                            .help("Show hardwired wallbox → local load circuits")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))

                        Spacer()

                        HStack(spacing: 12) {
                            Label("\(appState.totalPlacedZoneCount)/\(appState.displayZones.count) Lights", systemImage: "lightbulb.fill")
                                .foregroundStyle(.amberAccent)
                            Label("\(appState.userStore.keypadPins.count)/\(appState.allWallControls.count) Keypads & Switches", systemImage: "rectangle.grid.1x2.fill")
                                .foregroundStyle(.cyan)
                        }
                        .font(.caption)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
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
                    appState.linearDrawStart = nil
                } else {
                    appState.selection = .none
                    appState.selectedButtonHref = nil
                }
            }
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

    private func drawRooms(in ctx: inout GraphicsContext, t: PlanTransform) {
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

        for room in appState.apartment.rooms {
            let pts = room.cgPolygon.map { t.toScreen($0) }
            guard pts.count >= 3 else { continue }
            var path = Path()
            path.move(to: pts[0])
            for pt in pts.dropFirst() { path.addLine(to: pt) }
            path.closeSubpath()

            ctx.fill(path, with: .color(roomFillColor(room.category)))

            // Living blueprint glow: softly illuminate rooms based on real-time RA3 brightness & occupancy!
            let live = appState.roomLiveBrightness(forFloorPlanRoom: room.id)
            if live.anyOn {
                let glowAlpha = 0.06 + live.brightness * 0.22
                ctx.fill(path, with: .color(Color.amberAccent.opacity(glowAlpha)))
            }
            if live.isOccupied {
                ctx.fill(path, with: .color(Color.green.opacity(0.08)))
            }

            let isRoomSelected = selectedRoomId.map {
                (appState.userStore.floorPlanRoomLinks[room.id] ?? []).contains($0)
            } ?? false

            if isRoomSelected {
                ctx.stroke(path, with: .color(Color.cyan.opacity(0.85)), lineWidth: 2.0)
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
            let fontSize = max(8.0, min(12.0, t.scale * 0.68))
            let labelOpacity: Double = room.category == "core" ? 0.22 : (live.anyOn ? 0.72 : 0.36)
            let resolved = ctx.resolve(
                Text(title)
                    .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(labelOpacity))
            )
            ctx.draw(resolved, at: pt, anchor: .center)

            if live.anyOn && t.scale > 8 {
                let sub = ctx.resolve(
                    Text("\(live.avgPercent)%")
                        .font(.system(size: max(7.5, fontSize - 1.5), weight: .bold, design: .rounded))
                        .foregroundStyle(Color.amberAccent.opacity(0.88))
                )
                ctx.draw(sub, at: CGPoint(x: pt.x, y: pt.y + fontSize + 2), anchor: .center)
            }
        }
    }

    /// Draws glowing linear LED strips / cove / tape light runs directly on the blueprint.
    private func drawLEDStrips(in ctx: inout GraphicsContext, t: PlanTransform) {
        let paintSess = appState.paintingSession
        for zone in appState.zones {
            let fixtures = appState.fixtures(for: zone.href).filter { $0.kind.isLinear && $0.endPoint != nil }
            guard !fixtures.isEmpty else { continue }

            let paintedTarget = paintSess?.targetsByZone[zone.href]
            let lvl: Int = {
                if let pt = paintedTarget { return pt.kind == .dimmed ? pt.level : (pt.switchedOn ? 100 : 0) }
                if paintSess != nil { return 0 }
                return appState.zoneLevels[zone.href] ?? 0
            }()
            let isOn = lvl > 0
            let intensity = Double(lvl) / 100.0
            let isSelected = appState.selection == .zone(zone.href) || hoveredZoneHref == zone.href || paintedTarget != nil
            let stripColor: Color = (paintedTarget != nil ? paintSess?.accentColor : nil) ?? .amberAccent

            for fx in fixtures {
                guard let endPt = fx.endPoint else { continue }
                let p1 = t.toScreen(fx.point)
                let p2 = t.toScreen(endPt)
                var line = Path()
                line.move(to: p1)
                line.addLine(to: p2)

                if isOn {
                    ctx.stroke(
                        line,
                        with: .color(stripColor.opacity(0.32 * intensity + 0.14)),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )
                    ctx.stroke(
                        line,
                        with: .color(stripColor.opacity(0.95)),
                        style: StrokeStyle(lineWidth: isSelected ? 4.5 : 3.5, lineCap: .round)
                    )
                } else {
                    ctx.stroke(
                        line,
                        with: .color(Color.white.opacity(isSelected ? 0.55 : 0.22)),
                        style: StrokeStyle(lineWidth: 3.0, lineCap: .round, dash: [4, 3])
                    )
                }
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

    /// Draws hardwired local-load lines (Wallbox/Dimmer -> LocalZone fixtures) when Circuits overlay is toggled ON.
    private func drawHardwiredCircuits(in ctx: inout GraphicsContext, t: PlanTransform) {
        for ctrl in appState.allWallControls where !ctrl.localZoneHrefs.isEmpty {
            guard let pin = appState.userStore.keypadPins[ctrl.href] else { continue }
            let srcPt = t.toScreen(pin.point)
            for zHref in ctrl.localZoneHrefs {
                for fx in appState.fixtures(for: zHref) {
                    let dstPt = t.toScreen(fx.midpoint)
                    var path = Path()
                    path.move(to: srcPt)
                    path.addLine(to: dstPt)
                    ctx.stroke(
                        path,
                        with: .color(Color.green.opacity(0.62)),
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [3, 3])
                    )
                }
            }
        }
    }

    private func drawLinearPlacementPreview(in ctx: inout GraphicsContext, t: PlanTransform) {
        guard let start = appState.linearDrawStart else { return }
        let pt = t.toScreen(start)
        let r = CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12)
        ctx.fill(Path(ellipseIn: r), with: .color(.amberAccent))
        ctx.stroke(Path(ellipseIn: r.insetBy(dx: -4, dy: -4)), with: .color(Color.amberAccent.opacity(0.6)), lineWidth: 2)
    }

    private func drawMirrorBridges(in ctx: inout GraphicsContext, t: PlanTransform) {
        for group in appState.userStore.mirrorGroups {
            let pts: [CGPoint] = group.keypadHrefs.compactMap { href in
                appState.userStore.keypadPins[href].map { t.toScreen($0.point) }
            }
            guard pts.count >= 2 else { continue }

            let isGroupActive: Bool = {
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

// MARK: - Architectural Fixture Pin (Downlight / Monopoint / Sconce / Pendant / LED Strip / Lamp / Fan)

private struct FixturePinView: View {
    let zone: LutronZone
    let displayName: String
    let fixture: ZoneFixture
    let level: Int
    let isSelected: Bool
    let isLinkedLight: Bool
    let isLinkCandidate: Bool
    let isPaintingMode: Bool
    let isIncludedInPaint: Bool
    let paintAccent: Color
    let highlightTarget: String?
    let isHovered: Bool
    let previewImage: NSImage?
    let onSelect: () -> Void
    let onDoubleTap: () -> Void
    let onDragEnd: (CGSize) -> Void

    @State private var dragOffset: CGSize = .zero

    var body: some View {
        let intensity = Double(level) / 100.0
        let isOn = level > 0
        let isHighlighted = highlightTarget != nil
        let glowColor: Color = (isPaintingMode && isIncludedInPaint) ? paintAccent : .amberAccent
        let dimmedForPaint = isPaintingMode && !isIncludedInPaint

        ZStack {
            if isLinkCandidate {
                Circle()
                    .stroke(Color.amberAccent, lineWidth: 2.8)
                    .frame(width: 42, height: 42)
                    .background(Color.amberAccent.opacity(0.16), in: Circle())
                    .allowsHitTesting(false)
            }

            // Directional sconce wall-wash OR radial ceiling glow
            if isOn && !fixture.kind.isLinear {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                glowColor.opacity(0.45 * intensity + 0.14),
                                glowColor.opacity(0.0)
                            ],
                            center: fixture.kind == .sconce ? .bottom : .center,
                            startRadius: 2,
                            endRadius: 24 + CGFloat(intensity) * 14
                        )
                    )
                    .frame(width: 64, height: 64)
                    .rotationEffect(.degrees(fixture.angleDeg))
                    .allowsHitTesting(false)
            }

            VStack(spacing: 3) {
                // Floating Illustration / Real Photo thumbnail on hover!
                if isHovered, let img = previewImage {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 78, height: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(glowColor.opacity(0.8), lineWidth: 1.2))
                        .shadow(color: .black.opacity(0.55), radius: 8)
                }

                ZStack(alignment: .topTrailing) {
                    fixtureSymbol(isOn: isOn, glowColor: glowColor, isHighlighted: isHighlighted)
                        .opacity(dimmedForPaint ? 0.35 : 1.0)
                    if isLinkedLight {
                        Text("∞")
                            .font(.system(size: 7.5, weight: .black))
                            .foregroundStyle(.black)
                            .frame(width: 11, height: 11)
                            .background(Color.amberAccent, in: Circle())
                            .offset(x: 5, y: -5)
                    }
                }

                if isHovered || isSelected || isHighlighted || isLinkCandidate || (isPaintingMode && isIncludedInPaint) {
                    HStack(spacing: 3) {
                        Text(isLinkCandidate ? "Link: \(displayName)" : displayName)
                            .lineLimit(1)
                        if let tgt = highlightTarget, !isSelected {
                            Text(isPaintingMode ? tgt : "→ \(tgt)")
                                .foregroundStyle(glowColor)
                                .fontWeight(.bold)
                        } else if isPaintingMode && !isIncludedInPaint {
                            Text("+ Add")
                                .foregroundStyle(.cyan)
                                .fontWeight(.bold)
                        } else {
                            Text("\(level)%")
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
        .onTapGesture(count: 2) { onDoubleTap() }
        .onTapGesture(count: 1) { onSelect() }
        .gesture(
            DragGesture(minimumDistance: 5)
                .onChanged { val in dragOffset = val.translation }
                .onEnded { val in
                    let tr = val.translation
                    dragOffset = .zero
                    onDragEnd(tr)
                }
        )
    }

    @ViewBuilder
    private func fixtureSymbol(isOn: Bool, glowColor: Color, isHighlighted: Bool) -> some View {
        let baseFill: Color = isOn ? glowColor : Color(red: 0.22, green: 0.25, blue: 0.31)
        let borderCol: Color = isSelected ? .white : (isHighlighted ? glowColor : Color.white.opacity(0.38))
        let bw: CGFloat = isSelected ? 2.4 : (isHighlighted ? 2.0 : 1.0)

        switch fixture.kind {
        case .sconce:
            // Directional half-circle wall sconce rotated by angleDeg
            ZStack {
                Circle()
                    .trim(from: 0.0, to: 0.5)
                    .fill(baseFill)
                    .frame(width: isSelected ? 22 : 18, height: isSelected ? 22 : 18)
                    .overlay(Circle().trim(from: 0.0, to: 0.5).stroke(borderCol, lineWidth: bw))
                Rectangle()
                    .fill(borderCol)
                    .frame(width: isSelected ? 22 : 18, height: 2)
            }
            .rotationEffect(.degrees(fixture.angleDeg))

        case .monopoint:
            // Directional spotlight ring + tiny arrow nose
            ZStack {
                Circle()
                    .fill(baseFill)
                    .frame(width: isSelected ? 20 : 16, height: isSelected ? 20 : 16)
                    .overlay(Circle().stroke(borderCol, lineWidth: bw))
                Image(systemName: "arrowtriangle.up.fill")
                    .font(.system(size: 7))
                    .foregroundStyle(isOn ? Color.black.opacity(0.8) : Color.white.opacity(0.65))
                    .offset(y: -1)
            }
            .rotationEffect(.degrees(fixture.angleDeg))

        case .pendant:
            ZStack {
                Circle()
                    .fill(baseFill)
                    .frame(width: isSelected ? 24 : 20, height: isSelected ? 24 : 20)
                    .overlay(Circle().stroke(borderCol, lineWidth: bw))
                Image(systemName: "sparkle")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(isOn ? Color.black.opacity(0.85) : Color.white.opacity(0.6))
            }

        case .ledStrip:
            // Sleek midpoint badge for linear strip
            Capsule()
                .fill(baseFill)
                .frame(width: isSelected ? 20 : 15, height: isSelected ? 10 : 8)
                .overlay(Capsule().stroke(borderCol, lineWidth: bw))

        case .downlight:
            // Architectural recessed ceiling can (double ring)
            ZStack {
                Circle()
                    .fill(baseFill)
                    .frame(width: isSelected ? 20 : 16, height: isSelected ? 20 : 16)
                    .overlay(Circle().stroke(borderCol, lineWidth: bw))
                Circle()
                    .stroke(isOn ? Color.black.opacity(0.35) : Color.white.opacity(0.35), lineWidth: 1)
                    .frame(width: isSelected ? 11 : 8.5, height: isSelected ? 11 : 8.5)
            }

        default:
            ZStack {
                Circle()
                    .fill(baseFill)
                    .frame(width: isSelected ? 22 : 18, height: isSelected ? 22 : 18)
                    .overlay(Circle().stroke(borderCol, lineWidth: bw))
                Image(systemName: fixture.kind.symbol)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isOn ? Color.black.opacity(0.85) : Color.white.opacity(0.6))
            }
        }
    }
}

private struct StripEndpointHandle: View {
    let onDragEnd: (CGSize) -> Void
    @State private var dragOffset: CGSize = .zero

    var body: some View {
        Circle()
            .fill(Color.white)
            .frame(width: 10, height: 10)
            .overlay(Circle().stroke(Color.amberAccent, lineWidth: 2))
            .offset(dragOffset)
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { dragOffset = $0.translation }
                    .onEnded { val in
                        let tr = val.translation
                        dragOffset = .zero
                        onDragEnd(tr)
                    }
            )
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
    let displayTitle: String
    let gangCount: Int
    var isOccupiedSensor: Bool = false
    let isSelected: Bool
    let isHighlighted: Bool
    let isPulsing: Bool
    let isMirrored: Bool
    let isMirrorCandidate: Bool
    let sharedPeerTag: String?
    let hasDrift: Bool
    let behaviorColors: [Color]
    let isHovered: Bool
    let previewImage: NSImage?
    let onSelect: () -> Void
    let onDragEnd: (CGSize) -> Void

    @State private var dragOffset: CGSize = .zero

    var body: some View {
        let isSensor = keypad.isOccupancySensor
        let isDimmerOnly = keypad.isWallDimmer && !keypad.isPrimaryKeypad
        let isActive = isSelected || isHovered || isHighlighted || isPulsing || isMirrorCandidate || sharedPeerTag != nil || isOccupiedSensor || hasDrift
        let baseAccent: Color = isSensor ? (isOccupiedSensor ? .green : .teal) : (isDimmerOnly ? .green : .cyan)
        let bodyFill: Color = {
            if isSelected { return baseAccent }
            if isSensor && isOccupiedSensor { return Color.green.opacity(0.35) }
            if sharedPeerTag != nil { return Color.purple.opacity(0.45) }
            if isHighlighted { return baseAccent.opacity(0.32) }
            return isActive ? Color(red: 0.16, green: 0.21, blue: 0.28) : Color(red: 0.12, green: 0.15, blue: 0.20).opacity(0.85)
        }()
        let bodyStroke: Color = {
            if isSelected { return Color.white }
            if sharedPeerTag != nil { return Color.purple }
            if isHighlighted || isMirrored || isOccupiedSensor { return baseAccent }
            return baseAccent.opacity(isActive ? 0.80 : 0.48)
        }()
        let strokeW: CGFloat = (isSelected || sharedPeerTag != nil || isMirrorCandidate || isOccupiedSensor) ? 2.0 : (isActive ? 1.3 : 0.9)
        let barCount = min(4, max(2, keypad.programmedButtons.count))
        let barColor: Color = isSelected ? Color.black.opacity(0.75) : Color.white.opacity(isActive ? 0.80 : 0.45)
        let shadowColor: Color = isActive ? baseAccent.opacity(0.50) : Color.clear

        ZStack {
            if isPulsing || isOccupiedSensor {
                let pulseRingColor: Color = isOccupiedSensor ? Color.green.opacity(0.85) : (isMirrorCandidate ? Color.cyan : Color.cyan.opacity(0.85))
                let pulseFill: Color = isOccupiedSensor ? Color.green.opacity(0.16) : (isMirrorCandidate ? Color.cyan.opacity(0.16) : Color.clear)
                Circle()
                    .stroke(pulseRingColor, lineWidth: isMirrorCandidate ? 3 : 2.2)
                    .frame(width: isMirrorCandidate ? 44 : 36, height: isMirrorCandidate ? 44 : 36)
                    .background(pulseFill, in: Circle())
                    .allowsHitTesting(false)
            }

            VStack(spacing: 3) {
                if isHovered, let img = previewImage {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 78, height: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(baseAccent.opacity(0.85), lineWidth: 1.2))
                        .shadow(color: .black.opacity(0.55), radius: 8)
                }

                ZStack(alignment: .topTrailing) {
                    if isSensor {
                        let dia: CGFloat = isActive ? 20 : 12
                        Circle()
                            .fill(bodyFill)
                            .frame(width: dia, height: dia)
                            .overlay(Circle().stroke(bodyStroke, lineWidth: strokeW))
                            .overlay(
                                Image(systemName: "figure.walk.motion")
                                    .font(.system(size: isActive ? 9.5 : 6.5, weight: .bold))
                                    .foregroundStyle(isSelected ? Color.black : (isOccupiedSensor ? Color.green : Color.white.opacity(isActive ? 0.95 : 0.65)))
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
                .opacity(isActive ? 1.0 : 0.72)

                if let tag = sharedPeerTag {
                    Text(tag)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.purple.opacity(0.90), in: Capsule())
                        .fixedSize()
                } else if isHovered || isSelected || isHighlighted || isPulsing || isMirrorCandidate {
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
            DragGesture(minimumDistance: 5)
                .onChanged { val in dragOffset = val.translation }
                .onEnded { val in
                    let tr = val.translation
                    dragOffset = .zero
                    onDragEnd(tr)
                }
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
