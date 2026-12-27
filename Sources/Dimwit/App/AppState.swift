import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum WorkspaceViewMode: String, CaseIterable, Identifiable {
    case floorPlan = "Floor Plan"
    case connections = "Connections"

    var id: String { rawValue }
}

enum ControlTypeFilter: String, CaseIterable, Identifiable {
    case keypads = "Keypads"
    case dimmers = "Dimmers"
    case sensors = "Sensors"
    case all = "All"
    case seeTouch = "seeTouch"
    case sunnata = "Sunnata"
    case pico = "Pico"

    var id: String { rawValue }

    func matches(_ kp: LutronKeypadDevice) -> Bool {
        let lower = kp.deviceType.lowercased()
        switch self {
        case .keypads:  return kp.isPrimaryKeypad && !kp.isOccupancySensor
        case .dimmers:  return kp.isWallDimmer && !kp.isPrimaryKeypad
        case .sensors:  return kp.isOccupancySensor
        case .all:      return true
        case .seeTouch: return lower.contains("seetouch")
        case .sunnata:  return lower.contains("sunnata")
        case .pico:     return lower.contains("pico")
        }
    }
}

enum FloorPlanPinFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case keypads = "Keypads"
    case dimmers = "Dimmers"
    case lights = "Lights"

    var id: String { rawValue }
}

struct PendingMirrorLink: Identifiable {
    let id = UUID()
    let keypadAHref: String
    let keypadBHref: String
    let existingGroupId: UUID?
    let suggestedName: String
    let diffs: [MirrorButtonDiff]
}

struct PendingButtonLink: Identifiable {
    let id = UUID()
    let buttonHref: String
    let slot: PresetSlot
    let targetBehaviorId: UUID?       // non-nil when linking to existing Scene
    let targetPeerButtonHref: String? // non-nil when linking directly button-to-button
    let suggestedSceneName: String
    let diffs: [DriftDetail]
}

struct MirrorDriftReport: Identifiable {
    let group: KeypadMirrorGroup
    let referenceKeypad: LutronKeypadDevice
    let driftedKeypad: LutronKeypadDevice
    let diffs: [MirrorButtonDiff]

    var id: String { "\(group.id.uuidString)::\(driftedKeypad.href)" }
}

enum AppSelection: Equatable, Hashable {
    case none
    case area(String)          // areaHref
    case zone(String)          // zoneHref
    case keypad(String)        // deviceHref
    case behavior(UUID)        // LightingBehavior.id
}

enum PlacementTarget: Equatable, Hashable {
    case fixture(zoneHref: String, kind: FixtureVisualKind)
    case keypad(String)
}

struct BlueprintSnapGuide: Identifiable, Equatable {
    enum Kind: Equatable {
        case roomCenter
        case wallHug
        case alignSibling
    }
    let id = UUID()
    let kind: Kind
    let from: CGPoint
    let to: CGPoint
}

struct BlueprintSnapResult: Equatable {
    let point: CGPoint
    let guides: [BlueprintSnapGuide]
    let badge: String?
}

enum ActiveSheet: Identifiable {
    case drift
    case assistant
    case mirrorLink(PendingMirrorLink)
    case buttonLinkPicker(PendingButtonLinkPicker)
    case buttonLink(PendingButtonLink)
    case coldStartCalibration(PendingColdStartCalibration)
    case linkedLightAudit(PendingLinkedLightAudit)
    case lightbox(LightboxRequest)

    var id: String {
        switch self {
        case .drift: return "drift"
        case .assistant: return "assistant"
        case .mirrorLink(let p): return "mirror::\(p.id)"
        case .buttonLinkPicker(let p): return "picker::\(p.id)"
        case .buttonLink(let p): return "btnlink::\(p.id)"
        case .coldStartCalibration(let p): return "cold::\(p.id)"
        case .linkedLightAudit(let p): return "audit::\(p.id)"
        case .lightbox(let p): return "lightbox::\(p.id)"
        }
    }
}

struct PendingColdStartCalibration: Identifiable {
    let id = UUID()
    let zoneHref: String
    let zoneTitle: String
}

struct PendingButtonLinkPicker: Identifiable {
    let id = UUID()
    let keypadHref: String
    let buttonHref: String
    let slot: PresetSlot
}

struct LiveActivityEvent: Identifiable, Equatable {
    enum Kind: Equatable {
        case keypadPress(deviceHref: String, buttonHref: String, buttonLabel: String)
        case zoneChange(zoneHref: String, levelText: String)
        case occupancy(areaHref: String, occupied: Bool)
        case externalScene(summary: String, zoneHref: String?)
    }

    let id = UUID()
    let kind: Kind
    let title: String
    let detail: String
    let subtitle: String?
    let planPoint: CGPoint?
    let isAmber: Bool
    let timestamp: Date = Date()

    var coalesceKey: String? {
        switch kind {
        case .zoneChange(let zh, _): return "zone::\(zh)"
        default: return nil
        }
    }

    var iconName: String {
        switch kind {
        case .keypadPress: return "hand.tap.fill"
        case .zoneChange: return isAmber ? "lightbulb.fill" : "lightbulb"
        case .occupancy(_, let occ): return occ ? "figure.walk.motion" : "moon.zzz.fill"
        case .externalScene: return "sparkles"
        }
    }

    var accentColor: Color {
        switch kind {
        case .keypadPress: return .cyan
        case .zoneChange: return isAmber ? .amberAccent : .secondary
        case .occupancy(_, let occ): return occ ? .mint : .secondary
        case .externalScene: return .purple
        }
    }
}

struct LinkedLightButtonMismatch: Identifiable {
    let keypad: LutronKeypadDevice
    let button: LutronButton
    let slot: PresetSlot
    let presetHref: String
    let currentByZone: [String: String]           // zoneHref -> "55%" or "not set"
    let currentTargetsByZone: [String: BehaviorTarget]
    var proposedTarget: BehaviorTarget            // user-editable unified target to apply to all zones

    var id: String { "\(button.href)::\(slot.rawValue)" }
}

struct PendingLinkedLightAudit: Identifiable {
    let id = UUID()
    let group: LinkedLightGroup
    var mismatches: [LinkedLightButtonMismatch]
}

struct LightboxRequest: Identifiable {
    let id = UUID()
    let entityKey: String
    let title: String
    let startWithPhoto: Bool
}

struct ActiveLocateSession: Equatable {
    enum Mode: Equatable {
        case device(deviceHref: String, title: String)
        case zones(zoneHrefs: [String], title: String)
        case stepThrough(buttonTitle: String, orderedPrimaryZoneHrefs: [String], currentIndex: Int)
    }

    let mode: Mode

    var activeDeviceHref: String? {
        if case .device(let href, _) = mode { return href }
        return nil
    }

    var currentPrimaryZoneHref: String? {
        switch mode {
        case .device:
            return nil
        case .zones(let list, _):
            return list.first
        case .stepThrough(_, let list, let idx):
            guard idx >= 0, idx < list.count else { return nil }
            return list[idx]
        }
    }
}

enum BelowTrimPolicy: String, CaseIterable, Identifiable {
    case clampToTrim = "Clamp to Trim"
    case turnOff = "Turn Off"

    var id: String { rawValue }
}

struct HoverXRaySummary {
    let entityKey: String
    let title: String
    let subtitle: String
    let roleBadge: String
    let roleColorName: String // "amber", "green", "cyan", "teal"
    let electricityLine: String?
    let linkLine: String?
    let wirelessLine: String?

    // Graph overlays for live Hover X-Ray on Floor Plan
    let hardwiredPairs: [(deviceHref: String, zoneHref: String, isPrimary: Bool)]
    let wirelessPairs: [(deviceHref: String, zoneHref: String)]
    let linkedZoneHrefs: [String]
    let linkedKeypadHrefs: [String]
    let buttonPeerKeypadHrefs: [String]
    let highlightedZones: Set<String>
    let highlightedKeypads: Set<String>
}

struct ControllingButtonRef: Identifiable, Hashable {
    let keypad: LutronKeypadDevice
    let button: LutronButton
    let slot: PresetSlot
    let assignment: PresetAssignment
    let linkedBehaviorId: UUID?

    var id: String { "\(button.href)::\(slot.rawValue)::\(assignment.href)" }
}

/// A distinct room lighting combination auto-discovered across existing keypad buttons.
struct DiscoveredRoomPreset: Identifiable, Hashable {
    let id: String                  // Canonical normalized signature
    let roomId: String
    let suggestedName: String
    let targets: [BehaviorTarget]
    let sourceButtonKeys: [String]  // "\(buttonHref)::\(slot.rawValue)" (includes mirrored twins)
    let sourceBehaviorIds: [UUID]
    let sourceLabels: [String]      // Human labels, e.g. "Living · Lounge", "Entry · Foyer"
    let callerCount: Int            // Deduplicated logical caller count
}

/// A Scene or physical Button referencing a RoomPreset ("Used by" provenance).
struct RoomPresetUsage: Identifiable, Hashable {
    enum Kind: Hashable {
        case scene(UUID)
        case button(keypadHref: String, buttonHref: String, slot: PresetSlot)
    }
    let id: String
    let title: String
    let subtitle: String
    let kind: Kind
}

@MainActor
@Observable
final class AppState {
    // MARK: - Floor Plan
    var apartment: ApartmentSpec

    // MARK: - Live Lutron Topology & State
    var projectName: String = "My Home"
    var projectModifiedTimestamp: LutronTimestamp?
    var areas: [LutronArea] = []
    var zones: [LutronZone] = []
    var keypads: [LutronKeypadDevice] = []
    var assignmentsByPreset: [String: [PresetAssignment]] = [:]
    var zoneLevels: [String: Int] = [:]
    var areaOccupancy: [String: String] = [:]       // areaHref -> "Occupied" | "Unoccupied" | "Unknown"
    var sensorBattery: [String: String] = [:]       // deviceHref -> "Good" | "Low"
    var sensorAvailability: [String: String] = [:]  // deviceHref -> "Available" | ...

    // MARK: - User Store (OOP Classes, Pointers, Floor Plan Pins)
    var userStore: DimwitUserStore = DimwitUserStore()

    // MARK: - UI State
    var viewMode: WorkspaceViewMode = .floorPlan
    var connectionState: LEAPConnectionState = .disconnected
    var isSyncing: Bool = false
    var statusBanner: String?
    var lastError: String?
    var selection: AppSelection = .none
    var focusedRoomId: String?             // When non-nil, Floor Plan smoothly zooms into this room!
    var selectedButtonHref: String?
    var selectedSlot: PresetSlot = .primary
    var previewButtonHref: String?         // Hover-previewing a button's scene live on the Floor Plan!
    var previewSlot: PresetSlot = .primary
    var placementTarget: PlacementTarget?
    var liveActivityEvent: LiveActivityEvent?  // Live whimsical ripple & toast when a physical switch/light changes!
    var activityHistory: [LiveActivityEvent] = []  // Real-time feed of keypad presses, dimmer tweaks, motion sensors & scenes
    private var lastExternalBurstAt: Date = .distantPast
    var auditWarningCount: Int = 0
    var showCircuitsOverlay: Bool = false
    var isEditingFloorPlanLayout: Bool = false // Locked by default so pins cannot be bumped accidentally
    var controlFilter: ControlTypeFilter = .keypads
    var floorPlanPinFilter: FloorPlanPinFilter = .all
    var showWallDimmersInSidebar: Bool = true
    var mirrorPickSourceHref: String?      // when non-nil, compatible keypads pulse on Floor Plan!
    var lightLinkPickSourceHref: String?   // when non-nil, compatible lights pulse warm gold on Floor Plan!
    var activeSheet: ActiveSheet? = nil
    var locateSession: ActiveLocateSession?
    var photoMapperSession: PhotoMapperSession?
    var showPhantomKeypads: Bool = false

    // Single-source-of-truth convenience accessors backed by `activeSheet` (prevents SwiftUI multi-sheet collisions!)
    var showDriftSheet: Bool {
        get { if case .drift = activeSheet { return true }; return false }
        set { activeSheet = newValue ? .drift : (showDriftSheet ? nil : activeSheet) }
    }
    var showAssistantSheet: Bool {
        get { if case .assistant = activeSheet { return true }; return false }
        set { activeSheet = newValue ? .assistant : (showAssistantSheet ? nil : activeSheet) }
    }
    var pendingMirrorLink: PendingMirrorLink? {
        get { if case .mirrorLink(let v) = activeSheet { return v }; return nil }
        set { activeSheet = newValue.map { .mirrorLink($0) } ?? (pendingMirrorLink != nil ? nil : activeSheet) }
    }
    var pendingButtonLinkPicker: PendingButtonLinkPicker? {
        get { if case .buttonLinkPicker(let v) = activeSheet { return v }; return nil }
        set { activeSheet = newValue.map { .buttonLinkPicker($0) } ?? (pendingButtonLinkPicker != nil ? nil : activeSheet) }
    }
    var pendingButtonLink: PendingButtonLink? {
        get { if case .buttonLink(let v) = activeSheet { return v }; return nil }
        set { activeSheet = newValue.map { .buttonLink($0) } ?? (pendingButtonLink != nil ? nil : activeSheet) }
    }
    var pendingColdStartCalibration: PendingColdStartCalibration? {
        get { if case .coldStartCalibration(let v) = activeSheet { return v }; return nil }
        set { activeSheet = newValue.map { .coldStartCalibration($0) } ?? (pendingColdStartCalibration != nil ? nil : activeSheet) }
    }
    var pendingLinkedLightAudit: PendingLinkedLightAudit? {
        get { if case .linkedLightAudit(let v) = activeSheet { return v }; return nil }
        set { activeSheet = newValue.map { .linkedLightAudit($0) } ?? (pendingLinkedLightAudit != nil ? nil : activeSheet) }
    }
    var lightboxRequest: LightboxRequest? {
        get { if case .lightbox(let v) = activeSheet { return v }; return nil }
        set { activeSheet = newValue.map { .lightbox($0) } ?? (lightboxRequest != nil ? nil : activeSheet) }
    }
    var searchText: String = ""
    var mediaVersion: Int = 0              // Incremented on image upload/delete to refresh views immediately
    var hoveredPresetPreviewTargets: [BehaviorTarget]? = nil // Live floor-plan hover preview for Room Presets & Scenes
    var focusedRoomPresetId: UUID? = nil   // Auto-expands a specific RoomPreset when jumping from a Button/Scene

    // MARK: - Media Store
    let mediaStore: MediaStore

    // Real-time wall press pulse
    var lastPressedKeypadHref: String?
    var lastPressedButtonHref: String?
    var lastPressedTimestamp: Date?

    // MARK: - Fast O(1) Derived Indices
    private(set) var zoneByHref: [String: LutronZone] = [:]
    private(set) var keypadByHref: [String: LutronKeypadDevice] = [:]
    private(set) var buttonByHref: [String: LutronButton] = [:]
    private(set) var behaviorById: [UUID: LightingBehavior] = [:]
    private(set) var roomPresetById: [UUID: RoomPreset] = [:]
    private(set) var pointerByKey: [String: ButtonPointer] = [:] // "\(buttonHref)::\(slot)"
    private(set) var controllersByZone: [String: [ControllingButtonRef]] = [:]
    private(set) var syncStateByKey: [String: ButtonSyncState] = [:]
    private(set) var linkedLightGroupByZoneHref: [String: LinkedLightGroup] = [:]
    private(set) var cachedDisplayZones: [LutronZone] = []
    private(set) var displayZonesByRoomId: [String: [LutronZone]] = [:]

    // MARK: - Private Infrastructure
    private let persistenceQueue = DispatchQueue(label: "dimwit.persistence", qos: .utility)
    private var leapClient: LEAPClient?
    private var dimThrottleTasks: [String: Task<Void, Never>] = [:]
    private var lastDimSentAt: [String: Date] = [:]
    private var linkedGroupSuppressUntil: [UUID: Date] = [:]
    private var pulseClearTask: Task<Void, Never>?
    private var activityClearTask: Task<Void, Never>?
    private var locateTask: Task<Void, Never>?
    private var photoScanTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?
    private var locateSavedLevels: [String: Int] = [:]
    private var locateIdentifyingDeviceHref: String?

    private let appSupportDir: URL
    private let userStoreURL: URL
    private let systemCacheURL: URL
    private let localFloorPlanURL: URL
    private let localSeedAssignmentsURL: URL

    init() {
        // 1. Setup ~/Library/Application Support/Dimwit
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.appSupportDir = base.appendingPathComponent("Dimwit", isDirectory: true)
        try? FileManager.default.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
        self.userStoreURL = appSupportDir.appendingPathComponent("user_store.json")
        self.systemCacheURL = appSupportDir.appendingPathComponent("system_cache.json")
        let localFPURL = appSupportDir.appendingPathComponent("floorplan.json")
        self.localFloorPlanURL = localFPURL
        self.localSeedAssignmentsURL = appSupportDir.appendingPathComponent("assignments_cache.json")
        self.mediaStore = MediaStore(appSupportDir: appSupportDir)

        // 2. Load user's private local floorplan.json first, falling back to bundled sample_floorplan.json
        let floorplanURL: URL?
        if FileManager.default.fileExists(atPath: localFPURL.path) {
            floorplanURL = localFPURL
        } else {
            floorplanURL = Bundle.main.url(forResource: "sample_floorplan", withExtension: "json")
                ?? Bundle.module.url(forResource: "sample_floorplan", withExtension: "json")
        }
        if let url = floorplanURL,
           let data = try? Data(contentsOf: url),
           let spec = try? JSONDecoder().decode(ApartmentSpec.self, from: data) {
            self.apartment = spec
        } else {
            self.apartment = ApartmentSpec(
                name: "My Home",
                address: "",
                unit: "",
                ceilingHeight: 9.5,
                bounds: PlanBounds(minX: 0, maxX: 42, minY: 0, maxY: 32),
                rooms: [],
                walls: [],
                fixtures: []
            )
        }

        // 3. Instant disk load for frame-1 responsiveness (<5ms)
        loadLocalStoresSync()
        migrateLegacyZonePinsIfNeeded()
        rebuildIndices()
        if userStore.floorPlanRoomLinks.isEmpty && !areas.isEmpty {
            _ = autoConnectFloorPlanRooms(silent: true)
        }

        // 4. Auto-reconnect automatically whenever the Mac wakes from sleep
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.userStore.host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                await self.connectAndSync()
            }
        }

        // 4. Kick off live LEAP connection asynchronously (when configured)
        Task {
            await connectAndSync()
        }
    }

    func importFloorPlanPicker() {
        let panel = NSOpenPanel()
        panel.title = "Import Floor Plan JSON"
        panel.prompt = "Import"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let spec = try JSONDecoder().decode(ApartmentSpec.self, from: data)
            try data.write(to: localFloorPlanURL, options: .atomic)
            self.apartment = spec
            _ = autoConnectFloorPlanRooms(silent: true)
            statusBanner = "Imported floor plan '\(spec.name)'"
            clearStatusBannerSoon()
        } catch {
            lastError = "Invalid floor plan JSON: \(error.localizedDescription)"
        }
    }

    // MARK: - Computed Summaries

    var driftedPointers: [(pointer: ButtonPointer, button: LutronButton, keypad: LutronKeypadDevice, behavior: LightingBehavior, diffs: [DriftDetail])] {
        var result: [(ButtonPointer, LutronButton, LutronKeypadDevice, LightingBehavior, [DriftDetail])] = []
        for ptr in userStore.pointers {
            let state = syncStateByKey[ptr.id] ?? .unlinked
            if case .drifted(_, let diffs) = state,
               let btn = buttonByHref[ptr.buttonHref],
               let kp = keypadByHref[btn.deviceHref],
               let beh = behaviorById[ptr.behaviorId] {
                result.append((ptr, btn, kp, beh, diffs))
            }
        }
        return result
    }

    var primaryKeypads: [LutronKeypadDevice] {
        keypads.filter { kp in
            if showPhantomKeypads {
                return kp.isPrimaryKeypad || !kp.buttons.isEmpty
            }
            return kp.isPrimaryKeypad && !kp.isPhantom
        }
    }

    /// All physical controls including Keypads, Picos, Maestro Wall Dimmers/Switches, AND Occupancy Sensors.
    var allWallControls: [LutronKeypadDevice] {
        keypads.filter { kp in
            if kp.isPhantom { return showPhantomKeypads }
            return kp.isPrimaryKeypad || kp.isWallDimmer || kp.isOccupancySensor || !kp.localZoneHrefs.isEmpty
        }
    }

    func occupancyStatus(for device: LutronKeypadDevice) -> String {
        areaOccupancy[device.areaHref] ?? "Unknown"
    }

    func isOccupied(_ device: LutronKeypadDevice) -> Bool {
        occupancyStatus(for: device).lowercased() == "occupied"
    }

    /// Wall controls grouped into physical multi-gang wallboxes (RA3 stations + user custom gangs).
    var allWallboxes: [LutronWallbox] {
        var assigned = Set<String>()
        var boxes: [LutronWallbox] = []
        let ungrouped = Set(userStore.ungroupedDeviceHrefs)

        // 1. User-defined custom multi-gang wallboxes
        for custom in userStore.customWallboxGroups {
            let devs = custom.deviceHrefs.compactMap { keypadByHref[$0] }.filter { !assigned.contains($0.href) }
            guard !devs.isEmpty else { continue }
            for d in devs { assigned.insert(d.href) }
            let first = devs[0]
            boxes.append(LutronWallbox(
                id: "custom-gang::\(custom.id.uuidString)",
                name: custom.name.isEmpty ? (first.stationName.isEmpty ? first.name : first.stationName) : custom.name,
                areaHref: first.areaHref,
                areaName: first.areaName,
                devices: devs
            ))
        }

        // 2. Remaining devices grouped by RA3 controlStationHref (unless manually ungrouped)
        let remaining = allWallControls.filter { !assigned.contains($0.href) }
        let grouped = Dictionary(grouping: remaining) { kp -> String in
            if ungrouped.contains(kp.href) { return kp.href }
            return kp.controlStationHref ?? kp.href
        }
        for (boxId, devs) in grouped {
            guard let first = devs.first else { continue }
            let sortedDevs = devs.sorted { $0.name < $1.name }
            boxes.append(LutronWallbox(
                id: boxId,
                name: first.stationName.isEmpty ? first.name : first.stationName,
                areaHref: first.areaHref,
                areaName: first.areaName,
                devices: sortedDevs
            ))
        }

        return boxes.sorted { ($0.areaName, $0.name) < ($1.areaName, $1.name) }
    }

    /// Devices sharing the same physical multi-gang wallbox as the given device (ordered left-to-right).
    func wallboxSiblings(for keypad: LutronKeypadDevice) -> [LutronKeypadDevice] {
        if let custom = userStore.customWallboxGroups.first(where: { $0.deviceHrefs.contains(keypad.href) }) {
            let devs = custom.deviceHrefs.compactMap { keypadByHref[$0] }
            return devs.isEmpty ? [keypad] : devs
        }
        if userStore.ungroupedDeviceHrefs.contains(keypad.href) {
            return [keypad]
        }
        guard let stHref = keypad.controlStationHref else { return [keypad] }
        let ungrouped = Set(userStore.ungroupedDeviceHrefs)
        let customAssigned = Set(userStore.customWallboxGroups.flatMap(\.deviceHrefs))
        let sibs = allWallControls
            .filter { $0.controlStationHref == stHref && !ungrouped.contains($0.href) && !customAssigned.contains($0.href) }
            .sorted { $0.name < $1.name }
        return sibs.isEmpty ? [keypad] : sibs
    }

    /// Canonical lead device for a wallbox (prefers keypad if present, otherwise first slot).
    func gangLeadDevice(for keypad: LutronKeypadDevice) -> LutronKeypadDevice {
        let sibs = wallboxSiblings(for: keypad)
        return sibs.first(where: { $0.isPrimaryKeypad }) ?? sibs.first ?? keypad
    }

    /// Display name for a multi-gang wallbox.
    func gangDisplayName(for devices: [LutronKeypadDevice]) -> String {
        guard let first = devices.first else { return "Wallbox" }
        if let custom = userStore.customWallboxGroups.first(where: { $0.deviceHrefs.contains(first.href) }),
           !custom.name.isEmpty {
            return custom.name
        }
        if let kp = devices.first(where: { $0.isPrimaryKeypad }) {
            return displayName(for: kp)
        }
        if !first.stationName.isEmpty { return first.stationName }
        return "\(roomName(for: first)) \(devices.count)-Gang"
    }

    /// Shared floor plan pin for a device or any of its multi-gang siblings.
    func gangPin(for keypad: LutronKeypadDevice) -> PlanPin? {
        for dev in wallboxSiblings(for: keypad) {
            if let p = userStore.keypadPins[dev.href] { return p }
        }
        return nil
    }

    /// Placed wallboxes deduplicated so a 3-gang box renders as ONE clean multi-gang plate on the Floor Plan!
    struct PlacedWallboxPin: Identifiable {
        let id: String
        let devices: [LutronKeypadDevice]
        let lead: LutronKeypadDevice
        let pin: PlanPin
    }

    var placedWallboxPins: [PlacedWallboxPin] {
        var seen = Set<String>()
        var result: [PlacedWallboxPin] = []
        for ctrl in allWallControls {
            guard !seen.contains(ctrl.href) else { continue }
            let sibs = wallboxSiblings(for: ctrl)
            for s in sibs { seen.insert(s.href) }
            guard let pin = sibs.compactMap({ userStore.keypadPins[$0.href] }).first else { continue }
            let lead = sibs.first(where: { $0.isPrimaryKeypad }) ?? sibs[0]
            result.append(PlacedWallboxPin(id: lead.href, devices: sibs, lead: lead, pin: pin))
        }
        return result
    }

    struct RoomWallboxGroup: Identifiable {
        let id: String
        let lead: LutronKeypadDevice
        let devices: [LutronKeypadDevice]
    }

    enum WallboxDisplaySlot: Identifiable, Hashable {
        case rf(LutronKeypadDevice)
        case passive(PassiveWallboxSlot)

        var id: String {
            switch self {
            case .rf(let d): return d.href
            case .passive(let p): return "passive::\(p.id.uuidString)"
            }
        }
    }

    /// All non-RF passive slots (3-way companions & blank plates) sharing a physical wallplate with `devices`.
    func passiveSlots(for devices: [LutronKeypadDevice]) -> [PassiveWallboxSlot] {
        let hrefSet = Set(devices.map(\.href))
        return userStore.passiveSlots
            .filter { hrefSet.contains($0.anchorDeviceHref) }
            .sorted { $0.slotIndex < $1.slotIndex }
    }

    /// Complete left-to-right physical slot list (RF devices + passive companions/blanks) for a wallbox.
    func orderedWallboxSlots(for devices: [LutronKeypadDevice]) -> [WallboxDisplaySlot] {
        var result: [WallboxDisplaySlot] = devices.map { .rf($0) }
        for p in passiveSlots(for: devices) {
            let idx = min(max(0, p.slotIndex), result.count)
            result.insert(.passive(p), at: idx)
        }
        return result
    }

    /// All wired 3-way Maestro companions across the home that control `zoneHref`.
    func wiredCompanions(forZone zoneHref: String) -> [(slot: PassiveWallboxSlot, anchor: LutronKeypadDevice)] {
        userStore.passiveSlots.compactMap { slot in
            guard slot.kind == .wiredCompanion,
                  slot.targetZoneHref == zoneHref,
                  let anchor = keypadByHref[slot.anchorDeviceHref] else { return nil }
            return (slot, anchor)
        }
    }

    func addPassiveSlot(
        to anchorHref: String,
        kind: PassiveSlotKind,
        label: String,
        targetZoneHref: String? = nil,
        slotIndex: Int? = nil
    ) {
        let sibs = keypadByHref[anchorHref].map { wallboxSiblings(for: $0) } ?? []
        let totalExisting = orderedWallboxSlots(for: sibs).count
        let idx = slotIndex ?? totalExisting
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalLabel = cleanLabel.isEmpty ? (kind == .blankPlate ? "Blank" : "3-Way Companion") : cleanLabel
        let slot = PassiveWallboxSlot(
            anchorDeviceHref: anchorHref,
            slotIndex: idx,
            kind: kind,
            label: finalLabel,
            targetZoneHref: kind == .wiredCompanion ? targetZoneHref : nil
        )
        userStore.passiveSlots.append(slot)
        saveUserStore()
        statusBanner = "Added \(kind.rawValue) to wallbox"
        clearStatusBannerSoon()
    }

    func updatePassiveSlot(_ updated: PassiveWallboxSlot) {
        guard let idx = userStore.passiveSlots.firstIndex(where: { $0.id == updated.id }) else { return }
        userStore.passiveSlots[idx] = updated
        saveUserStore()
    }

    func removePassiveSlot(_ id: UUID) {
        userStore.passiveSlots.removeAll { $0.id == id }
        saveUserStore()
    }

    func movePassiveSlot(_ id: UUID, delta: Int, in devices: [LutronKeypadDevice]) {
        guard let idx = userStore.passiveSlots.firstIndex(where: { $0.id == id }) else { return }
        let total = max(1, orderedWallboxSlots(for: devices).count)
        let current = userStore.passiveSlots[idx].slotIndex
        let next = min(max(0, current + delta), total - 1)
        userStore.passiveSlots[idx].slotIndex = next
        saveUserStore()
    }

    /// Physical wallboxes inside a room (deduplicated so multi-gang boxes show as one clean row).
    func wallboxGroups(inRoom roomId: String) -> [RoomWallboxGroup] {
        let roomControls = allWallControls.filter { self.roomId(for: $0) == roomId && ($0.isPhantom == false || showPhantomKeypads) }
        var seen = Set<String>()
        var result: [RoomWallboxGroup] = []
        for ctrl in roomControls {
            guard !seen.contains(ctrl.href) else { continue }
            let sibs = wallboxSiblings(for: ctrl)
            for s in sibs { seen.insert(s.href) }
            let lead = sibs.first(where: { $0.isPrimaryKeypad && !$0.isOccupancySensor }) ?? sibs[0]
            result.append(RoomWallboxGroup(id: lead.href, lead: lead, devices: sibs))
        }
        return result.sorted { a, b in
            let aKp = a.devices.contains { $0.isPrimaryKeypad && !$0.isOccupancySensor }
            let bKp = b.devices.contains { $0.isPrimaryKeypad && !$0.isOccupancySensor }
            if aKp != bKp { return aKp }
            let aHid = isHiddenWallbox(a.devices)
            let bHid = isHiddenWallbox(b.devices)
            if aHid != bHid { return !aHid }
            return gangDisplayName(for: a.devices).localizedCaseInsensitiveCompare(gangDisplayName(for: b.devices)) == .orderedAscending
        }
    }

    /// Manually group two devices (or merge their gangs) into one physical multi-gang wallbox!
    func groupIntoWallbox(deviceHref: String, partnerHref: String) {
        guard deviceHref != partnerHref,
              let devA = keypadByHref[deviceHref],
              let devB = keypadByHref[partnerHref] else { return }

        let sibsA = wallboxSiblings(for: devA)
        let sibsB = wallboxSiblings(for: devB)
        var merged: [String] = []
        for h in (sibsA.map(\.href) + sibsB.map(\.href)) where !merged.contains(h) {
            merged.append(h)
        }

        // Remove any prior custom groups containing these devices
        userStore.customWallboxGroups.removeAll { grp in
            grp.deviceHrefs.contains { merged.contains($0) }
        }
        userStore.ungroupedDeviceHrefs.removeAll { merged.contains($0) }

        let name = "\(roomName(for: devA)) \(merged.count)-Gang"
        userStore.customWallboxGroups.append(CustomWallboxGroup(name: name, deviceHrefs: merged))

        // Unify their floor plan pin if either was already placed!
        if let existingPin = merged.compactMap({ userStore.keypadPins[$0] }).first {
            for h in merged { userStore.keypadPins[h] = existingPin }
        }

        saveUserStore()
        statusBanner = "Grouped \(merged.count) switches into \(name)"
        clearStatusBannerSoon()
    }

    /// Split a device out of its multi-gang wallbox into a standalone switch.
    func ungroupFromWallbox(deviceHref: String) {
        if let idx = userStore.customWallboxGroups.firstIndex(where: { $0.deviceHrefs.contains(deviceHref) }) {
            userStore.customWallboxGroups[idx].deviceHrefs.removeAll { $0 == deviceHref }
            if userStore.customWallboxGroups[idx].deviceHrefs.count < 2 {
                userStore.customWallboxGroups.remove(at: idx)
            }
        }
        if !userStore.ungroupedDeviceHrefs.contains(deviceHref) {
            userStore.ungroupedDeviceHrefs.append(deviceHref)
        }
        saveUserStore()
        statusBanner = "Removed from multi-gang wallbox"
        clearStatusBannerSoon()
    }

    /// Reorder controls left-to-right inside a multi-gang wallbox (drag-and-drop on the visual wallplate!).
    func reorderWallbox(sourceHref: String, onto targetHref: String) {
        guard sourceHref != targetHref,
              let srcDev = keypadByHref[sourceHref] else { return }
        let currentSibs = wallboxSiblings(for: srcDev)
        var orderedHrefs = currentSibs.map(\.href)
        guard let fromIdx = orderedHrefs.firstIndex(of: sourceHref),
              let toIdx = orderedHrefs.firstIndex(of: targetHref) else { return }

        let moved = orderedHrefs.remove(at: fromIdx)
        orderedHrefs.insert(moved, at: toIdx)

        let existingName = gangDisplayName(for: currentSibs)
        userStore.customWallboxGroups.removeAll { grp in
            grp.deviceHrefs.contains { orderedHrefs.contains($0) }
        }
        userStore.ungroupedDeviceHrefs.removeAll { orderedHrefs.contains($0) }
        userStore.customWallboxGroups.append(CustomWallboxGroup(name: existingName, deviceHrefs: orderedHrefs))
        saveUserStore()
    }

    func isHiddenControl(_ deviceHref: String) -> Bool {
        userStore.hiddenControlHrefs.contains(deviceHref)
    }

    func isHiddenWallbox(_ devices: [LutronKeypadDevice]) -> Bool {
        !devices.isEmpty && devices.allSatisfy { userStore.hiddenControlHrefs.contains($0.href) }
    }

    func setHiddenControl(_ hidden: Bool, for deviceHref: String) {
        let targets: [String] = keypadByHref[deviceHref].map { wallboxSiblings(for: $0).map(\.href) } ?? [deviceHref]
        if hidden {
            for h in targets where !userStore.hiddenControlHrefs.contains(h) {
                userStore.hiddenControlHrefs.append(h)
            }
        } else {
            userStore.hiddenControlHrefs.removeAll { targets.contains($0) }
        }
        saveUserStore()
    }

    /// Other controls in the same room eligible to be grouped into a multi-gang wallbox with `keypad`.
    func gangCandidates(for keypad: LutronKeypadDevice) -> [LutronKeypadDevice] {
        guard !keypad.isOccupancySensor else { return [] }
        let currentRoom = roomId(for: keypad)
        let existing = Set(wallboxSiblings(for: keypad).map(\.href))
        return allWallControls.filter { other in
            !other.isOccupancySensor
            && !existing.contains(other.href)
            && roomId(for: other) == currentRoom
        }.sorted { displayName(for: $0) < displayName(for: $1) }
    }

    /// All placed fixtures for a zone (1..N physical lights on a shared circuit).
    func fixtures(for zoneHref: String) -> [ZoneFixture] {
        userStore.zoneFixtures[zoneHref] ?? []
    }

    var totalPlacedZoneCount: Int {
        displayZones.filter { !combinedFixtures(for: $0.href).isEmpty }.count
    }

    var totalPlacedFixtureCount: Int {
        userStore.zoneFixtures.values.reduce(0) { $0 + $1.count }
    }

    var unplacedZones: [LutronZone] {
        zones.filter { fixtures(for: $0.href).isEmpty }
    }

    var unplacedKeypads: [LutronKeypadDevice] {
        allWallControls.filter { userStore.keypadPins[$0.href] == nil }
    }

    /// Unified list of visible rooms (non-hidden native RA3 Areas + custom Dimwit rooms).
    var allRooms: [DimwitRoom] {
        let hidden = Set(userStore.hiddenAreaHrefs)
        var list: [DimwitRoom] = areas
            .filter { $0.isLeaf && !hidden.contains($0.href) }
            .map { DimwitRoom(id: $0.href, name: $0.name, isNativeRA3: true) }
        list.append(contentsOf: userStore.customRooms.map {
            DimwitRoom(id: $0.id, name: $0.name, isNativeRA3: false)
        })
        return list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var hiddenNativeAreas: [LutronArea] {
        let hidden = Set(userStore.hiddenAreaHrefs)
        return areas.filter { $0.isLeaf && hidden.contains($0.href) }
    }

    func room(byId id: String) -> DimwitRoom? {
        if let a = areas.first(where: { $0.href == id }) {
            return DimwitRoom(id: a.href, name: a.name, isNativeRA3: true)
        }
        if let c = userStore.customRooms.first(where: { $0.id == id }) {
            return DimwitRoom(id: c.id, name: c.name, isNativeRA3: false)
        }
        return nil
    }

    func roomId(for zone: LutronZone) -> String {
        if let ov = userStore.zoneRoomOverrides[zone.href], room(byId: ov) != nil {
            return ov
        }
        return zone.areaHref
    }

    func roomName(for zone: LutronZone) -> String {
        let rid = roomId(for: zone)
        return room(byId: rid)?.name ?? zone.areaName
    }

    func roomId(for keypad: LutronKeypadDevice) -> String {
        if let ov = userStore.keypadRoomOverrides[keypad.href], room(byId: ov) != nil {
            return ov
        }
        return keypad.areaHref
    }

    func roomName(for keypad: LutronKeypadDevice) -> String {
        let rid = roomId(for: keypad)
        return room(byId: rid)?.name ?? keypad.areaName
    }

    /// Map of zoneHref -> target label (e.g. "36%" or "On") currently highlighted by active selection or hover preview.
    var highlightedZones: [String: String] {
        if let preview = hoveredPresetPreviewTargets, !preview.isEmpty {
            var map: [String: String] = [:]
            for t in expandLinkedLightTargets(preview) {
                map[t.zoneHref] = t.kind == .dimmed ? "\(t.level)%" : (t.switchedOn ? "On" : "Off")
            }
            return map
        }
        switch selection {
        case .none, .area:
            return [:]
        case .zone(let zHref):
            var map: [String: String] = [:]
            if let grp = linkedLightGroup(for: zHref) {
                for h in grp.zoneHrefs {
                    map[h] = "\(zoneLevels[h] ?? 0)%"
                }
            } else {
                map[zHref] = "\(zoneLevels[zHref] ?? 0)%"
            }
            return map
        case .keypad(let devHref):
            guard let kp = keypadByHref[devHref] else { return [:] }
            var map: [String: String] = [:]
            if let btnHref = selectedButtonHref, let btn = buttonByHref[btnHref], btn.deviceHref == devHref {
                let pHref = presetHref(for: btn, slot: selectedSlot)
                if let pHref {
                    for a in assignmentsByPreset[pHref] ?? [] {
                        map[a.zoneHref] = a.summaryValue
                    }
                }
            } else {
                // Only highlight directly wired local load(s) when a wallbox is selected without a specific button
                for sib in wallboxSiblings(for: kp) {
                    for lz in sib.localZoneHrefs {
                        map[lz] = "\(zoneLevels[lz] ?? 0)%"
                    }
                }
            }
            return map
        case .behavior(let behId):
            guard let beh = behaviorById[behId] else { return [:] }
            var map: [String: String] = [:]
            for t in compiledTargets(for: beh) {
                map[t.zoneHref] = t.kind == .dimmed ? "\(t.level)%" : (t.switchedOn ? "On" : "Off")
            }
            return map
        }
    }

    /// Set of keypad device hrefs highlighted by the current selection (calm: physical controls + direct links, no whole-home noise).
    var highlightedKeypads: Set<String> {
        switch selection {
        case .none, .area:
            return []
        case .keypad(let devHref):
            var set: Set<String> = [devHref]
            if let group = mirrorGroup(for: devHref) {
                for h in group.keypadHrefs { set.insert(h) }
            }
            if let btnHref = selectedButtonHref,
               let ptr = pointer(for: btnHref, slot: selectedSlot) {
                for otherPtr in userStore.pointers where otherPtr.behaviorId == ptr.behaviorId {
                    if let otherBtn = buttonByHref[otherPtr.buttonHref] {
                        set.insert(otherBtn.deviceHref)
                    }
                }
            }
            return set
        case .zone(let zHref):
            // Only highlight physical hardwired dimmers & 3-way companions — keypad scenes live cleanly in the Inspector!
            let memberHrefs = linkedLightGroup(for: zHref)?.zoneHrefs ?? [zHref]
            var set = Set<String>()
            for zh in memberHrefs {
                for ctrl in allWallControls where ctrl.localZoneHrefs.contains(zh) {
                    set.insert(ctrl.href)
                }
                for comp in wiredCompanions(forZone: zh) {
                    set.insert(comp.anchor.href)
                }
            }
            return set
        case .behavior(let behId):
            var set = Set<String>()
            for ptr in userStore.pointers where ptr.behaviorId == behId {
                if let btn = buttonByHref[ptr.buttonHref] {
                    set.insert(btn.deviceHref)
                }
            }
            return set
        }
    }

    /// Peer keypads sharing the currently selected button's Shared Scene (for violet arcs on Floor Plan).
    var sharedScenePeerTags: [String: String] {
        guard case .keypad(let devHref) = selection,
              let btnHref = selectedButtonHref,
              let ptr = pointer(for: btnHref, slot: selectedSlot),
              let beh = behaviorById[ptr.behaviorId] else {
            return [:]
        }
        var tags: [String: String] = [:]
        for otherPtr in userStore.pointers where otherPtr.behaviorId == beh.id {
            guard let otherBtn = buttonByHref[otherPtr.buttonHref],
                  otherBtn.deviceHref != devHref else { continue }
            tags[otherBtn.deviceHref] = "Btn \(otherBtn.buttonNumber) · \(beh.name)"
        }
        return tags
    }

    var totalDriftCount: Int {
        driftedPointers.count + driftedMirrorGroups.count
    }

    var driftedMirrorGroups: [MirrorDriftReport] {
        var reports: [MirrorDriftReport] = []
        for group in userStore.mirrorGroups {
            let members = group.keypadHrefs.compactMap { keypadByHref[$0] }
            guard members.count >= 2, let ref = members.first else { continue }
            for other in members.dropFirst() {
                let diffs = computeMirrorDiffs(keypadA: ref, keypadB: other)
                if !diffs.isEmpty {
                    reports.append(MirrorDriftReport(
                        group: group,
                        referenceKeypad: ref,
                        driftedKeypad: other,
                        diffs: diffs
                    ))
                }
            }
        }
        return reports
    }

    // MARK: - Mirrored Keypad Helpers

    func mirrorGroup(for keypadHref: String) -> KeypadMirrorGroup? {
        userStore.mirrorGroups.first { $0.keypadHrefs.contains(keypadHref) }
    }

    func areKeypadsCompatible(_ a: LutronKeypadDevice, _ b: LutronKeypadDevice) -> Bool {
        guard a.href != b.href, !a.isPhantom, !b.isPhantom else { return false }
        let numsA = a.programmedButtons.map(\.buttonNumber).sorted()
        let numsB = b.programmedButtons.map(\.buttonNumber).sorted()
        return !numsA.isEmpty && numsA == numsB
    }

    func compatibleMirrorCandidates(for keypadHref: String) -> [LutronKeypadDevice] {
        guard let src = keypadByHref[keypadHref] else { return [] }
        let existingGroup = mirrorGroup(for: keypadHref)
        return primaryKeypads.filter { other in
            guard areKeypadsCompatible(src, other) else { return false }
            if let existingGroup, existingGroup.keypadHrefs.contains(other.href) {
                return false
            }
            // Don't merge two separate existing groups in one step; unmirror first
            if mirrorGroup(for: other.href) != nil && existingGroup != nil {
                return false
            }
            return true
        }
    }

    /// Returns the matching button (same buttonNumber) across all keypads in a mirror group (including itself).
    func mirroredButtons(for button: LutronButton) -> [LutronButton] {
        guard let group = mirrorGroup(for: button.deviceHref) else { return [button] }
        var result: [LutronButton] = []
        for kpHref in group.keypadHrefs {
            if let kp = keypadByHref[kpHref],
               let match = kp.buttons.first(where: { $0.buttonNumber == button.buttonNumber }) {
                result.append(match)
            }
        }
        return result.isEmpty ? [button] : result
    }

    func computeMirrorDiffs(keypadA: LutronKeypadDevice, keypadB: LutronKeypadDevice) -> [MirrorButtonDiff] {
        let mapB = Dictionary(uniqueKeysWithValues: keypadB.buttons.map { ($0.buttonNumber, $0) })
        var diffs: [MirrorButtonDiff] = []

        for btnA in keypadA.programmedButtons {
            guard let btnB = mapB[btnA.buttonNumber] else { continue }
            let engDiff = btnA.displayLabel != btnB.displayLabel
            let assignsA = btnA.primaryPresetHref.flatMap { assignmentsByPreset[$0] } ?? []
            let assignsB = btnB.primaryPresetHref.flatMap { assignmentsByPreset[$0] } ?? []
            let targetsA = assignsA.map { a in
                BehaviorTarget(
                    zoneHref: a.zoneHref,
                    kind: a.kind,
                    level: a.level ?? 0,
                    switchedOn: a.switchedOn ?? false,
                    fadeTime: a.fadeTime,
                    delayTime: a.delayTime
                )
            }
            let zoneDiffs = computeDrift(expected: targetsA, actual: assignsB)
            if engDiff || !zoneDiffs.isEmpty {
                diffs.append(MirrorButtonDiff(
                    buttonNumber: btnA.buttonNumber,
                    labelA: btnA.displayLabel,
                    labelB: btnB.displayLabel,
                    zoneDiffs: zoneDiffs,
                    engravingDiffers: engDiff
                ))
            }
        }
        return diffs
    }

    /// Initiate the side-by-side safety diff before mirroring two keypads.
    func requestMirrorLink(sourceHref: String, targetHref: String) {
        mirrorPickSourceHref = nil
        guard let kpA = keypadByHref[sourceHref],
              let kpB = keypadByHref[targetHref],
              areKeypadsCompatible(kpA, kpB) else { return }

        let existingGroup = mirrorGroup(for: sourceHref) ?? mirrorGroup(for: targetHref)
        let roomA = roomName(for: kpA)
        let roomB = roomName(for: kpB)
        let defaultName: String
        if roomA.caseInsensitiveCompare(roomB) == .orderedSame {
            let baseA = displayName(for: kpA)
                .replacingOccurrences(of: #"\s*\((North|South|East|West|Left|Right|1|2)\)\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !baseA.isEmpty && baseA.caseInsensitiveCompare(roomA) != .orderedSame {
                defaultName = baseA.hasSuffix("s") ? baseA : "\(baseA)s"
            } else {
                defaultName = "\(roomA) Twins"
            }
        } else {
            defaultName = "\(roomA) & \(roomB) Twins"
        }
        let suggestedName = existingGroup?.name ?? defaultName
        let diffs = computeMirrorDiffs(keypadA: kpA, keypadB: kpB)

        pendingMirrorLink = PendingMirrorLink(
            keypadAHref: sourceHref,
            keypadBHref: targetHref,
            existingGroupId: existingGroup?.id,
            suggestedName: suggestedName,
            diffs: diffs
        )
    }

    /// Execute the confirmed mirror link, copying ALL buttons (lights, fades, engravings, & Scene links) from master -> follower(s).
    func dismissAuditFinding(_ findingId: String) {
        if !userStore.dismissedAuditIds.contains(findingId) {
            userStore.dismissedAuditIds.append(findingId)
            saveUserStore()
        }
        auditWarningCount = ApartmentAuditor.run(on: self).filter { $0.severity == .warning }.count
    }

    func restoreDismissedAuditFindings() {
        userStore.dismissedAuditIds.removeAll()
        saveUserStore()
        auditWarningCount = ApartmentAuditor.run(on: self).filter { $0.severity == .warning }.count
    }

    func confirmMirrorLink(
        masterHref: String,
        followerHref: String,
        existingGroupId: UUID?,
        groupName: String,
        buttonWinners: [Int: String]? = nil
    ) async {
        pendingMirrorLink = nil
        guard let master = keypadByHref[masterHref],
              let follower = keypadByHref[followerHref] else { return }

        // 1. Create or update the MirrorGroup
        let groupId: UUID
        if let existingId = existingGroupId,
           let idx = userStore.mirrorGroups.firstIndex(where: { $0.id == existingId }) {
            if !userStore.mirrorGroups[idx].keypadHrefs.contains(masterHref) {
                userStore.mirrorGroups[idx].keypadHrefs.append(masterHref)
            }
            if !userStore.mirrorGroups[idx].keypadHrefs.contains(followerHref) {
                userStore.mirrorGroups[idx].keypadHrefs.append(followerHref)
            }
            if !groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                userStore.mirrorGroups[idx].name = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            groupId = existingId
        } else {
            let palette = ["#22D3EE", "#38BDF8", "#34D399", "#818CF8"]
            let color = palette[userStore.mirrorGroups.count % palette.count]
            let newGroup = KeypadMirrorGroup(
                name: groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Linked Keypads"
                    : groupName.trimmingCharacters(in: .whitespacesAndNewlines),
                keypadHrefs: [masterHref, followerHref],
                colorHex: color,
                lastSyncedAt: Date()
            )
            userStore.mirrorGroups.append(newGroup)
            groupId = newGroup.id
        }

        // 2. If per-button winners were cherry-picked, first copy any B-winning buttons onto master so master holds the merged truth!
        if let winners = buttonWinners {
            let followerWins = winners.filter { $0.value == followerHref }.map(\.key)
            if !followerWins.isEmpty {
                await syncSelectedButtons(from: follower, to: master, buttonNumbers: Set(followerWins))
            }
        }

        // 3. Push master's full programming (all slots + engravings + Scene pointers) to all other twins in the group
        let refreshedMaster = keypadByHref[masterHref] ?? master
        let groupMembers = userStore.mirrorGroups.first(where: { $0.id == groupId })?.keypadHrefs ?? [masterHref, followerHref]
        let followers = groupMembers.filter { $0 != masterHref }.compactMap { keypadByHref[$0] }
        await syncKeypadTwinHardware(from: refreshedMaster, to: followers, groupId: groupId)
    }

    private func syncSelectedButtons(
        from source: LutronKeypadDevice,
        to target: LutronKeypadDevice,
        buttonNumbers: Set<Int>
    ) async {
        guard let client = leapClient else { return }
        let targetBtns = Dictionary(uniqueKeysWithValues: target.buttons.map { ($0.buttonNumber, $0) })
        for sBtn in source.programmedButtons where buttonNumbers.contains(sBtn.buttonNumber) {
            guard let tBtn = targetBtns[sBtn.buttonNumber] else { continue }
            if tBtn.engraving != sBtn.engraving {
                try? await LEAPSyncEngine.updateButtonEngraving(client: client, button: tBtn, newText: sBtn.engraving)
                updateLocalButtonEngraving(deviceHref: target.href, buttonHref: tBtn.href, text: sBtn.engraving)
            }
            for slot in [PresetSlot.primary, PresetSlot.secondary] {
                let tKey = "\(tBtn.href)::\(slot.rawValue)"
                userStore.pointers.removeAll { $0.id == tKey }
                if let sPtr = pointer(for: sBtn.href, slot: slot) {
                    userStore.pointers.append(ButtonPointer(
                        buttonHref: tBtn.href,
                        slot: slot,
                        behaviorId: sPtr.behaviorId,
                        lastSyncedAt: Date(),
                        overrides: sPtr.overrides,
                        excludedZoneHrefs: sPtr.excludedZoneHrefs
                    ))
                }
                guard let sPreset = presetHref(for: sBtn, slot: slot),
                      let tPreset = presetHref(for: tBtn, slot: slot) else { continue }
                let sAssigns = assignmentsByPreset[sPreset] ?? []
                let desired = sAssigns.map { a in
                    BehaviorTarget(
                        zoneHref: a.zoneHref,
                        kind: a.kind,
                        level: a.level ?? 0,
                        switchedOn: a.switchedOn ?? false,
                        fadeTime: a.fadeTime,
                        delayTime: a.delayTime
                    )
                }
                if let synced = try? await LEAPSyncEngine.syncPreset(
                    client: client,
                    presetHref: tPreset,
                    desiredTargets: desired,
                    currentAssignments: assignmentsByPreset[tPreset] ?? []
                ) {
                    assignmentsByPreset[tPreset] = synced
                }
            }
        }
    }

    func syncKeypadTwinHardware(
        from master: LutronKeypadDevice,
        to followers: [LutronKeypadDevice],
        groupId: UUID
    ) async {
        guard let client = leapClient else {
            lastError = "Not connected to RadioRA 3 processor"
            return
        }

        isSyncing = true
        statusBanner = "Syncing '\(displayName(for: master))' to \(followers.count) linked keypad\(followers.count == 1 ? "" : "s")…"
        lastError = nil
        defer {
            isSyncing = false
            clearStatusBannerSoon()
        }

        do {
            for follower in followers {
                let followerBtns = Dictionary(uniqueKeysWithValues: follower.buttons.map { ($0.buttonNumber, $0) })
                for mBtn in master.programmedButtons {
                    guard let fBtn = followerBtns[mBtn.buttonNumber] else { continue }

                    // Mirror Engraving if different
                    if fBtn.engraving != mBtn.engraving {
                        try await LEAPSyncEngine.updateButtonEngraving(client: client, button: fBtn, newText: mBtn.engraving)
                        updateLocalButtonEngraving(deviceHref: follower.href, buttonHref: fBtn.href, text: mBtn.engraving)
                    }

                    // Mirror Primary & Secondary preset assignments + Shared Scene links
                    for slot in [PresetSlot.primary, PresetSlot.secondary] {
                        if let mPtr = pointer(for: mBtn.href, slot: slot) {
                            let fKey = "\(fBtn.href)::\(slot.rawValue)"
                            userStore.pointers.removeAll { $0.id == fKey }
                            userStore.pointers.append(ButtonPointer(
                                buttonHref: fBtn.href,
                                slot: slot,
                                behaviorId: mPtr.behaviorId,
                                lastSyncedAt: Date(),
                                overrides: mPtr.overrides,
                                excludedZoneHrefs: mPtr.excludedZoneHrefs
                            ))
                        } else {
                            let fKey = "\(fBtn.href)::\(slot.rawValue)"
                            userStore.pointers.removeAll { $0.id == fKey }
                        }

                        guard let mPreset = presetHref(for: mBtn, slot: slot),
                              let fPreset = presetHref(for: fBtn, slot: slot) else { continue }
                        let mAssigns = assignmentsByPreset[mPreset] ?? []
                        let desired = mAssigns.map { a in
                            BehaviorTarget(
                                zoneHref: a.zoneHref,
                                kind: a.kind,
                                level: a.level ?? 0,
                                switchedOn: a.switchedOn ?? false,
                                fadeTime: a.fadeTime,
                                delayTime: a.delayTime
                            )
                        }
                        let fCurrent = assignmentsByPreset[fPreset] ?? []
                        let synced = try await LEAPSyncEngine.syncPreset(
                            client: client,
                            presetHref: fPreset,
                            desiredTargets: desired,
                            currentAssignments: fCurrent
                        )
                        assignmentsByPreset[fPreset] = synced
                    }
                }
            }

            if let gIdx = userStore.mirrorGroups.firstIndex(where: { $0.id == groupId }) {
                userStore.mirrorGroups[gIdx].lastSyncedAt = Date()
            }
            rebuildIndices()
            saveUserStore()
            saveSystemCache()
            statusBanner = "Linked keypads synced on RA3"
        } catch {
            lastError = error.localizedDescription
            statusBanner = nil
        }
    }

    func unmirrorKeypad(_ keypadHref: String) {
        guard let idx = userStore.mirrorGroups.firstIndex(where: { $0.keypadHrefs.contains(keypadHref) }) else { return }
        userStore.mirrorGroups[idx].keypadHrefs.removeAll { $0 == keypadHref }
        if userStore.mirrorGroups[idx].keypadHrefs.count < 2 {
            userStore.mirrorGroups.remove(at: idx)
        }
        rebuildIndices()
        saveUserStore()
        statusBanner = "Keypad unlinked"
        clearStatusBannerSoon()
    }

    func renameMirrorGroup(_ id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = userStore.mirrorGroups.firstIndex(where: { $0.id == id }) else { return }
        userStore.mirrorGroups[idx].name = trimmed
        saveUserStore()
    }

    /// Initiate safe side-by-side diff before linking a button to an existing Shared Scene or another button.
    func requestButtonLink(button: LutronButton, slot: PresetSlot, toBehaviorId behaviorId: UUID) {
        guard let beh = behaviorById[behaviorId],
              let pHref = presetHref(for: button, slot: slot) else { return }
        let actuals = assignmentsByPreset[pHref] ?? []
        let diffs = computeDrift(expected: beh.targets, actual: actuals)
        if diffs.isEmpty {
            // Already identical — link silently with zero friction!
            Task { await linkButton(button: button, slot: slot, to: behaviorId) }
        } else {
            pendingButtonLink = PendingButtonLink(
                buttonHref: button.href,
                slot: slot,
                targetBehaviorId: behaviorId,
                targetPeerButtonHref: nil,
                suggestedSceneName: beh.name,
                diffs: diffs
            )
        }
    }

    /// All *other* physical buttons linked to the same button group as (buttonHref, slot).
    func linkedPeerButtons(for buttonHref: String, slot: PresetSlot) -> [(pointer: ButtonPointer, button: LutronButton, keypad: LutronKeypadDevice)] {
        guard let ptr = pointer(for: buttonHref, slot: slot) else { return [] }
        return userStore.pointers
            .filter { $0.behaviorId == ptr.behaviorId && !($0.buttonHref == buttonHref && $0.slot == slot) }
            .compactMap { other in
                guard let b = buttonByHref[other.buttonHref],
                      let kp = keypadByHref[b.deviceHref] else { return nil }
                return (other, b, kp)
            }
    }

    /// Unified in-place save for ANY button (independent, mirrored, or linked across rooms!).
    /// Automatically expands Linked Lights and pushes diffs to every linked button & mirrored twin on RA3 hardware.
    /// When `asLocalOverride` is true on a linked button, saves only the delta on this button (and its mirrored twins)
    /// without altering the shared base behavior!
    func saveButtonTargetsInPlace(
        button: LutronButton,
        slot: PresetSlot,
        targets: [BehaviorTarget],
        asLocalOverride: Bool = false
    ) async {
        let expanded = expandLinkedLightTargets(targets)

        if let ptr = pointer(for: button.href, slot: slot), var beh = behaviorById[ptr.behaviorId] {
            if asLocalOverride {
                let compiledBase = compiledTargets(for: beh)
                let (overrides, excluded) = ButtonPointer.computeOverrides(desired: expanded, compiledBase: compiledBase)
                let siblings = mirroredButtons(for: button)
                let siblingHrefs = Set(siblings.map(\.href))
                for idx in userStore.pointers.indices {
                    let p = userStore.pointers[idx]
                    if p.slot == slot && siblingHrefs.contains(p.buttonHref) && p.behaviorId == beh.id {
                        userStore.pointers[idx].overrides = overrides
                        userStore.pointers[idx].excludedZoneHrefs = excluded
                    }
                }
                let promotedCount = promoteUnanimousOverrides(for: beh.id)
                rebuildIndices()
                saveUserStore()
                for mBtn in siblings {
                    guard let pHref = presetHref(for: mBtn, slot: slot) else { continue }
                    let pKey = "\(mBtn.href)::\(slot.rawValue)"
                    await pushTargetsToHardwarePreset(presetHref: pHref, targets: expanded, markPointerKey: pKey)
                }
                if promotedCount > 0 {
                    statusBanner = "Promoted \(promotedCount) unanimous override\(promotedCount == 1 ? "" : "s") into '\(beh.name)'"
                } else {
                    statusBanner = overrides.isEmpty && excluded.isEmpty
                        ? "Synced with '\(beh.name)' (no local overrides)"
                        : "Saved +\(overrides.count + excluded.count) local override\(overrides.count + excluded.count == 1 ? "" : "s") on \(button.displayLabel)"
                }
                clearStatusBannerSoon()
            } else {
                // Keep any roomPresetRefs whose preset targets still match the edited values; detach any room modified directly
                var keptRefs: [RoomPresetBinding] = []
                var boundZoneHrefs: Set<String> = []
                let desiredMap = Dictionary(uniqueKeysWithValues: expanded.map { ($0.zoneHref, $0) })
                for ref in beh.roomPresetRefs {
                    if let rp = roomPresetById[ref.presetId] {
                        let rpExpanded = expandLinkedLightTargets(rp.targets)
                        let stillMatches = rpExpanded.allSatisfy { rt in
                            guard let dt = desiredMap[rt.zoneHref] else { return false }
                            return dt.kind == rt.kind && (dt.kind == .dimmed ? dt.level == rt.level : dt.switchedOn == rt.switchedOn)
                        }
                        if stillMatches {
                            keptRefs.append(ref)
                            for rt in rpExpanded { boundZoneHrefs.insert(rt.zoneHref) }
                        }
                    }
                }
                beh.roomPresetRefs = keptRefs
                beh.targets = expanded.filter { !boundZoneHrefs.contains($0.zoneHref) }
                await saveBehaviorAndPushAll(beh)
            }
        } else {
            // Standalone button: keep any roomPresetBindings that still match, detach any room edited directly
            let key = "\(button.href)::\(slot.rawValue)"
            if let existingBindings = userStore.buttonRoomBindings[key], !existingBindings.isEmpty {
                let desiredMap = Dictionary(uniqueKeysWithValues: expanded.map { ($0.zoneHref, $0) })
                let kept = existingBindings.filter { ref in
                    guard let rp = roomPresetById[ref.presetId] else { return false }
                    return expandLinkedLightTargets(rp.targets).allSatisfy { rt in
                        guard let dt = desiredMap[rt.zoneHref] else { return false }
                        return dt.kind == rt.kind && (dt.kind == .dimmed ? dt.level == rt.level : dt.switchedOn == rt.switchedOn)
                    }
                }
                for mBtn in mirroredButtons(for: button) {
                    let mKey = "\(mBtn.href)::\(slot.rawValue)"
                    if kept.isEmpty {
                        userStore.buttonRoomBindings.removeValue(forKey: mKey)
                    } else {
                        userStore.buttonRoomBindings[mKey] = kept
                    }
                }
                rebuildIndices()
                saveUserStore()
            }
            await saveStandalonePreset(button: button, slot: slot, targets: expanded)
        }
    }

    /// Removes local overrides on a linked button (and its mirrored twins) and restores it to the pure shared base.
    func clearButtonOverrides(button: LutronButton, slot: PresetSlot) async {
        guard let ptr = pointer(for: button.href, slot: slot),
              let beh = behaviorById[ptr.behaviorId] else { return }
        let siblings = mirroredButtons(for: button)
        let siblingHrefs = Set(siblings.map(\.href))
        for idx in userStore.pointers.indices {
            let p = userStore.pointers[idx]
            if p.slot == slot && siblingHrefs.contains(p.buttonHref) && p.behaviorId == beh.id {
                userStore.pointers[idx].overrides = []
                userStore.pointers[idx].excludedZoneHrefs = []
            }
        }
        rebuildIndices()
        saveUserStore()
        let compiled = compiledTargets(for: beh)
        for mBtn in siblings {
            guard let pHref = presetHref(for: mBtn, slot: slot) else { continue }
            await pushTargetsToHardwarePreset(presetHref: pHref, targets: compiled, markPointerKey: "\(mBtn.href)::\(slot.rawValue)")
        }
        statusBanner = "Reset '\(button.displayLabel)' to pure '\(beh.name)'"
        clearStatusBannerSoon()
    }

    /// Compact human summary of a linked button's local overrides (e.g. "+ Vestibule Recessed 100%").
    func overrideSummary(for ptr: ButtonPointer) -> String {
        var parts: [String] = []
        for ov in ptr.overrides.prefix(3) {
            let zName = zoneByHref[ov.zoneHref].map { lightDisplayName(for: $0) } ?? ov.zoneHref
            let val = ov.kind == .dimmed ? "\(ov.level)%" : (ov.switchedOn ? "On" : "Off")
            parts.append("+\(zName) \(val)")
        }
        if ptr.overrides.count > 3 {
            parts.append("+\(ptr.overrides.count - 3) more")
        }
        for ex in ptr.excludedZoneHrefs.prefix(2) {
            let zName = zoneByHref[ex].map { lightDisplayName(for: $0) } ?? ex
            parts.append("−\(zName)")
        }
        if ptr.excludedZoneHrefs.count > 2 {
            parts.append("−\(ptr.excludedZoneHrefs.count - 2) more")
        }
        return parts.joined(separator: ", ")
    }

    /// Quietly promotes any override or exclusion shared identically by 100% of buttons in a Linked Group
    /// directly into the shared base behavior so the base never goes stale (zero extra UI, zero drift!).
    @discardableResult
    private func promoteUnanimousOverrides(for behaviorId: UUID) -> Int {
        guard let behIdx = userStore.behaviors.firstIndex(where: { $0.id == behaviorId }) else { return 0 }
        let ptrIndices = userStore.pointers.indices.filter { userStore.pointers[$0].behaviorId == behaviorId }
        guard ptrIndices.count >= 2 else { return 0 }

        var promotedCount = 0
        var baseMap = Dictionary(uniqueKeysWithValues: userStore.behaviors[behIdx].targets.map { ($0.zoneHref, $0) })

        // 1. Unanimous target overrides (exact same zoneHref, kind & level/switchedOn on ALL linked buttons)
        let firstOverrides = userStore.pointers[ptrIndices[0]].overrides
        var unanimousTargets: [BehaviorTarget] = []
        for candidate in firstOverrides {
            let allMatch = ptrIndices.dropFirst().allSatisfy { idx in
                userStore.pointers[idx].overrides.contains { other in
                    other.zoneHref == candidate.zoneHref
                        && other.kind == candidate.kind
                        && (candidate.kind == .dimmed ? other.level == candidate.level : other.switchedOn == candidate.switchedOn)
                }
            }
            if allMatch {
                unanimousTargets.append(candidate)
            }
        }
        for target in unanimousTargets {
            baseMap[target.zoneHref] = target
            for idx in ptrIndices {
                userStore.pointers[idx].overrides.removeAll { $0.zoneHref == target.zoneHref }
            }
            promotedCount += 1
        }

        // 2. Unanimous exclusions (exact same excluded zoneHref on ALL linked buttons)
        let firstExclusions = userStore.pointers[ptrIndices[0]].excludedZoneHrefs
        let unanimousExclusions = firstExclusions.filter { zh in
            ptrIndices.dropFirst().allSatisfy { userStore.pointers[$0].excludedZoneHrefs.contains(zh) }
        }
        for zh in unanimousExclusions {
            baseMap.removeValue(forKey: zh)
            for idx in ptrIndices {
                userStore.pointers[idx].excludedZoneHrefs.removeAll { $0 == zh }
            }
            promotedCount += 1
        }

        if promotedCount > 0 {
            userStore.behaviors[behIdx].targets = baseMap.values.sorted { $0.zoneHref < $1.zoneHref }
            userStore.behaviors[behIdx].updatedAt = Date()
        }
        return promotedCount
    }

    /// Initiate safe side-by-side diff before linking two buttons directly together (no "Shared Scene" middleman!).
    func requestDirectButtonToButtonLink(button: LutronButton, slot: PresetSlot, peerButton: LutronButton) {
        // If both are already in the exact same group, nothing to do
        if let myPtr = pointer(for: button.href, slot: slot),
           let peerPtr = pointer(for: peerButton.href, slot: .primary),
           myPtr.behaviorId == peerPtr.behaviorId {
            return
        }

        let myAssigns = presetHref(for: button, slot: slot).flatMap { assignmentsByPreset[$0] } ?? []
        let peerAssigns = peerButton.primaryPresetHref.flatMap { assignmentsByPreset[$0] } ?? []
        let peerTargets = peerAssigns.map { a in
            BehaviorTarget(
                zoneHref: a.zoneHref,
                kind: a.kind,
                level: a.level ?? 0,
                switchedOn: a.switchedOn ?? false,
                fadeTime: a.fadeTime,
                delayTime: a.delayTime
            )
        }
        let diffs = computeDrift(expected: peerTargets, actual: myAssigns)
        let suggested = button.displayLabel.hasPrefix("Button ") ? peerButton.displayLabel : button.displayLabel

        let existingBehId = pointer(for: peerButton.href, slot: .primary)?.behaviorId
            ?? pointer(for: button.href, slot: slot)?.behaviorId

        if diffs.isEmpty {
            // Already identical — link silently with zero friction!
            Task {
                await confirmButtonLink(
                    pending: PendingButtonLink(
                        buttonHref: button.href,
                        slot: slot,
                        targetBehaviorId: existingBehId,
                        targetPeerButtonHref: peerButton.href,
                        suggestedSceneName: suggested,
                        diffs: []
                    ),
                    keepCurrentButtonLights: true,
                    sceneName: suggested
                )
            }
        } else {
            pendingButtonLink = PendingButtonLink(
                buttonHref: button.href,
                slot: slot,
                targetBehaviorId: existingBehId,
                targetPeerButtonHref: peerButton.href,
                suggestedSceneName: suggested,
                diffs: diffs
            )
        }
    }

    func confirmButtonLink(
        pending: PendingButtonLink,
        keepCurrentButtonLights: Bool,
        sceneName: String
    ) async {
        pendingButtonLink = nil
        guard let btn = buttonByHref[pending.buttonHref] else { return }

        if let peerHref = pending.targetPeerButtonHref, let peer = buttonByHref[peerHref] {
            let finalName = sceneName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? pending.suggestedSceneName
                : sceneName.trimmingCharacters(in: .whitespacesAndNewlines)

            // Reuse existing link group if either button already belongs to one; otherwise create behind the scenes
            let groupId: UUID
            if let existingId = pending.targetBehaviorId, behaviorById[existingId] != nil {
                groupId = existingId
            } else {
                let beh = promoteButtonToBehavior(
                    button: keepCurrentButtonLights ? btn : peer,
                    slot: keepCurrentButtonLights ? pending.slot : .primary,
                    name: finalName
                )
                groupId = beh.id
            }

            // Link BOTH buttons (and all their mirrored twins!) into this group
            for mBtn in mirroredButtons(for: btn) {
                let key = "\(mBtn.href)::\(pending.slot.rawValue)"
                userStore.pointers.removeAll { $0.id == key }
                userStore.pointers.append(ButtonPointer(buttonHref: mBtn.href, slot: pending.slot, behaviorId: groupId, lastSyncedAt: nil))
            }
            for mPeer in mirroredButtons(for: peer) {
                let key = "\(mPeer.href)::\(PresetSlot.primary.rawValue)"
                userStore.pointers.removeAll { $0.id == key }
                userStore.pointers.append(ButtonPointer(buttonHref: mPeer.href, slot: .primary, behaviorId: groupId, lastSyncedAt: nil))
            }
            rebuildIndices()
            saveUserStore()

            // Choose winning button's lights and push to EVERY linked button in the group!
            let winnerPreset = keepCurrentButtonLights
                ? presetHref(for: btn, slot: pending.slot)
                : peer.primaryPresetHref
            let winnerAssigns = winnerPreset.flatMap { assignmentsByPreset[$0] } ?? []
            if var beh = behaviorById[groupId] {
                beh.targets = winnerAssigns.map { a in
                    BehaviorTarget(
                        zoneHref: a.zoneHref,
                        kind: a.kind,
                        level: a.level ?? 0,
                        switchedOn: a.switchedOn ?? false,
                        fadeTime: a.fadeTime,
                        delayTime: a.delayTime
                    )
                }
                await saveBehaviorAndPushAll(beh)
            }
            return
        }

        if let behId = pending.targetBehaviorId, var beh = behaviorById[behId] {
            if keepCurrentButtonLights {
                let assigns = presetHref(for: btn, slot: pending.slot).flatMap { assignmentsByPreset[$0] } ?? []
                beh.targets = assigns.map { a in
                    BehaviorTarget(
                        zoneHref: a.zoneHref,
                        kind: a.kind,
                        level: a.level ?? 0,
                        switchedOn: a.switchedOn ?? false,
                        fadeTime: a.fadeTime,
                        delayTime: a.delayTime
                    )
                }
                for mBtn in mirroredButtons(for: btn) {
                    let key = "\(mBtn.href)::\(pending.slot.rawValue)"
                    userStore.pointers.removeAll { $0.id == key }
                    userStore.pointers.append(ButtonPointer(buttonHref: mBtn.href, slot: pending.slot, behaviorId: behId, lastSyncedAt: nil))
                }
                rebuildIndices()
                saveUserStore()
                await saveBehaviorAndPushAll(beh)
            } else {
                await linkButton(button: btn, slot: pending.slot, to: behId)
            }
        }
    }

    private func updateLocalButtonEngraving(deviceHref: String, buttonHref: String, text: String) {
        for kIdx in keypads.indices where keypads[kIdx].href == deviceHref {
            for bIdx in keypads[kIdx].buttons.indices where keypads[kIdx].buttons[bIdx].href == buttonHref {
                keypads[kIdx].buttons[bIdx].engraving = text
            }
        }
    }

    // MARK: - Persistence & Seed Import

    private func loadLocalStoresSync() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: userStoreURL) {
            if let store = try? decoder.decode(DimwitUserStore.self, from: data) {
                self.userStore = store
            } else {
                // Never silently lose a user's store on decode error — preserve a timestamped backup!
                let backup = appSupportDir.appendingPathComponent("user_store.backup.\(Int(Date().timeIntervalSince1970)).json")
                try? data.write(to: backup, options: .atomic)
            }
        }

        if let data = try? Data(contentsOf: systemCacheURL),
           let snap = try? decoder.decode(CachedSystemSnapshot.self, from: data) {
            self.projectName = snap.projectName
            self.projectModifiedTimestamp = snap.projectModifiedTimestamp
            self.areas = snap.areas
            self.zones = snap.zones
            self.keypads = snap.keypads
            self.assignmentsByPreset = snap.assignmentsByPreset
            self.zoneLevels = snap.zoneLevels
        }

        // Import workspace seed assignments if our cache doesn't have assignments yet
        if assignmentsByPreset.isEmpty {
            importSeedAssignmentsIfPresent()
        }
    }

    @discardableResult
    func importSeedAssignmentsIfPresent() -> Bool {
        guard FileManager.default.fileExists(atPath: localSeedAssignmentsURL.path),
              let data = try? Data(contentsOf: localSeedAssignmentsURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let byPresetRaw = json["by_preset"] as? [String: [[String: Any]]] else {
            return false
        }

        var parsedMap: [String: [PresetAssignment]] = [:]
        for (presetHref, items) in byPresetRaw {
            var arr: [PresetAssignment] = []
            for item in items {
                guard let href = item["href"] as? String,
                      let zoneHref = (item["AssignableResource"] as? [String: Any])?["href"] as? String else {
                    continue
                }
                if href.contains("dimmedlevelassignment") {
                    let level = item["Level"] as? Int ?? 0
                    let fade = (item["FadeTime"] as? String) ?? "\(item["FadeTime"] ?? "2")"
                    let delay = (item["DelayTime"] as? String) ?? "\(item["DelayTime"] ?? "0")"
                    arr.append(PresetAssignment(
                        href: href,
                        presetHref: presetHref,
                        zoneHref: zoneHref,
                        kind: .dimmed,
                        level: level,
                        switchedOn: nil,
                        fadeTime: fade,
                        delayTime: delay
                    ))
                } else if href.contains("switchedlevelassignment") {
                    let sw = ((item["SwitchedLevel"] as? String) ?? "Off").lowercased() == "on"
                    let delay = (item["DelayTime"] as? String) ?? "\(item["DelayTime"] ?? "0")"
                    arr.append(PresetAssignment(
                        href: href,
                        presetHref: presetHref,
                        zoneHref: zoneHref,
                        kind: .switched,
                        level: nil,
                        switchedOn: sw,
                        fadeTime: "0",
                        delayTime: delay
                    ))
                }
            }
            if !arr.isEmpty {
                parsedMap[presetHref] = arr
            }
        }

        if !parsedMap.isEmpty {
            self.assignmentsByPreset = parsedMap
            rebuildIndices()
            if userStore.floorPlanRoomLinks.isEmpty && !areas.isEmpty {
                _ = autoConnectFloorPlanRooms(silent: true)
            }
            saveSystemCache()
            return true
        }
        return false
    }

    func saveUserStore() {
        rebuildLightIndices()
        let snapshot = userStore
        let url = userStoreURL
        persistenceQueue.async {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            if let data = try? encoder.encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    func saveSystemCache() {
        let snap = CachedSystemSnapshot(
            host: userStore.host,
            projectName: projectName,
            projectModifiedTimestamp: projectModifiedTimestamp,
            areas: areas,
            zones: zones,
            keypads: keypads,
            assignmentsByPreset: assignmentsByPreset,
            zoneLevels: zoneLevels,
            cachedAt: Date()
        )
        let url = systemCacheURL
        persistenceQueue.async {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            if let data = try? encoder.encode(snap) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    private func rebuildLightIndices() {
        var byZone: [String: LinkedLightGroup] = [:]
        var secondary = Set<String>()
        for grp in userStore.linkedLightGroups {
            for (idx, zh) in grp.zoneHrefs.enumerated() {
                byZone[zh] = grp
                if idx > 0 { secondary.insert(zh) }
            }
        }
        linkedLightGroupByZoneHref = byZone
        let disp = zones.filter { !secondary.contains($0.href) }
        cachedDisplayZones = disp
        var byRoom: [String: [LutronZone]] = [:]
        for z in disp {
            byRoom[roomId(for: z), default: []].append(z)
        }
        displayZonesByRoomId = byRoom
    }

    // MARK: - O(1) Index Builder & Drift Engine

    func rebuildIndices() {
        zoneByHref = Dictionary(uniqueKeysWithValues: zones.map { ($0.href, $0) })
        keypadByHref = Dictionary(uniqueKeysWithValues: keypads.map { ($0.href, $0) })
        rebuildLightIndices()

        var btns: [String: LutronButton] = [:]
        for kp in keypads {
            for b in kp.buttons {
                btns[b.href] = b
            }
        }
        buttonByHref = btns

        behaviorById = Dictionary(uniqueKeysWithValues: userStore.behaviors.map { ($0.id, $0) })
        roomPresetById = Dictionary(uniqueKeysWithValues: userStore.roomPresets.map { ($0.id, $0) })
        pointerByKey = Dictionary(uniqueKeysWithValues: userStore.pointers.map { ($0.id, $0) })

        // Reverse index: zoneHref -> every button controlling it
        var ctrl: [String: [ControllingButtonRef]] = [:]
        for kp in keypads where !kp.isPhantom || showPhantomKeypads {
            for btn in kp.buttons {
                let slots: [(PresetSlot, String?)] = [
                    (.primary, btn.primaryPresetHref),
                    (.secondary, btn.secondaryPresetHref)
                ]
                for (slot, maybePreset) in slots {
                    guard let pHref = maybePreset else { continue }
                    let linkedBehId = pointerByKey["\(btn.href)::\(slot.rawValue)"]?.behaviorId
                    for assign in assignmentsByPreset[pHref] ?? [] {
                        ctrl[assign.zoneHref, default: []].append(
                            ControllingButtonRef(
                                keypad: kp,
                                button: btn,
                                slot: slot,
                                assignment: assign,
                                linkedBehaviorId: linkedBehId
                            )
                        )
                    }
                }
            }
        }
        controllersByZone = ctrl

        // Drift detection: compare each linked button's live preset assignments against its compiled (base + room presets + local overrides) targets!
        var syncMap: [String: ButtonSyncState] = [:]
        for ptr in userStore.pointers {
            guard let btn = buttonByHref[ptr.buttonHref],
                  let beh = behaviorById[ptr.behaviorId],
                  let pHref = presetHref(for: btn, slot: ptr.slot) else {
                continue
            }
            let actuals = assignmentsByPreset[pHref] ?? []
            let expected = ptr.resolvedTargets(fromCompiledBase: compiledTargets(for: beh))
            let diffs = computeDrift(expected: expected, actual: actuals)
            if diffs.isEmpty {
                syncMap[ptr.id] = .inSync(behaviorId: beh.id)
            } else {
                syncMap[ptr.id] = .drifted(behaviorId: beh.id, diffs: diffs)
            }
        }
        syncStateByKey = syncMap
        auditWarningCount = ApartmentAuditor.run(on: self).filter { $0.severity == .warning }.count
    }

    func computeDrift(expected: [BehaviorTarget], actual: [PresetAssignment]) -> [DriftDetail] {
        let expMap = Dictionary(uniqueKeysWithValues: expected.map { ($0.zoneHref, $0) })
        let actMap = Dictionary(uniqueKeysWithValues: actual.map { ($0.zoneHref, $0) })
        let allZoneHrefs = Set(expMap.keys).union(actMap.keys).sorted()

        var diffs: [DriftDetail] = []
        for zh in allZoneHrefs {
            let e = expMap[zh]
            let a = actMap[zh]
            switch (e, a) {
            case (let exp?, let act?):
                if !exp.matches(act) {
                    let expStr = exp.kind == .dimmed ? "\(exp.level)% (\(exp.fadeTime)s)" : (exp.switchedOn ? "On" : "Off")
                    let actStr = act.kind == .dimmed ? "\(act.level ?? 0)% (\(act.fadeTime)s)" : ((act.switchedOn ?? false) ? "On" : "Off")
                    diffs.append(DriftDetail(zoneHref: zh, expected: expStr, actual: actStr))
                }
            case (let exp?, nil):
                let expStr = exp.kind == .dimmed ? "\(exp.level)%" : (exp.switchedOn ? "On" : "Off")
                diffs.append(DriftDetail(zoneHref: zh, expected: expStr, actual: nil))
            case (nil, let act?):
                diffs.append(DriftDetail(zoneHref: zh, expected: nil, actual: act.summaryValue))
            case (nil, nil):
                break
            }
        }
        return diffs
    }

    func presetHref(for button: LutronButton, slot: PresetSlot) -> String? {
        switch slot {
        case .primary: return button.primaryPresetHref
        case .secondary: return button.secondaryPresetHref
        }
    }

    func syncState(for buttonHref: String, slot: PresetSlot) -> ButtonSyncState {
        syncStateByKey["\(buttonHref)::\(slot.rawValue)"] ?? .unlinked
    }

    func pointer(for buttonHref: String, slot: PresetSlot) -> ButtonPointer? {
        pointerByKey["\(buttonHref)::\(slot.rawValue)"]
    }

    func linkedButtons(for behaviorId: UUID) -> [(pointer: ButtonPointer, button: LutronButton, keypad: LutronKeypadDevice, state: ButtonSyncState)] {
        userStore.pointers
            .filter { $0.behaviorId == behaviorId }
            .compactMap { ptr in
                guard let btn = buttonByHref[ptr.buttonHref],
                      let kp = keypadByHref[btn.deviceHref] else { return nil }
                return (ptr, btn, kp, syncStateByKey[ptr.id] ?? .unlinked)
            }
    }

    // MARK: - Live LEAP Connection & Sync

    func connectAndSync() async {
        let hostTrimmed = userStore.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hostTrimmed.isEmpty else {
            connectionState = .disconnected
            return
        }
        let certsPath = userStore.certsDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
        let certsURL = certsPath.isEmpty
            ? appSupportDir.appendingPathComponent("certs", isDirectory: true)
            : URL(fileURLWithPath: certsPath)
        let client = LEAPClient(host: hostTrimmed, port: 8081, certsDirectory: certsURL)
        self.leapClient = client

        await client.setHandlers(
            onZoneLevels: { [weak self] updates in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.handleIncomingZoneLevels(updates)
                }
            },
            onAreaOccupancy: { [weak self] updates in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    for (areaHref, status) in updates {
                        let prev = self.areaOccupancy[areaHref]
                        self.areaOccupancy[areaHref] = status
                        if let prev, prev != status, status != "Unknown" {
                            let isOcc = status.lowercased() == "occupied"
                            let sensor = self.keypads.first { $0.isOccupancySensor && $0.areaHref == areaHref }
                            let rName = self.room(byId: areaHref)?.name ?? sensor?.areaName ?? "Room"
                            let pt = sensor.flatMap { self.gangPin(for: $0)?.point }
                            self.emitLiveActivity(LiveActivityEvent(
                                kind: .occupancy(areaHref: areaHref, occupied: isOcc),
                                title: rName,
                                detail: isOcc ? "Motion" : "Cleared",
                                subtitle: isOcc ? "Occupancy sensor triggered" : "Room unoccupied",
                                planPoint: pt,
                                isAmber: false
                            ))
                        }
                    }
                }
            },
            onButtonEvent: { [weak self] buttonHref, eventType in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if eventType == "Press" {
                        self.handlePhysicalButtonPress(buttonHref: buttonHref)
                    }
                }
            },
            onStateChange: { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.connectionState = state
                    if case .error = state {
                        self.scheduleAutoReconnect()
                    }
                }
            }
        )

        do {
            _ = try await client.connect()
            reconnectTask?.cancel()
            reconnectTask = nil
            await syncFromProcessor(forceAssignmentRefresh: false)
        } catch {
            self.connectionState = .error(error.localizedDescription)
            self.lastError = error.localizedDescription
            self.scheduleAutoReconnect()
        }
    }

    private func scheduleAutoReconnect() {
        let hostTrimmed = userStore.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hostTrimmed.isEmpty else { return }
        guard reconnectTask == nil else { return }
        reconnectTask = Task { @MainActor [weak self] in
            defer { self?.reconnectTask = nil }
            let delays: [UInt64] = [2, 4, 8, 15]
            for sec in delays {
                try? await Task.sleep(for: .seconds(sec))
                guard !Task.isCancelled, let self else { return }
                if self.connectionState.isConnected { return }
                await self.connectAndSync()
                if self.connectionState.isConnected { return }
            }
        }
    }

    func syncFromProcessor(forceAssignmentRefresh: Bool = true) async {
        guard let client = leapClient else { return }
        isSyncing = true
        lastError = nil
        defer { isSyncing = false }

        do {
            let previousTimestamp = projectModifiedTimestamp
            let topo = try await LEAPSyncEngine.fetchTopology(client: client)
            self.projectName = topo.projectName
            self.projectModifiedTimestamp = topo.projectModifiedTimestamp
            self.areas = topo.areas
            self.zones = topo.zones
            self.keypads = topo.keypads
            for (k, v) in topo.zoneLevels {
                self.zoneLevels[k] = v
            }

            // Pick up seed assignments if the background indexer just finished!
            if assignmentsByPreset.isEmpty {
                importSeedAssignmentsIfPresent()
            }

            rebuildIndices()
            let timestampChanged = previousTimestamp == nil || previousTimestamp != topo.projectModifiedTimestamp
            let needsDriftVerification = totalDriftCount > 0
            if forceAssignmentRefresh || timestampChanged || needsDriftVerification {
                statusBanner = "Verifying button presets…"
                var updated = await LEAPSyncEngine.refreshKnownAssignments(client: client, knownByPreset: assignmentsByPreset)
                updated = await LEAPSyncEngine.scanRuntimeAssignments(client: client, existing: updated)
                self.assignmentsByPreset = updated
                statusBanner = nil
                rebuildIndices()
            }
            if userStore.floorPlanRoomLinks.isEmpty && !areas.isEmpty {
                _ = autoConnectFloorPlanRooms(silent: true)
            }
            saveSystemCache()

            // Subscribe to physical wall button presses & live room occupancy (motion sensors!)
            let sensors = self.keypads.filter(\.isOccupancySensor)
            Task.detached { [weak self, keypads = self.primaryKeypads, sensors] in
                _ = try? await client.subscribe("/area/status", timeout: 4.0)
                _ = try? await client.read("/area/status", timeout: 4.0)
                for s in sensors {
                    if let st = try? await client.readDeviceStatus(deviceHref: s.href) {
                        await MainActor.run { [weak self] in
                            if let a = st.availability { self?.sensorAvailability[s.href] = a }
                            if let b = st.batteryState { self?.sensorBattery[s.href] = b }
                        }
                    }
                }
                for kp in keypads {
                    for btn in kp.buttons where btn.primaryPresetHref != nil {
                        _ = try? await client.subscribe("\(btn.href)/status/event", timeout: 3.0)
                    }
                }
            }

            // If drift detected on sync, surface it clearly
            if totalDriftCount > 0 {
                statusBanner = "\(totalDriftCount) item(s) changed outside Dimwit"
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func handlePhysicalButtonPress(buttonHref: String) {
        guard let btn = buttonByHref[buttonHref] else { return }
        lastPressedButtonHref = buttonHref
        lastPressedKeypadHref = btn.deviceHref
        lastPressedTimestamp = Date()

        if let kp = keypadByHref[btn.deviceHref] {
            let pt = gangPin(for: kp)?.point
            let assigns = btn.primaryPresetHref.flatMap { assignmentsByPreset[$0] } ?? []
            let sub = assigns.isEmpty ? nil : sceneSummary(for: assigns)
            emitLiveActivity(LiveActivityEvent(
                kind: .keypadPress(deviceHref: kp.href, buttonHref: btn.href, buttonLabel: btn.displayLabel),
                title: displayName(for: kp),
                detail: btn.displayLabel,
                subtitle: sub,
                planPoint: pt,
                isAmber: false
            ))
        }

        pulseClearTask?.cancel()
        pulseClearTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled {
                self.lastPressedKeypadHref = nil
                self.lastPressedButtonHref = nil
            }
        }
    }

    private func emitLiveActivity(_ event: LiveActivityEvent) {
        liveActivityEvent = event
        if let key = event.coalesceKey,
           let first = activityHistory.first,
           first.coalesceKey == key,
           event.timestamp.timeIntervalSince(first.timestamp) < 3.5 {
            activityHistory[0] = event
        } else {
            activityHistory.insert(event, at: 0)
            if activityHistory.count > 40 {
                activityHistory.removeLast(activityHistory.count - 40)
            }
        }
        activityClearTask?.cancel()
        activityClearTask = Task {
            try? await Task.sleep(for: .seconds(3.2))
            if !Task.isCancelled, self.liveActivityEvent?.id == event.id {
                self.liveActivityEvent = nil
            }
        }
    }

    func clearActivityHistory() {
        activityHistory.removeAll()
    }

    func navigate(to event: LiveActivityEvent) {
        switch event.kind {
        case .keypadPress(let devHref, let btnHref, _):
            selection = .keypad(devHref)
            selectedButtonHref = btnHref
        case .zoneChange(let zHref, _):
            selection = .zone(zHref)
            selectedButtonHref = nil
        case .occupancy(let areaHref, _):
            focusRoom(areaHref)
        case .externalScene(_, let zHref):
            if let zHref {
                selection = .zone(zHref)
                selectedButtonHref = nil
            }
        }
    }

    // MARK: - Instant Optimistic Live Lighting Control (with Linked Light Mirroring!)

    private func handleIncomingZoneLevels(_ updates: [String: Int]) {
        let now = Date()
        var changedZones: [(String, Int)] = []
        for (href, lvl) in updates {
            let prev = zoneLevels[href]
            zoneLevels[href] = lvl
            if prev != nil && prev != lvl {
                changedZones.append((href, lvl))
            }
        }

        // Emit live activity for individual wall dimmer/switch changes or external multi-zone scene shifts
        if changedZones.count == 1,
           lastPressedKeypadHref == nil,
           let (zh, lvl) = changedZones.first,
           let z = zoneByHref[zh] {
            let lvlText = z.isSwitched ? (lvl > 0 ? "On" : "Off") : "\(lvl)%"
            emitLiveActivity(LiveActivityEvent(
                kind: .zoneChange(zoneHref: zh, levelText: lvlText),
                title: lightDisplayName(for: z),
                detail: lvlText,
                subtitle: roomName(for: z),
                planPoint: circuitAnchorPoint(for: zh),
                isAmber: lvl > 0
            ))
        } else if changedZones.count >= 2,
                  changedZones.count <= 24,
                  lastPressedKeypadHref == nil,
                  now.timeIntervalSince(lastExternalBurstAt) > 2.0 {
            lastExternalBurstAt = now
            let roomSet = Set(changedZones.compactMap { zoneByHref[$0.0].map { roomName(for: $0) } })
            let matched = activeHomeSceneName
            let title = matched ?? (roomSet.count == 1 ? (roomSet.first ?? "Scene Change") : "Scene Change")
            let detail = "\(changedZones.count) loads"
            let sub = matched != nil
                ? "Matched live · \(changedZones.count) loads updated"
                : roomSet.sorted().prefix(3).joined(separator: ", ")
            let firstHref = changedZones.first?.0
            emitLiveActivity(LiveActivityEvent(
                kind: .externalScene(summary: sub, zoneHref: firstHref),
                title: title,
                detail: detail,
                subtitle: sub.isEmpty ? nil : sub,
                planPoint: firstHref.flatMap { circuitAnchorPoint(for: $0) },
                isAmber: false
            ))
        }

        // Only mirror single-zone or explicit physical/app updates (not initial 48-zone bulk snapshot!)
        guard changedZones.count <= 4, let client = leapClient else { return }

        for (srcHref, newLevel) in changedZones {
            guard let group = linkedLightGroup(for: srcHref) else { continue }
            if let suppressUntil = linkedGroupSuppressUntil[group.id], now < suppressUntil {
                continue
            }
            let peersToSync = group.zoneHrefs.filter { peerHref in
                peerHref != srcHref && (zoneLevels[peerHref] ?? -1) != newLevel
            }
            guard !peersToSync.isEmpty else { continue }

            // Suppress feedback echoes for 750ms while peers settle
            linkedGroupSuppressUntil[group.id] = now.addingTimeInterval(0.75)
            for peerHref in peersToSync {
                zoneLevels[peerHref] = newLevel
                let isDimmed = zoneByHref[peerHref]?.isDimmed ?? true
                Task {
                    try? await client.setZoneLevel(zoneHref: peerHref, level: newLevel, isDimmed: isDimmed)
                }
            }
        }
    }

    func setLiveZoneLevel(_ zoneHref: String, level: Int, immediate: Bool = false, fadeSeconds: Double? = nil) {
        let clamped = max(0, min(100, level))

        // Expand to all zones in the Linked Load Group so paired fixtures move together.
        let targetHrefs: [String]
        if let group = linkedLightGroup(for: zoneHref) {
            linkedGroupSuppressUntil[group.id] = Date().addingTimeInterval(0.75)
            targetHrefs = group.zoneHrefs
        } else {
            targetHrefs = [zoneHref]
        }

        for href in targetHrefs {
            zoneLevels[href] = clamped
        }

        guard let client = leapClient else { return }

        for href in targetHrefs {
            let isDimmed = zoneByHref[href]?.isDimmed ?? true
            let now = Date()
            let lastSent = lastDimSentAt[href] ?? .distantPast
            if immediate || now.timeIntervalSince(lastSent) >= 0.055 {
                lastDimSentAt[href] = now
                dimThrottleTasks[href]?.cancel()
                Task { @MainActor [weak self] in
                    do {
                        try await client.setZoneLevel(zoneHref: href, level: clamped, isDimmed: isDimmed, fadeSeconds: fadeSeconds)
                    } catch {
                        self?.scheduleAutoReconnect()
                    }
                }
            } else {
                dimThrottleTasks[href]?.cancel()
                dimThrottleTasks[href] = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(55))
                    guard !Task.isCancelled, let self else { return }
                    self.lastDimSentAt[href] = Date()
                    do {
                        try await client.setZoneLevel(zoneHref: href, level: clamped, isDimmed: isDimmed, fadeSeconds: fadeSeconds)
                    } catch {
                        self.scheduleAutoReconnect()
                    }
                }
            }
        }
    }

    // MARK: - Linked Lights (2+ circuits behaving as 1 unified light)

    func linkedLightGroup(for zoneHref: String) -> LinkedLightGroup? {
        linkedLightGroupByZoneHref[zoneHref]
    }

    /// Canonical representative zoneHref for a zone (returns the first member of its LinkedLightGroup if linked).
    func primaryZoneHref(for zoneHref: String) -> String {
        linkedLightGroupByZoneHref[zoneHref]?.zoneHrefs.first ?? zoneHref
    }

    /// True if this zone is a non-primary member of a LinkedLightGroup (so unified lists show the group once).
    func isSecondaryLinkedZone(_ zoneHref: String) -> Bool {
        guard let grp = linkedLightGroupByZoneHref[zoneHref], let first = grp.zoneHrefs.first else { return false }
        return zoneHref != first
    }

    /// Deduplicated light list: 1 entry per unlinked light, 1 entry per LinkedLightGroup (O(1) cached).
    var displayZones: [LutronZone] {
        cachedDisplayZones
    }

    /// User-facing light name: returns the combined group name when linked, or the RA3 zone name when unlinked.
    func lightDisplayName(for zone: LutronZone) -> String {
        linkedLightGroup(for: zone.href)?.name ?? zone.name
    }

    /// Full display name ("Room · Light Name"), using the combined group name when linked.
    func lightFullDisplayName(for zone: LutronZone) -> String {
        "\(roomName(for: zone)) · \(lightDisplayName(for: zone))"
    }

    /// All physical floor-plan fixtures across this light (or across all member circuits if linked).
    func combinedFixtures(for zoneHref: String) -> [(zoneHref: String, fixture: ZoneFixture)] {
        let hrefs = linkedLightGroup(for: zoneHref)?.zoneHrefs ?? [zoneHref]
        var out: [(String, ZoneFixture)] = []
        for h in hrefs {
            for fx in fixtures(for: h) {
                out.append((h, fx))
            }
        }
        return out
    }

    /// All hardwired wall dimmers / hybrid keypads controlling this light (or any member circuit if linked).
    func combinedHardwiredControls(for zoneHref: String) -> [LutronKeypadDevice] {
        let hrefs = Set(linkedLightGroup(for: zoneHref)?.zoneHrefs ?? [zoneHref])
        return allWallControls.filter { ctrl in
            ctrl.localZoneHrefs.contains { hrefs.contains($0) }
        }
    }

    /// Deduplicated keypad buttons controlling this light (or any member circuit if linked).
    func combinedControllers(for zoneHref: String) -> [ControllingButtonRef] {
        let hrefs = linkedLightGroup(for: zoneHref)?.zoneHrefs ?? [zoneHref]
        var seen = Set<String>()
        var out: [ControllingButtonRef] = []
        for h in hrefs {
            for ref in controllersByZone[h] ?? [] {
                let key = "\(ref.button.href)::\(ref.slot.rawValue)"
                if seen.insert(key).inserted {
                    out.append(ref)
                }
            }
        }
        return out
    }

    /// Collapse member circuits of any LinkedLightGroup into ONE representative target (keyed by primaryZoneHref),
    /// returning a mismatch note map (primaryZoneHref -> "100% / 50%") if members currently differ on hardware.
    func collapseLinkedLightTargets(_ targets: [BehaviorTarget]) -> (targets: [BehaviorTarget], mismatchNotes: [String: String]) {
        var byPrimary: [String: [BehaviorTarget]] = [:]
        var orderedPrimaries: [String] = []
        for t in targets {
            let pHref = primaryZoneHref(for: t.zoneHref)
            if byPrimary[pHref] == nil {
                orderedPrimaries.append(pHref)
            }
            byPrimary[pHref, default: []].append(t)
        }

        var collapsed: [BehaviorTarget] = []
        var mismatches: [String: String] = [:]

        for pHref in orderedPrimaries {
            guard let list = byPrimary[pHref], let first = list.first else { continue }
            var rep = list.first(where: { $0.zoneHref == pHref }) ?? first
            rep.zoneHref = pHref
            collapsed.append(rep)

            if let grp = linkedLightGroup(for: pHref) {
                let map = Dictionary(uniqueKeysWithValues: list.map { ($0.zoneHref, $0) })
                let allPresent = grp.zoneHrefs.allSatisfy { map[$0] != nil }
                let allMatch = list.allSatisfy { t in
                    t.kind == rep.kind && t.level == rep.level && t.switchedOn == rep.switchedOn
                }
                if !allPresent || !allMatch {
                    let parts = grp.zoneHrefs.map { zh -> String in
                        guard let t = map[zh] else { return "not set" }
                        return t.kind == .dimmed ? "\(t.level)%" : (t.switchedOn ? "On" : "Off")
                    }
                    mismatches[pHref] = parts.joined(separator: " / ")
                }
            }
        }

        return (collapsed, mismatches)
    }

    func unlinkLightGroup(_ groupId: UUID) {
        userStore.linkedLightGroups.removeAll { $0.id == groupId }
        saveUserStore()
        statusBanner = "Lights unlinked"
        clearStatusBannerSoon()
    }

    func compatibleLinkedLightCandidates(for zoneHref: String) -> [LutronZone] {
        guard let src = zoneByHref[zoneHref] else { return [] }
        let existingGroup = linkedLightGroup(for: zoneHref)
        return zones.filter { other in
            guard other.href != zoneHref, other.isDimmed == src.isDimmed else { return false }
            if let existingGroup, existingGroup.zoneHrefs.contains(other.href) { return false }
            if existingGroup != nil && linkedLightGroup(for: other.href) != nil { return false }
            return true
        }
    }

    func linkLights(sourceHref: String, partnerHref: String) {
        lightLinkPickSourceHref = nil
        guard let zA = zoneByHref[sourceHref],
              let zB = zoneByHref[partnerHref],
              zA.isDimmed == zB.isDimmed else { return }

        let group: LinkedLightGroup
        if let existing = linkedLightGroup(for: sourceHref),
           let idx = userStore.linkedLightGroups.firstIndex(where: { $0.id == existing.id }) {
            if !userStore.linkedLightGroups[idx].zoneHrefs.contains(partnerHref) {
                userStore.linkedLightGroups[idx].zoneHrefs.append(partnerHref)
            }
            group = userStore.linkedLightGroups[idx]
        } else if let existing = linkedLightGroup(for: partnerHref),
                  let idx = userStore.linkedLightGroups.firstIndex(where: { $0.id == existing.id }) {
            if !userStore.linkedLightGroups[idx].zoneHrefs.contains(sourceHref) {
                userStore.linkedLightGroups[idx].zoneHrefs.append(sourceHref)
            }
            group = userStore.linkedLightGroups[idx]
        } else {
            let suggestedName = suggestLinkedLightName(zA.name, zB.name)
            let palette = ["#F59E0B", "#FB923C", "#FACC15", "#34D399"]
            let col = palette[userStore.linkedLightGroups.count % palette.count]
            let created = LinkedLightGroup(name: suggestedName, zoneHrefs: [sourceHref, partnerHref], colorHex: col)
            userStore.linkedLightGroups.append(created)
            group = created
        }

        saveUserStore()

        // Keep selection anchored on the canonical primary member so the unified view opens immediately
        if case .zone(let sel) = selection, group.zoneHrefs.contains(sel), let first = group.zoneHrefs.first {
            selection = .zone(first)
        }

        // Immediately sync live brightness so both lights match right away
        if let srcLvl = zoneLevels[sourceHref] {
            setLiveZoneLevel(sourceHref, level: srcLvl, immediate: true)
        }

        // Audit all existing keypad buttons to see if any button only controls one of the linked lights!
        let mismatches = auditButtons(for: group)
        if !mismatches.isEmpty {
            pendingLinkedLightAudit = PendingLinkedLightAudit(group: group, mismatches: mismatches)
        } else {
            statusBanner = "Linked '\(group.name)' — all buttons already match!"
            clearStatusBannerSoon()
        }
    }

    func unlinkLight(_ zoneHref: String) {
        guard let idx = userStore.linkedLightGroups.firstIndex(where: { $0.zoneHrefs.contains(zoneHref) }) else { return }
        userStore.linkedLightGroups[idx].zoneHrefs.removeAll { $0 == zoneHref }
        if userStore.linkedLightGroups[idx].zoneHrefs.count < 2 {
            userStore.linkedLightGroups.remove(at: idx)
        }
        saveUserStore()
        statusBanner = "Light unlinked"
        clearStatusBannerSoon()
    }

    func renameLinkedLightGroup(_ id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = userStore.linkedLightGroups.firstIndex(where: { $0.id == id }) else { return }
        userStore.linkedLightGroups[idx].name = trimmed
        saveUserStore()
    }

    func openLinkedLightAudit(for group: LinkedLightGroup) {
        let mismatches = auditButtons(for: group)
        pendingLinkedLightAudit = PendingLinkedLightAudit(group: group, mismatches: mismatches)
    }

    func auditButtons(for group: LinkedLightGroup) -> [LinkedLightButtonMismatch] {
        let zSet = Set(group.zoneHrefs)
        var results: [LinkedLightButtonMismatch] = []

        for kp in primaryKeypads {
            for btn in kp.programmedButtons {
                for slot in [PresetSlot.primary, PresetSlot.secondary] {
                    guard let pHref = presetHref(for: btn, slot: slot) else { continue }
                    let assigns = assignmentsByPreset[pHref] ?? []
                    let relevant = assigns.filter { zSet.contains($0.zoneHref) }
                    guard !relevant.isEmpty else { continue }

                    let byZone = Dictionary(uniqueKeysWithValues: relevant.map { ($0.zoneHref, $0) })
                    let first = relevant[0]
                    let allPresent = group.zoneHrefs.allSatisfy { byZone[$0] != nil }
                    let allMatchValues = relevant.allSatisfy { a in
                        a.kind == first.kind && a.level == first.level && a.switchedOn == first.switchedOn
                    }

                    if !allPresent || !allMatchValues {
                        var summaryMap: [String: String] = [:]
                        var targetMap: [String: BehaviorTarget] = [:]
                        for zh in group.zoneHrefs {
                            summaryMap[zh] = byZone[zh]?.summaryValue ?? "not set"
                            if let a = byZone[zh] {
                                targetMap[zh] = BehaviorTarget(
                                    zoneHref: a.zoneHref,
                                    kind: a.kind,
                                    level: a.level ?? 0,
                                    switchedOn: a.switchedOn ?? false,
                                    fadeTime: a.fadeTime,
                                    delayTime: a.delayTime
                                )
                            }
                        }
                        // Prefer the primary circuit's target, or highest dimmed level if available
                        let preferredAssign: PresetAssignment = {
                            if let primaryHref = group.zoneHrefs.first, let p = byZone[primaryHref] {
                                return p
                            }
                            return relevant.max { ($0.level ?? 0) < ($1.level ?? 0) } ?? first
                        }()
                        let proposed = BehaviorTarget(
                            zoneHref: preferredAssign.zoneHref,
                            kind: preferredAssign.kind,
                            level: preferredAssign.level ?? 0,
                            switchedOn: preferredAssign.switchedOn ?? false,
                            fadeTime: preferredAssign.fadeTime,
                            delayTime: preferredAssign.delayTime
                        )
                        results.append(LinkedLightButtonMismatch(
                            keypad: kp,
                            button: btn,
                            slot: slot,
                            presetHref: pHref,
                            currentByZone: summaryMap,
                            currentTargetsByZone: targetMap,
                            proposedTarget: proposed
                        ))
                    }
                }
            }
        }
        return results
    }

    /// Harmonize all mismatched keypad buttons on RA3 hardware so every button sets all linked lights identically.
    func applyLinkedLightAudit(_ audit: PendingLinkedLightAudit) async {
        pendingLinkedLightAudit = nil
        guard let client = leapClient else { return }

        isSyncing = true
        statusBanner = "Syncing '\(audit.group.name)' across \(audit.mismatches.count) button\(audit.mismatches.count == 1 ? "" : "s")…"
        lastError = nil
        defer {
            isSyncing = false
            clearStatusBannerSoon()
        }

        do {
            for item in audit.mismatches {
                let current = assignmentsByPreset[item.presetHref] ?? []
                var targetsByZone = Dictionary(uniqueKeysWithValues: current.map { a in
                    (a.zoneHref, BehaviorTarget(
                        zoneHref: a.zoneHref,
                        kind: a.kind,
                        level: a.level ?? 0,
                        switchedOn: a.switchedOn ?? false,
                        fadeTime: a.fadeTime,
                        delayTime: a.delayTime
                    ))
                })
                for zh in audit.group.zoneHrefs {
                    var t = item.proposedTarget
                    t.zoneHref = zh
                    targetsByZone[zh] = t
                }
                let synced = try await LEAPSyncEngine.syncPreset(
                    client: client,
                    presetHref: item.presetHref,
                    desiredTargets: Array(targetsByZone.values),
                    currentAssignments: current
                )
                assignmentsByPreset[item.presetHref] = synced
            }
            rebuildIndices()
            if userStore.floorPlanRoomLinks.isEmpty && !areas.isEmpty {
                _ = autoConnectFloorPlanRooms(silent: true)
            }
            saveSystemCache()
            statusBanner = "Updated \(audit.mismatches.count) button\(audit.mismatches.count == 1 ? "" : "s") for '\(audit.group.name)'"
        } catch {
            lastError = error.localizedDescription
            statusBanner = nil
        }
    }

    /// Expand any target list so if one member of a LinkedLightGroup is present, all partners match it!
    func expandLinkedLightTargets(_ targets: [BehaviorTarget]) -> [BehaviorTarget] {
        var map = Dictionary(uniqueKeysWithValues: targets.map { ($0.zoneHref, $0) })
        for target in targets {
            if let grp = linkedLightGroup(for: target.zoneHref) {
                for partnerHref in grp.zoneHrefs where partnerHref != target.zoneHref {
                    var copy = target
                    copy.zoneHref = partnerHref
                    map[partnerHref] = copy
                }
            }
        }
        return Array(map.values)
    }

    private func suggestLinkedLightName(_ nameA: String, _ nameB: String) -> String {
        let wordsA = nameA.split(separator: " ")
        let wordsB = nameB.split(separator: " ")
        var common: [Substring] = []
        for (a, b) in zip(wordsA, wordsB) {
            if a.lowercased() == b.lowercased() {
                common.append(a)
            } else {
                break
            }
        }
        if !common.isEmpty {
            return common.joined(separator: " ") + "s"
        }
        return "\(nameA) & \(nameB)"
    }

    func toggleZone(_ zoneHref: String) {
        let current = zoneLevels[zoneHref] ?? 0
        setLiveZoneLevel(zoneHref, level: current > 0 ? 0 : 100, immediate: true)
    }

    func pressButtonLive(_ buttonHref: String) {
        handlePhysicalButtonPress(buttonHref: buttonHref)
        let label: String = {
            if let btn = buttonByHref[buttonHref], let kp = keypadByHref[btn.deviceHref] {
                return "\(displayName(for: kp)) · \(btn.displayLabel)"
            }
            return "Button"
        }()

        Task { @MainActor [weak self] in
            guard let self else { return }
            if !self.connectionState.isConnected || self.leapClient == nil {
                await self.connectAndSync()
            }
            guard let client = self.leapClient else {
                self.lastError = "Not connected to RadioRA 3 processor"
                return
            }
            do {
                try await client.pressButton(buttonHref: buttonHref)
                self.lastError = nil
                self.statusBanner = "Pressed \(label)"
                self.clearStatusBannerSoon()
            } catch {
                // Socket may have gone stale after sleep — auto-reconnect once and retry!
                await self.connectAndSync()
                if let freshClient = self.leapClient {
                    do {
                        try await freshClient.pressButton(buttonHref: buttonHref)
                        self.lastError = nil
                        self.statusBanner = "Pressed \(label)"
                        self.clearStatusBannerSoon()
                        return
                    } catch {
                        self.lastError = "Press failed: \(error.localizedDescription)"
                    }
                } else {
                    self.lastError = "Press failed: \(error.localizedDescription)"
                }
            }
        }
    }

    // MARK: - Locate (Hardware LED Identify, Gentle Light Breathing & Button Step-Through)

    func isFanOrUnsafeToPulse(_ zone: LutronZone) -> Bool {
        let lowerName = zone.name.lowercased()
        let lowerType = zone.controlType.lowercased()
        if lowerName.contains("fan") || lowerType.contains("fan") { return true }
        if lowerName.contains("sound") || lowerName.contains("exhaust") { return true }
        if lowerName.contains("unused") || lowerName.contains("heater") || lowerName.contains("humidifier") { return true }
        return false
    }

    func canIdentifyDevice(_ keypad: LutronKeypadDevice) -> Bool {
        !keypad.isPhantom && !keypad.isOccupancySensor && !keypad.deviceType.lowercased().contains("pico")
    }

    func isLocatingDevice(_ deviceHref: String) -> Bool {
        locateSession?.activeDeviceHref == deviceHref
    }

    func isLocatingZone(_ zoneHref: String) -> Bool {
        guard let sess = locateSession else { return false }
        let pHref = primaryZoneHref(for: zoneHref)
        switch sess.mode {
        case .device:
            return false
        case .zones(let list, _):
            return list.contains { primaryZoneHref(for: $0) == pHref }
        case .stepThrough(_, let list, let idx):
            guard idx >= 0, idx < list.count else { return false }
            return primaryZoneHref(for: list[idx]) == pHref
        }
    }

    func toggleLocateDevice(_ keypad: LutronKeypadDevice) {
        if isLocatingDevice(keypad.href) {
            stopLocate()
            return
        }
        guard canIdentifyDevice(keypad) else { return }
        guard let client = leapClient else {
            lastError = "Not connected to RadioRA 3 processor"
            return
        }

        stopLocate()
        let title = "\(roomName(for: keypad)) · \(displayName(for: keypad))"
        locateIdentifyingDeviceHref = keypad.href
        locateSession = ActiveLocateSession(mode: .device(deviceHref: keypad.href, title: title))

        locateTask = Task { [weak self] in
            do {
                try await client.startIdentify(deviceHref: keypad.href)
                try? await Task.sleep(for: .seconds(20))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self?.stopLocate()
                }
            } catch {
                await MainActor.run {
                    self?.lastError = "Could not flash '\(title)': \(error.localizedDescription)"
                    self?.stopLocate()
                }
            }
        }
    }

    func toggleLocateZone(_ zoneHref: String) {
        let pHref = primaryZoneHref(for: zoneHref)
        if case .zones(let list, _) = locateSession?.mode,
           list.count <= (linkedLightGroup(for: pHref)?.zoneHrefs.count ?? 1),
           list.contains(pHref) {
            stopLocate()
            return
        }
        guard let zone = zoneByHref[pHref] else { return }
        if isFanOrUnsafeToPulse(zone) {
            statusBanner = "Skipped pulsing '\(zone.name)' (fan load)"
            clearStatusBannerSoon()
            return
        }
        let targetHrefs = linkedLightGroup(for: pHref)?.zoneHrefs ?? [pHref]
        startZonePulse(zoneHrefs: targetHrefs, title: lightFullDisplayName(for: zone))
    }

    func togglePulseButtonLights(button: LutronButton, slot: PresetSlot) {
        guard let pHref = presetHref(for: button, slot: slot) else { return }
        let assigns = assignmentsByPreset[pHref] ?? []
        let pulseable = assigns.compactMap { a -> String? in
            guard let z = zoneByHref[a.zoneHref], !isFanOrUnsafeToPulse(z) else { return nil }
            return z.href
        }
        let unique = Array(Set(pulseable))
        guard !unique.isEmpty else {
            statusBanner = "No pulseable lights on this button"
            clearStatusBannerSoon()
            return
        }

        let title = "\(button.displayLabel) (\(unique.count) light\(unique.count == 1 ? "" : "s"))"
        if case .zones(_, let curTitle) = locateSession?.mode, curTitle == title {
            stopLocate()
            return
        }
        startZonePulse(zoneHrefs: unique, title: title)
    }

    func startStepThroughButton(button: LutronButton, slot: PresetSlot) {
        guard let pHref = presetHref(for: button, slot: slot) else { return }
        let assigns = assignmentsByPreset[pHref] ?? []
        var seenPrimary = Set<String>()
        var ordered: [String] = []
        for a in assigns {
            guard let z = zoneByHref[a.zoneHref], !isFanOrUnsafeToPulse(z) else { continue }
            let primary = primaryZoneHref(for: z.href)
            if seenPrimary.insert(primary).inserted {
                ordered.append(primary)
            }
        }
        ordered.sort { a, b in
            let na = zoneByHref[a].map { lightFullDisplayName(for: $0) } ?? a
            let nb = zoneByHref[b].map { lightFullDisplayName(for: $0) } ?? b
            return na.localizedCaseInsensitiveCompare(nb) == .orderedAscending
        }

        guard !ordered.isEmpty else {
            statusBanner = "No pulseable lights on this button"
            clearStatusBannerSoon()
            return
        }

        let kpName = keypadByHref[button.deviceHref].map { displayName(for: $0) } ?? "Keypad"
        let title = "\(kpName) · \(button.displayLabel)"
        activateStepThrough(buttonTitle: title, orderedPrimaryZoneHrefs: ordered, index: 0)
    }

    func stepThroughNext() {
        guard case .stepThrough(let title, let list, let idx) = locateSession?.mode, !list.isEmpty else { return }
        let nextIdx = (idx + 1) % list.count
        activateStepThrough(buttonTitle: title, orderedPrimaryZoneHrefs: list, index: nextIdx)
    }

    func stepThroughPrev() {
        guard case .stepThrough(let title, let list, let idx) = locateSession?.mode, !list.isEmpty else { return }
        let prevIdx = (idx - 1 + list.count) % list.count
        activateStepThrough(buttonTitle: title, orderedPrimaryZoneHrefs: list, index: prevIdx)
    }

    private func activateStepThrough(buttonTitle: String, orderedPrimaryZoneHrefs: [String], index: Int) {
        guard index >= 0, index < orderedPrimaryZoneHrefs.count else { return }
        let primaryHref = orderedPrimaryZoneHrefs[index]
        let memberHrefs = linkedLightGroup(for: primaryHref)?.zoneHrefs ?? [primaryHref]

        restoreAndClearLocateHardwareOnly()
        locateSession = ActiveLocateSession(mode: .stepThrough(
            buttonTitle: buttonTitle,
            orderedPrimaryZoneHrefs: orderedPrimaryZoneHrefs,
            currentIndex: index
        ))
        launchPulseLoop(zoneHrefs: memberHrefs, autoStopAfterSeconds: 20)
    }

    private func startZonePulse(zoneHrefs: [String], title: String) {
        restoreAndClearLocateHardwareOnly()
        locateSession = ActiveLocateSession(mode: .zones(zoneHrefs: zoneHrefs, title: title))
        launchPulseLoop(zoneHrefs: zoneHrefs, autoStopAfterSeconds: 15)
    }

    private func launchPulseLoop(zoneHrefs: [String], autoStopAfterSeconds: TimeInterval) {
        guard let client = leapClient else {
            lastError = "Not connected to RadioRA 3 processor"
            locateSession = nil
            return
        }

        // Snapshot exact original brightness of every zone we're about to breathe
        var saved: [String: Int] = [:]
        for zh in zoneHrefs {
            saved[zh] = zoneLevels[zh] ?? 0
            if let grp = linkedLightGroup(for: zh) {
                linkedGroupSuppressUntil[grp.id] = Date().addingTimeInterval(autoStopAfterSeconds + 2.0)
            }
        }
        locateSavedLevels = saved

        let zoneSpecs: [(href: String, isDimmed: Bool)] = zoneHrefs.compactMap { zh in
            guard let z = zoneByHref[zh] else { return nil }
            return (zh, z.isDimmed)
        }

        let deadline = Date().addingTimeInterval(autoStopAfterSeconds)

        locateTask = Task { [weak self] in
            var high = true
            while !Task.isCancelled && Date() < deadline {
                for spec in zoneSpecs {
                    let target = spec.isDimmed ? (high ? 100 : 15) : (high ? 100 : 0)
                    try? await client.setZoneLevel(
                        zoneHref: spec.href,
                        level: target,
                        isDimmed: spec.isDimmed,
                        fadeSeconds: spec.isDimmed ? 1.0 : nil
                    )
                }
                high.toggle()
                try? await Task.sleep(for: .milliseconds(950))
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.stopLocate()
            }
        }
    }

    private func restoreAndClearLocateHardwareOnly() {
        locateTask?.cancel()
        locateTask = nil

        if let devHref = locateIdentifyingDeviceHref, let client = leapClient {
            locateIdentifyingDeviceHref = nil
            Task {
                try? await client.stopIdentify(deviceHref: devHref)
            }
        }

        if !locateSavedLevels.isEmpty, let client = leapClient {
            let toRestore = locateSavedLevels
            locateSavedLevels = [:]
            for (zh, lvl) in toRestore {
                zoneLevels[zh] = lvl
                let isDimmed = zoneByHref[zh]?.isDimmed ?? true
                if let grp = linkedLightGroup(for: zh) {
                    linkedGroupSuppressUntil[grp.id] = Date().addingTimeInterval(1.5)
                }
                Task {
                    try? await client.setZoneLevel(
                        zoneHref: zh,
                        level: lvl,
                        isDimmed: isDimmed,
                        fadeSeconds: isDimmed ? 1.0 : nil
                    )
                }
            }
        }
    }

    func stopLocate() {
        restoreAndClearLocateHardwareOnly()
        locateSession = nil
    }

    // MARK: - Photo-Guided Setup Wizard (Gemini Vision + Floor Plan Placement)

    var canResumePhotoMapper: Bool {
        guard let path = userStore.lastPhotoFolderPath, !path.isEmpty else { return false }
        return FileManager.default.fileExists(atPath: path)
    }

    func resumePhotoMapper() {
        guard let path = userStore.lastPhotoFolderPath,
              FileManager.default.fileExists(atPath: path) else {
            openPhotoMapperPicker()
            return
        }
        startPhotoMapper(from: [URL(fileURLWithPath: path)], resuming: true)
    }

    func resetPhotoMapperProgress() {
        userStore.resolvedPhotoFiles.removeAll()
        userStore.lastPhotoFolderPath = nil
        saveUserStore()
        statusBanner = "Reset Photo Setup progress"
        clearStatusBannerSoon()
    }

    func openPhotoMapperPicker() {
        let panel = NSOpenPanel()
        panel.title = "Choose Folder or Photos of Your Keypads & Switches"
        panel.prompt = "Scan Photos"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .folder]
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        startPhotoMapper(from: panel.urls, resuming: false)
    }

    func startPhotoMapper(from urls: [URL], resuming: Bool = false) {
        stopLocate()
        photoScanTask?.cancel()
        placementTarget = nil
        mirrorPickSourceHref = nil
        lightLinkPickSourceHref = nil

        // Remember folder so user can Resume anytime without losing progress
        if let firstURL = urls.first {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: firstURL.path, isDirectory: &isDir) {
                let folderPath = isDir.boolValue ? firstURL.path : firstURL.deletingLastPathComponent().path
                if userStore.lastPhotoFolderPath != folderPath && !resuming {
                    userStore.resolvedPhotoFiles.removeAll()
                }
                userStore.lastPhotoFolderPath = folderPath
                saveUserStore()
            }
        }

        // Immediately show loading state on frame 1 (zero beachball!) while ImageIO loads thumbnails off main thread
        photoMapperSession = PhotoMapperSession(items: [], isLoadingPhotos: true, isScanning: false)
        viewMode = .floorPlan

        let apiKey = GeminiCopilotService.loadAPIKey()
        let catalog = PhotoMapperService.buildWallboxCatalog(from: self)
        let validWallboxIds = Set(allWallboxes.map(\.id))
        let priorResolved = userStore.resolvedPhotoFiles

        photoScanTask = Task.detached(priority: .userInitiated) { [weak self] in
            let loaded = PhotoMapperService.loadImagesOffMainThread(from: urls)
            if Task.isCancelled { return }

            guard !loaded.items.isEmpty else {
                await MainActor.run { [weak self] in
                    self?.photoMapperSession = nil
                    self?.lastError = loaded.skipped.isEmpty
                        ? "No readable photos found in selection."
                        : "No readable photos found (skipped: \(loaded.skipped.joined(separator: ", ")))."
                }
                return
            }

            // Restore any previously placed/skipped photo outcomes when resuming!
            var restoredItems = loaded.items
            var itemsToScan: [(UUID, URL)] = []
            for i in restoredItems.indices {
                let fname = restoredItems[i].filename
                if let savedOutcome = priorResolved[fname] {
                    if savedOutcome.hasPrefix("placed:") {
                        let wbId = String(savedOutcome.dropFirst("placed:".count))
                        restoredItems[i].outcome = .placed(wallboxId: wbId)
                        restoredItems[i].selectedWallboxId = wbId
                        restoredItems[i].matchedWallboxId = wbId
                        restoredItems[i].status = .ready
                    } else if savedOutcome == "duplicate" {
                        restoredItems[i].outcome = .ignoredDuplicate
                        restoredItems[i].status = .ready
                    } else {
                        restoredItems[i].outcome = .skipped
                        restoredItems[i].status = .ready
                    }
                } else {
                    itemsToScan.append((restoredItems[i].id, restoredItems[i].fileURL))
                }
            }

            let finalRestoredItems = restoredItems
            let hasItemsToScan = !itemsToScan.isEmpty
            let firstUnplacedIdx = finalRestoredItems.firstIndex(where: { $0.outcome == .unplaced }) ?? 0
            let alreadyDoneCount = finalRestoredItems.count - itemsToScan.count

            await MainActor.run { [weak self] in
                var session = PhotoMapperSession(
                    items: finalRestoredItems,
                    skippedFiles: loaded.skipped,
                    currentIndex: firstUnplacedIdx,
                    isLoadingPhotos: false,
                    isScanning: !apiKey.isEmpty && hasItemsToScan,
                    scannedCount: alreadyDoneCount,
                    errorMessage: apiKey.isEmpty ? "Add your Gemini API key in ✨ Assistant → Gemini Copilot for auto-matching (or pick wallboxes manually below)." : nil
                )
                if apiKey.isEmpty {
                    for i in session.items.indices { session.items[i].status = .ready }
                }
                self?.photoMapperSession = session
            }

            guard !apiKey.isEmpty, !itemsToScan.isEmpty else { return }

            let models = await GeminiCopilotService.discoverAvailableFlashModels(apiKey: apiKey)

            // Scan unresolved photos in concurrent batches of 3
            let batchSize = 3
            for start in stride(from: 0, to: itemsToScan.count, by: batchSize) {
                if Task.isCancelled { return }
                let batch = Array(itemsToScan[start..<min(start + batchSize, itemsToScan.count)])

                await MainActor.run { [weak self] in
                    guard var sess = self?.photoMapperSession else { return }
                    for (itemId, _) in batch {
                        if let i = sess.items.firstIndex(where: { $0.id == itemId }) {
                            sess.items[i].status = .scanning
                        }
                    }
                    self?.photoMapperSession = sess
                }

                await withTaskGroup(of: (UUID, Result<(Bool, String, FaceplateFinish, Int, [String], String?, [String], String, String), Error>).self) { group in
                    for (itemId, url) in batch {
                        group.addTask {
                            do {
                                let res = try await PhotoMapperService.analyzePhoto(
                                    fileURL: url,
                                    wallboxCatalog: catalog,
                                    models: models,
                                    apiKey: apiKey
                                )
                                return (itemId, .success(res))
                            } catch {
                                return (itemId, .failure(error))
                            }
                        }
                    }

                    for await (itemId, result) in group {
                        if Task.isCancelled { return }
                        await MainActor.run { [weak self] in
                            guard let self, var sess = self.photoMapperSession,
                                  let idx = sess.items.firstIndex(where: { $0.id == itemId }) else { return }
                            sess.scannedCount += 1
                            switch result {
                            case .success(let res):
                                sess.items[idx].status = .ready
                                sess.items[idx].isLutronControl = res.0
                                sess.items[idx].summary = res.1
                                sess.items[idx].detectedFinish = res.2
                                sess.items[idx].selectedFinish = res.2
                                sess.items[idx].gangCount = res.3
                                sess.items[idx].readEngravings = res.4
                                let validMatch = res.5.flatMap { validWallboxIds.contains($0) ? $0 : nil }
                                let validCands = res.6.filter { validWallboxIds.contains($0) }
                                sess.items[idx].matchedWallboxId = validMatch
                                sess.items[idx].candidateWallboxIds = validCands
                                sess.items[idx].confidence = res.7
                                sess.items[idx].reasoning = res.8
                                if sess.items[idx].selectedWallboxId == nil {
                                    sess.items[idx].selectedWallboxId = validMatch ?? validCands.first
                                }
                            case .failure(let err):
                                sess.items[idx].status = .failed(err.localizedDescription)
                            }
                            self.markPhotoDuplicates(in: &sess)
                            self.photoMapperSession = sess
                        }
                    }
                }
            }

            await MainActor.run { [weak self] in
                guard var sess = self?.photoMapperSession else { return }
                sess.isScanning = false
                self?.markPhotoDuplicates(in: &sess)
                self?.photoMapperSession = sess
            }
        }
    }

    private func markPhotoDuplicates(in session: inout PhotoMapperSession) {
        var firstByWallbox: [String: String] = [:]
        var firstByEngravingSig: [String: String] = [:]

        for i in session.items.indices {
            session.items[i].duplicateOfFilename = nil
            let item = session.items[i]
            guard item.isLutronControl, item.status == .ready else { continue }

            // 1. High-confidence match to the exact same wallbox
            if let wb = item.matchedWallboxId, item.confidence == "high" {
                if let prior = firstByWallbox[wb] {
                    session.items[i].duplicateOfFilename = prior
                    continue
                } else {
                    firstByWallbox[wb] = item.filename
                }
            }

            // 2. Same non-empty engraved button labels + same gang count
            let cleanedEngs = item.readEngravings
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty && $0 != "(blank)" && $0 != "blank" }
            if cleanedEngs.count >= 2 {
                let sig = "\(item.gangCount)::\(cleanedEngs.joined(separator: "|"))"
                if let prior = firstByEngravingSig[sig] {
                    session.items[i].duplicateOfFilename = prior
                } else {
                    firstByEngravingSig[sig] = item.filename
                }
            }
        }
    }

    func wallbox(byId id: String) -> LutronWallbox? {
        allWallboxes.first { $0.id == id }
    }

    func placeCurrentPhotoMapperItem(at planPoint: CGPoint, updatePin: Bool = true) {
        guard var sess = photoMapperSession,
              sess.currentIndex >= 0, sess.currentIndex < sess.items.count else { return }
        let idx = sess.currentIndex
        let item = sess.items[idx]
        guard let wbId = item.selectedWallboxId, let box = wallbox(byId: wbId) else { return }

        // Save the real photo once and share it across all ganged devices in this wallbox!
        let savedFilename = mediaStore.saveImage(from: item.fileURL, prefix: "photo_\(wbId)", preserveAlpha: false)
        let isSensorBox = box.devices.allSatisfy(\.isOccupancySensor)
        let snapResult = isSensorBox
            ? (point: planPoint, isHorizontalWall: true, snapped: false)
            : snapPointToNearestWall(planPoint)

        for (offsetIdx, dev) in box.devices.enumerated() {
            if updatePin {
                // Align multi-gang switches tightly along the snapped wall direction
                let step = Double(offsetIdx) * 0.42
                let px = snapResult.point.x + (snapResult.isHorizontalWall ? step : 0)
                let py = snapResult.point.y + (snapResult.isHorizontalWall ? 0 : step)
                userStore.keypadPins[dev.href] = PlanPin(x: px, y: py)
            }
            userStore.deviceFinishes[dev.href] = item.selectedFinish.rawValue
            if let fname = savedFilename {
                var m = media(for: dev.href)
                m.photoFilename = fname
                userStore.mediaByEntity[dev.href] = m
            }
        }

        if savedFilename != nil {
            mediaVersion += 1
        }
        userStore.resolvedPhotoFiles[item.filename] = "placed:\(wbId)"
        saveUserStore()
        stopLocate()

        sess.items[idx].outcome = .placed(wallboxId: wbId)
        advancePhotoMapperToNextUnplaced(in: &sess)
        photoMapperSession = sess

        statusBanner = "Placed '\(box.name)' (\(box.devices.count)-gang · \(item.selectedFinish.rawValue))"
        clearStatusBannerSoon()
    }

    func skipCurrentPhotoMapperItem(asDuplicate: Bool = false) {
        guard var sess = photoMapperSession,
              sess.currentIndex >= 0, sess.currentIndex < sess.items.count else { return }
        stopLocate()
        let fname = sess.items[sess.currentIndex].filename
        userStore.resolvedPhotoFiles[fname] = asDuplicate ? "duplicate" : "skipped"
        saveUserStore()
        sess.items[sess.currentIndex].outcome = asDuplicate ? .ignoredDuplicate : .skipped
        advancePhotoMapperToNextUnplaced(in: &sess)
        photoMapperSession = sess
    }

    private func advancePhotoMapperToNextUnplaced(in session: inout PhotoMapperSession) {
        let count = session.items.count
        guard count > 0 else { return }
        for step in 1...count {
            let next = (session.currentIndex + step) % count
            if session.items[next].outcome == .unplaced {
                session.currentIndex = next
                return
            }
        }
        // All photos resolved — stay on current or move +1
        if session.currentIndex + 1 < count {
            session.currentIndex += 1
        }
    }

    func cancelPhotoMapper() {
        photoScanTask?.cancel()
        photoScanTask = nil
        stopLocate()
        photoMapperSession = nil
    }

    // MARK: - Floor Plan Pin, Multi-Fixture Circuit & Media Management

    private func migrateLegacyZonePinsIfNeeded() {
        guard !userStore.zonePins.isEmpty else { return }
        var migrated = false
        for (zHref, pin) in userStore.zonePins {
            if (userStore.zoneFixtures[zHref] ?? []).isEmpty {
                let z = zoneByHref[zHref]
                let kind = FixtureVisualKind.infer(from: z?.name ?? "", isSwitched: z?.isSwitched ?? false)
                userStore.zoneFixtures[zHref] = [ZoneFixture(kind: kind, x: pin.x, y: pin.y)]
                migrated = true
            }
        }
        if migrated {
            userStore.zonePins.removeAll()
            saveUserStore()
        }
    }

    func placePin(for target: PlacementTarget, at point: CGPoint, bypassSnap: Bool = false) {
        let stayInRoom: Bool = {
            if case .area = selection { return true }
            return false
        }()

        switch target {
        case .fixture(let zHref, let kind):
            // Magnetic architectural placement (snaps to room center, wall-hug, sibling alignment, or 0.5' grid)
            let snapped = snapFixturePoint(point, bypassSnap: bypassSnap)
            let normalizedKind: FixtureVisualKind = kind.isLinear ? .downlight : kind
            let fx = ZoneFixture(kind: normalizedKind, x: snapped.point.x, y: snapped.point.y)
            userStore.zoneFixtures[zHref, default: []].append(fx)
            placementTarget = nil
            if stayInRoom {
                if isLocatingZone(zHref) { stopLocate() }
            } else {
                selection = .zone(primaryZoneHref(for: zHref))
            }
        case .keypad(let href):
            let isSensor = keypadByHref[href]?.isOccupancySensor ?? false
            let excl = keypadByHref[href].map { Set(wallboxSiblings(for: $0).map(\.href)) } ?? [href]
            let finalPt = snapWallControlPoint(point, excludingDeviceHrefs: excl, isSensor: isSensor, bypassSnap: bypassSnap).point
            let pin = PlanPin(x: finalPt.x, y: finalPt.y)
            if let kp = keypadByHref[href] {
                for sib in wallboxSiblings(for: kp) {
                    userStore.keypadPins[sib.href] = pin
                }
            } else {
                userStore.keypadPins[href] = pin
            }
            placementTarget = nil
            if stayInRoom {
                if isLocatingDevice(href) { stopLocate() }
            } else {
                selection = .keypad(href)
            }
        }
        saveUserStore()
    }

    /// Magnetic architectural snapping for lights & ceiling fixtures:
    /// Room Center -> Centerlines -> Wall-Hug (~8" off wall) -> Sibling Alignment & Equal Spacing -> 0.5' Grid.
    func snapFixturePoint(
        _ rawPt: CGPoint,
        excludingFixtureId: UUID? = nil,
        bypassSnap: Bool = false
    ) -> BlueprintSnapResult {
        if bypassSnap {
            return BlueprintSnapResult(point: rawPt, guides: [], badge: "Freehand")
        }

        var x = Double(rawPt.x)
        var y = Double(rawPt.y)
        var snappedX = false
        var snappedY = false
        var guides: [BlueprintSnapGuide] = []
        var badges: [String] = []

        // 1. Room Center & Centerlines
        if let fpRoom = floorPlanRoom(containingPlanPoint: rawPt) {
            let poly = fpRoom.cgPolygon
            let rMinX = poly.map { Double($0.x) }.min() ?? (x - 4)
            let rMaxX = poly.map { Double($0.x) }.max() ?? (x + 4)
            let rMinY = poly.map { Double($0.y) }.min() ?? (y - 4)
            let rMaxY = poly.map { Double($0.y) }.max() ?? (y + 4)

            let cx = fpRoom.labelPos.count >= 2 ? fpRoom.labelPos[0] : (rMinX + rMaxX) / 2.0
            let cy = fpRoom.labelPos.count >= 2 ? fpRoom.labelPos[1] : (rMinY + rMaxY) / 2.0

            if abs(x - cx) <= 0.95 && abs(y - cy) <= 0.95 {
                x = cx
                y = cy
                snappedX = true
                snappedY = true
                guides.append(BlueprintSnapGuide(kind: .roomCenter, from: CGPoint(x: rMinX, y: cy), to: CGPoint(x: rMaxX, y: cy)))
                guides.append(BlueprintSnapGuide(kind: .roomCenter, from: CGPoint(x: cx, y: rMinY), to: CGPoint(x: cx, y: rMaxY)))
                badges.append("Room Center")
            } else {
                if abs(x - cx) <= 0.48 {
                    x = cx
                    snappedX = true
                    guides.append(BlueprintSnapGuide(kind: .roomCenter, from: CGPoint(x: cx, y: rMinY), to: CGPoint(x: cx, y: rMaxY)))
                    badges.append("Centerline")
                }
                if abs(y - cy) <= 0.48 {
                    y = cy
                    snappedY = true
                    guides.append(BlueprintSnapGuide(kind: .roomCenter, from: CGPoint(x: rMinX, y: cy), to: CGPoint(x: rMaxX, y: cy)))
                    if !badges.contains("Centerline") { badges.append("Centerline") }
                }
            }
        }

        // 2. Wall-Hug Magnet (~0.65 ft / ~8" inside any wall face)
        let wallHugOffset = 0.65
        var bestVertDist = 1.25
        var bestVertX: Double?
        var bestVertSpan: (Double, Double)?
        var bestHorizDist = 1.25
        var bestHorizY: Double?
        var bestHorizSpan: (Double, Double)?

        for wall in apartment.walls {
            let wMinX = min(wall.x1, wall.x2)
            let wMaxX = max(wall.x1, wall.x2)
            let wMinY = min(wall.y1, wall.y2)
            let wMaxY = max(wall.y1, wall.y2)
            if wall.isHorizontal {
                guard !snappedY, x >= wMinX - 0.35, x <= wMaxX + 0.35 else { continue }
                let midY = (wMinY + wMaxY) / 2.0
                let faceY = y >= midY ? wMaxY : wMinY
                let dist = abs(y - faceY)
                if dist < bestHorizDist {
                    bestHorizDist = dist
                    bestHorizY = y >= midY ? (wMaxY + wallHugOffset) : (wMinY - wallHugOffset)
                    bestHorizSpan = (wMinX, wMaxX)
                }
            } else {
                guard !snappedX, y >= wMinY - 0.35, y <= wMaxY + 0.35 else { continue }
                let midX = (wMinX + wMaxX) / 2.0
                let faceX = x >= midX ? wMaxX : wMinX
                let dist = abs(x - faceX)
                if dist < bestVertDist {
                    bestVertDist = dist
                    bestVertX = x >= midX ? (wMaxX + wallHugOffset) : (wMinX - wallHugOffset)
                    bestVertSpan = (wMinY, wMaxY)
                }
            }
        }

        if let vx = bestVertX, let span = bestVertSpan {
            x = vx
            snappedX = true
            let lo = max(span.0, y - 4.0)
            let hi = min(span.1, y + 4.0)
            guides.append(BlueprintSnapGuide(kind: .wallHug, from: CGPoint(x: vx, y: lo), to: CGPoint(x: vx, y: hi)))
            badges.append("Along Wall")
        }
        if let hy = bestHorizY, let span = bestHorizSpan {
            y = hy
            snappedY = true
            let lo = max(span.0, x - 4.0)
            let hi = min(span.1, x + 4.0)
            guides.append(BlueprintSnapGuide(kind: .wallHug, from: CGPoint(x: lo, y: hy), to: CGPoint(x: hi, y: hy)))
            if !badges.contains("Along Wall") { badges.append("Along Wall") }
        }

        // 3. Sibling Fixture Alignment & Equal Spacing
        var nearbyFixtures: [CGPoint] = []
        for list in userStore.zoneFixtures.values {
            for fx in list {
                if let excl = excludingFixtureId, fx.id == excl { continue }
                let pt = fx.midpoint
                if hypot(Double(pt.x) - x, Double(pt.y) - y) <= 22.0 {
                    nearbyFixtures.append(pt)
                }
            }
        }

        if !snappedX {
            var bestDx = 0.50
            var matchPt: CGPoint?
            for pt in nearbyFixtures {
                let d = abs(Double(pt.x) - x)
                if d < bestDx {
                    bestDx = d
                    matchPt = pt
                }
            }
            if let mp = matchPt {
                x = Double(mp.x)
                snappedX = true
                guides.append(BlueprintSnapGuide(kind: .alignSibling, from: mp, to: CGPoint(x: x, y: y)))
                if !badges.contains("Aligned") { badges.append("Aligned") }
            }
        }

        if !snappedY {
            var bestDy = 0.50
            var matchPt: CGPoint?
            for pt in nearbyFixtures {
                let d = abs(Double(pt.y) - y)
                if d < bestDy {
                    bestDy = d
                    matchPt = pt
                }
            }
            if let mp = matchPt {
                y = Double(mp.y)
                snappedY = true
                guides.append(BlueprintSnapGuide(kind: .alignSibling, from: mp, to: CGPoint(x: x, y: y)))
                if !badges.contains("Aligned") { badges.append("Aligned") }
            }
        }

        // Equal-spacing snap when already aligned along one axis with 2+ existing fixtures
        if snappedX && !snappedY {
            let colYs = nearbyFixtures.filter { abs(Double($0.x) - x) < 0.25 }.map { Double($0.y) }.sorted()
            if colYs.count >= 2 {
                var candidates: [Double] = []
                for i in 0..<(colYs.count - 1) {
                    let gap = colYs[i + 1] - colYs[i]
                    guard gap >= 1.0 && gap <= 14.0 else { continue }
                    candidates.append(colYs[i + 1] + gap)
                    candidates.append(colYs[i] - gap)
                    candidates.append((colYs[i] + colYs[i + 1]) / 2.0)
                }
                if let best = candidates.min(by: { abs($0 - y) < abs($1 - y) }), abs(best - y) <= 0.55 {
                    y = best
                    snappedY = true
                    badges.append("Equal Spacing")
                }
            }
        } else if snappedY && !snappedX {
            let rowXs = nearbyFixtures.filter { abs(Double($0.y) - y) < 0.25 }.map { Double($0.x) }.sorted()
            if rowXs.count >= 2 {
                var candidates: [Double] = []
                for i in 0..<(rowXs.count - 1) {
                    let gap = rowXs[i + 1] - rowXs[i]
                    guard gap >= 1.0 && gap <= 14.0 else { continue }
                    candidates.append(rowXs[i + 1] + gap)
                    candidates.append(rowXs[i] - gap)
                    candidates.append((rowXs[i] + rowXs[i + 1]) / 2.0)
                }
                if let best = candidates.min(by: { abs($0 - x) < abs($1 - x) }), abs(best - x) <= 0.55 {
                    x = best
                    snappedX = true
                    badges.append("Equal Spacing")
                }
            }
        }

        // 4. Clean 0.5-ft Architectural Grid Fallback for any free axis
        if !snappedX { x = (x * 2.0).rounded() / 2.0 }
        if !snappedY { y = (y * 2.0).rounded() / 2.0 }

        // Refresh sibling guide endpoints so hairlines terminate exactly at final snapped point
        let finalPt = CGPoint(x: x, y: y)
        let finalizedGuides = guides.map { g -> BlueprintSnapGuide in
            if g.kind == .alignSibling {
                return BlueprintSnapGuide(kind: g.kind, from: g.from, to: finalPt)
            }
            return g
        }

        let badge = badges.isEmpty ? "0.5' Grid" : badges.joined(separator: " · ")
        return BlueprintSnapResult(point: finalPt, guides: finalizedGuides, badge: badge)
    }

    /// Magnetic wall-face snapping for switches, keypads & hidden dimmer banks.
    /// Snaps flush onto the interior wall face the cursor is on, and aligns Back-to-Back with opposite-wall controls!
    func snapWallControlPoint(
        _ rawPt: CGPoint,
        excludingDeviceHrefs: Set<String> = [],
        isSensor: Bool = false,
        bypassSnap: Bool = false
    ) -> BlueprintSnapResult {
        if isSensor {
            return snapFixturePoint(rawPt, bypassSnap: bypassSnap)
        }
        if bypassSnap {
            return BlueprintSnapResult(point: rawPt, guides: [], badge: "Freehand")
        }

        let rx = Double(rawPt.x)
        let ry = Double(rawPt.y)

        var bestDist = 1.85
        var foundWall = false
        var bestPt = rawPt
        var bestGuide: BlueprintSnapGuide?
        var isBackToBack = false

        for wall in apartment.walls {
            let wMinX = min(wall.x1, wall.x2)
            let wMaxX = max(wall.x1, wall.x2)
            let wMinY = min(wall.y1, wall.y2)
            let wMaxY = max(wall.y1, wall.y2)

            if wall.isHorizontal {
                let cx = max(wMinX, min(wMaxX, rx))
                let midY = (wMinY + wMaxY) / 2.0
                let faceY = ry >= midY ? wMaxY : wMinY
                let dist = hypot(rx - cx, ry - faceY)
                if dist < bestDist {
                    bestDist = dist
                    foundWall = true
                    let snappedY = ry >= midY ? (wMaxY + 0.06) : (wMinY - 0.06)
                    var snappedX = (cx * 4.0).rounded() / 4.0
                    var matchedBack = false
                    // Back-to-back alignment with a keypad/bank on the opposite face of this same wall!
                    for (href, pin) in userStore.keypadPins where !excludingDeviceHrefs.contains(href) {
                        if abs(pin.y - midY) <= 1.1 && abs(pin.x - cx) <= 0.9 {
                            snappedX = pin.x
                            matchedBack = true
                            break
                        }
                    }
                    bestPt = CGPoint(x: snappedX, y: snappedY)
                    isBackToBack = matchedBack
                    bestGuide = BlueprintSnapGuide(
                        kind: .wallHug,
                        from: CGPoint(x: max(wMinX, snappedX - 2.5), y: snappedY),
                        to: CGPoint(x: min(wMaxX, snappedX + 2.5), y: snappedY)
                    )
                }
            } else {
                let cy = max(wMinY, min(wMaxY, ry))
                let midX = (wMinX + wMaxX) / 2.0
                let faceX = rx >= midX ? wMaxX : wMinX
                let dist = hypot(rx - faceX, ry - cy)
                if dist < bestDist {
                    bestDist = dist
                    foundWall = true
                    let snappedX = rx >= midX ? (wMaxX + 0.06) : (wMinX - 0.06)
                    var snappedY = (cy * 4.0).rounded() / 4.0
                    var matchedBack = false
                    for (href, pin) in userStore.keypadPins where !excludingDeviceHrefs.contains(href) {
                        if abs(pin.x - midX) <= 1.1 && abs(pin.y - cy) <= 0.9 {
                            snappedY = pin.y
                            matchedBack = true
                            break
                        }
                    }
                    bestPt = CGPoint(x: snappedX, y: snappedY)
                    isBackToBack = matchedBack
                    bestGuide = BlueprintSnapGuide(
                        kind: .wallHug,
                        from: CGPoint(x: snappedX, y: max(wMinY, snappedY - 2.5)),
                        to: CGPoint(x: snappedX, y: min(wMaxY, snappedY + 2.5))
                    )
                }
            }
        }

        if foundWall {
            let guides = bestGuide.map { [$0] } ?? []
            return BlueprintSnapResult(point: bestPt, guides: guides, badge: isBackToBack ? "Back-to-Back" : "Wall Face")
        }

        let gx = (rx * 2.0).rounded() / 2.0
        let gy = (ry * 2.0).rounded() / 2.0
        return BlueprintSnapResult(point: CGPoint(x: gx, y: gy), guides: [], badge: "0.5' Grid")
    }

    /// Snaps a plan-coordinate point onto the nearest architectural wall if within `maxDistance` feet.
    func snapPointToNearestWall(_ pt: CGPoint, maxDistance: Double = 1.15) -> (point: CGPoint, isHorizontalWall: Bool, snapped: Bool) {
        let res = snapWallControlPoint(pt, isSensor: false, bypassSnap: false)
        return (res.point, true, res.badge == "Wall Face" || res.badge == "Back-to-Back")
    }

    func moveFixture(zoneHref: String, fixtureId: UUID, to point: CGPoint, bypassSnap: Bool = false) {
        guard var list = userStore.zoneFixtures[zoneHref],
              let idx = list.firstIndex(where: { $0.id == fixtureId }) else { return }
        let snappedPt = snapFixturePoint(point, excludingFixtureId: fixtureId, bypassSnap: bypassSnap).point
        if let x2 = list[idx].x2, let y2 = list[idx].y2 {
            let dx = snappedPt.x - list[idx].midpoint.x
            let dy = snappedPt.y - list[idx].midpoint.y
            list[idx].x += dx
            list[idx].y += dy
            list[idx].x2 = x2 + dx
            list[idx].y2 = y2 + dy
        } else {
            list[idx].x = snappedPt.x
            list[idx].y = snappedPt.y
        }
        userStore.zoneFixtures[zoneHref] = list
        saveUserStore()
    }

    func updateFixtureKind(zoneHref: String, fixtureId: UUID, kind: FixtureVisualKind) {
        guard var list = userStore.zoneFixtures[zoneHref],
              let idx = list.firstIndex(where: { $0.id == fixtureId }) else { return }
        list[idx].kind = kind
        if kind.isLinear && list[idx].x2 == nil {
            list[idx].x2 = list[idx].x + 4.0
            list[idx].y2 = list[idx].y
        } else if !kind.isLinear {
            list[idx].x2 = nil
            list[idx].y2 = nil
        }
        userStore.zoneFixtures[zoneHref] = list
        saveUserStore()
    }

    func removeFixture(zoneHref: String, fixtureId: UUID) {
        guard var list = userStore.zoneFixtures[zoneHref] else { return }
        list.removeAll { $0.id == fixtureId }
        if list.isEmpty {
            userStore.zoneFixtures.removeValue(forKey: zoneHref)
        } else {
            userStore.zoneFixtures[zoneHref] = list
        }
        saveUserStore()
    }

    func removeZonePin(_ zoneHref: String) {
        userStore.zonePins.removeValue(forKey: zoneHref)
        userStore.zoneFixtures.removeValue(forKey: zoneHref)
        saveUserStore()
    }

    func moveKeypadPin(_ keypadHref: String, to point: CGPoint, bypassSnap: Bool = false) {
        let isSensor = keypadByHref[keypadHref]?.isOccupancySensor ?? false
        let excl = keypadByHref[keypadHref].map { Set(wallboxSiblings(for: $0).map(\.href)) } ?? [keypadHref]
        let finalPt = snapWallControlPoint(point, excludingDeviceHrefs: excl, isSensor: isSensor, bypassSnap: bypassSnap).point
        let pin = PlanPin(x: finalPt.x, y: finalPt.y)
        if let kp = keypadByHref[keypadHref] {
            for sib in wallboxSiblings(for: kp) {
                userStore.keypadPins[sib.href] = pin
            }
        } else {
            userStore.keypadPins[keypadHref] = pin
        }
        saveUserStore()
    }

    func removeKeypadPin(_ keypadHref: String) {
        if let kp = keypadByHref[keypadHref] {
            for sib in wallboxSiblings(for: kp) {
                userStore.keypadPins.removeValue(forKey: sib.href)
            }
        } else {
            userStore.keypadPins.removeValue(forKey: keypadHref)
        }
        saveUserStore()
    }

    // MARK: - Media (Real Photos & Simplified Illustrations)

    func media(for entityKey: String) -> EntityMedia {
        userStore.mediaByEntity[entityKey] ?? EntityMedia()
    }

    func preferredPreviewImage(for entityKey: String) -> (image: NSImage, isIllustration: Bool)? {
        _ = mediaVersion
        let m = media(for: entityKey)
        if let ill = mediaStore.image(named: m.illustrationFilename) {
            return (ill, true)
        }
        if let photo = mediaStore.image(named: m.photoFilename) {
            return (photo, false)
        }
        return nil
    }

    func uploadPhoto(for entityKey: String, from url: URL) {
        guard let fname = mediaStore.saveImage(from: url, prefix: "photo_\(entityKey)", preserveAlpha: false) else { return }
        var m = media(for: entityKey)
        mediaStore.deleteImage(named: m.photoFilename)
        m.photoFilename = fname
        userStore.mediaByEntity[entityKey] = m
        mediaVersion += 1
        saveUserStore()
    }

    func uploadIllustration(for entityKey: String, from url: URL) {
        guard let fname = mediaStore.saveImage(from: url, prefix: "sketch_\(entityKey)", preserveAlpha: true) else { return }
        var m = media(for: entityKey)
        mediaStore.deleteImage(named: m.illustrationFilename)
        m.illustrationFilename = fname
        userStore.mediaByEntity[entityKey] = m
        mediaVersion += 1
        saveUserStore()
    }

    func removeMediaImage(for entityKey: String, isIllustration: Bool) {
        var m = media(for: entityKey)
        if isIllustration {
            mediaStore.deleteImage(named: m.illustrationFilename)
            m.illustrationFilename = nil
        } else {
            mediaStore.deleteImage(named: m.photoFilename)
            m.photoFilename = nil
        }
        userStore.mediaByEntity[entityKey] = m
        mediaVersion += 1
        saveUserStore()
    }

    func setLocationNote(for entityKey: String, note: String) {
        var m = media(for: entityKey)
        m.locationNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        userStore.mediaByEntity[entityKey] = m
        saveUserStore()
    }

    // MARK: - Capture Current Look (Snapshot Live Room/Home Levels -> Button!) & Printable Cheat Sheet

    /// Snapshots current live RA3 levels into a list of BehaviorTargets, respecting every light's Low-End Trim!
    func capturedLiveTargets(from existing: [BehaviorTarget]) -> [BehaviorTarget] {
        existing.map { t in
            var copy = t
            let live = zoneLevels[t.zoneHref] ?? 0
            if t.kind == .switched {
                copy.switchedOn = live > 0
                copy.level = 0
            } else {
                var lvl = max(0, min(100, live))
                if lvl > 0, let minTrim = lowEndTrim(for: primaryZoneHref(for: t.zoneHref)), lvl < minTrim {
                    lvl = minTrim
                }
                copy.level = lvl
            }
            return copy
        }
    }

    /// Exports a live printable HTML cheat sheet of the entire home's keypads & opens it in the browser.
    func exportPrintableCheatSheet() {
        if let url = CheatSheetExporter.exportAndOpen(from: self) {
            statusBanner = "Opened \(url.lastPathComponent) — press ⌘P to print"
            clearStatusBannerSoon()
        } else {
            lastError = "Could not export lighting cheat sheet."
        }
    }

    /// Returns whether a keypad button's programmed preset currently matches live RA3 light levels (within ±2%).
    func isButtonCurrentlyActive(_ button: LutronButton, slot: PresetSlot = .primary) -> Bool {
        guard let pHref = presetHref(for: button, slot: slot),
              let assigns = assignmentsByPreset[pHref],
              !assigns.isEmpty else { return false }
        for a in assigns {
            let live = zoneLevels[a.zoneHref] ?? 0
            if a.kind == .switched {
                let wantOn = a.switchedOn ?? false
                if (live > 0) != wantOn { return false }
            } else {
                let want = a.level ?? 0
                if abs(live - want) > 2 { return false }
            }
        }
        return true
    }

    /// Ambient name of the currently active main-space scene, if live levels match one of the main keypad's buttons.
    var activeHomeSceneName: String? {
        let mainKp: LutronKeypadDevice? = {
            if let firstGroup = userStore.mirrorGroups.first,
               let leadHref = firstGroup.keypadHrefs.first,
               let lead = keypadByHref[leadHref],
               lead.programmedButtons.count >= 3 {
                return lead
            }
            return primaryKeypads.max { $0.programmedButtons.count < $1.programmedButtons.count }
        }()
        guard let kp = mainKp else { return nil }
        return kp.programmedButtons.first { isButtonCurrentlyActive($0) }?.displayLabel
    }

    /// Running non-light utility loads (e.g., exhaust fans, sound machines) that are easy to forget out of sight.
    var runningUtilityLoads: [LutronZone] {
        displayZones.filter { z in
            isFanOrUnsafeToPulse(z) && (zoneLevels[primaryZoneHref(for: z.href)] ?? 0) > 0
        }.sorted { (roomName(for: $0), $0.name) < (roomName(for: $1), $1.name) }
    }

    /// Rooms currently reporting live motion occupancy via a RadioRA 3 sensor.
    var occupiedSensorRooms: [(room: DimwitRoom, sensor: LutronKeypadDevice)] {
        keypads.filter(\.isOccupancySensor).compactMap { sensor in
            guard isOccupied(sensor), let r = room(byId: roomId(for: sensor)) else { return nil }
            return (r, sensor)
        }
    }

    /// Sensors reporting low battery or degraded availability.
    var attentionSensors: [(sensor: LutronKeypadDevice, note: String)] {
        keypads.filter(\.isOccupancySensor).compactMap { sensor in
            if let b = sensorBattery[sensor.href], b.lowercased().contains("low") {
                return (sensor, "Low battery")
            }
            if let a = sensorAvailability[sensor.href], !a.isEmpty, a.lowercased() != "available" {
                return (sensor, a)
            }
            return nil
        }
    }

    // MARK: - OOP Shared Behaviors ("Classes") & Pointer Operations

    @discardableResult
    func createBehavior(name: String, colorHex: String = "#F59E0B", targets: [BehaviorTarget] = []) -> LightingBehavior {
        let beh = LightingBehavior(name: name, colorHex: colorHex, targets: targets)
        userStore.behaviors.append(beh)
        rebuildIndices()
        saveUserStore()
        return beh
    }

    func deleteBehavior(_ id: UUID) {
        userStore.behaviors.removeAll { $0.id == id }
        userStore.pointers.removeAll { $0.behaviorId == id }
        userStore.pinnedHomeItems.removeAll { $0 == .scene(id) }
        if selection == .behavior(id) { selection = .none }
        rebuildIndices()
        saveUserStore()
    }

    /// Promote an existing physical button's current RA3 assignments into a brand-new Shared Scene & link it (plus any mirrored twins!).
    @discardableResult
    func promoteButtonToBehavior(button: LutronButton, slot: PresetSlot, name: String) -> LightingBehavior {
        let pHref = presetHref(for: button, slot: slot)
        let existing = pHref.flatMap { assignmentsByPreset[$0] } ?? []
        let targets = existing.map { a in
            BehaviorTarget(
                zoneHref: a.zoneHref,
                kind: a.kind,
                level: a.level ?? 0,
                switchedOn: a.switchedOn ?? false,
                fadeTime: a.fadeTime,
                delayTime: a.delayTime
            )
        }
        let palette = ["#F59E0B", "#38BDF8", "#A78BFA", "#34D399", "#FB7185", "#F97316"]
        let color = palette[userStore.behaviors.count % palette.count]
        let beh = createBehavior(name: name, colorHex: color, targets: targets)

        // Link this button AND every mirrored twin button!
        for mBtn in mirroredButtons(for: button) {
            let ptrKey = "\(mBtn.href)::\(slot.rawValue)"
            userStore.pointers.removeAll { $0.id == ptrKey }
            userStore.pointers.append(ButtonPointer(buttonHref: mBtn.href, slot: slot, behaviorId: beh.id, lastSyncedAt: Date()))
        }
        rebuildIndices()
        saveUserStore()
        return beh
    }

    /// Link a physical button's preset (plus all its mirrored twins!) to a Shared Scene and push to RA3 hardware immediately.
    func linkButton(button: LutronButton, slot: PresetSlot, to behaviorId: UUID) async {
        guard let beh = behaviorById[behaviorId] else { return }
        let targetsToLink = mirroredButtons(for: button)

        for mBtn in targetsToLink {
            let ptrKey = "\(mBtn.href)::\(slot.rawValue)"
            userStore.pointers.removeAll { $0.id == ptrKey }
            userStore.pointers.append(ButtonPointer(buttonHref: mBtn.href, slot: slot, behaviorId: behaviorId, lastSyncedAt: nil))
        }
        rebuildIndices()
        saveUserStore()

        let compiled = compiledTargets(for: beh)
        for mBtn in targetsToLink {
            guard let pHref = presetHref(for: mBtn, slot: slot) else { continue }
            let ptrKey = "\(mBtn.href)::\(slot.rawValue)"
            await pushTargetsToHardwarePreset(presetHref: pHref, targets: compiled, markPointerKey: ptrKey)
        }
    }

    /// Detach a button (plus any mirrored twins so twins remain 100% identical) from its Scene.
    /// Scenes remain available (including unmapped scenes) until explicitly deleted.
    func breakLink(buttonHref: String, slot: PresetSlot) {
        if let btn = buttonByHref[buttonHref] {
            for mBtn in mirroredButtons(for: btn) {
                let ptrKey = "\(mBtn.href)::\(slot.rawValue)"
                userStore.pointers.removeAll { $0.id == ptrKey }
            }
        } else {
            let ptrKey = "\(buttonHref)::\(slot.rawValue)"
            userStore.pointers.removeAll { $0.id == ptrKey }
        }
        rebuildIndices()
        saveUserStore()
    }

    /// Save edits to a Scene (`LightingBehavior`) and push compiled diffs to EVERY linked keypad button on RA3 hardware!
    func saveBehaviorAndPushAll(_ updated: LightingBehavior) async {
        guard let idx = userStore.behaviors.firstIndex(where: { $0.id == updated.id }) else { return }
        var copy = updated
        // Strip redundant direct targets already owned by bound RoomPresets so presets stay authoritative
        var presetOwnedZones: Set<String> = []
        for ref in copy.roomPresetRefs {
            if let rp = roomPresetById[ref.presetId] {
                for t in expandLinkedLightTargets(rp.targets) {
                    presetOwnedZones.insert(t.zoneHref)
                }
            }
        }
        copy.targets = expandLinkedLightTargets(copy.targets).filter { !presetOwnedZones.contains($0.zoneHref) }
        copy.updatedAt = Date()
        userStore.behaviors[idx] = copy
        rebuildIndices()
        saveUserStore()

        let linked = userStore.pointers.filter { $0.behaviorId == copy.id }
        guard !linked.isEmpty, let client = leapClient else { return }

        isSyncing = true
        statusBanner = "Pushing '\(copy.name)' to \(linked.count) button(s)…"
        lastError = nil
        defer {
            isSyncing = false
            statusBanner = nil
        }

        let compiledBase = compiledTargets(for: copy)
        do {
            for ptr in linked {
                guard let btn = buttonByHref[ptr.buttonHref],
                      let pHref = presetHref(for: btn, slot: ptr.slot) else { continue }
                let current = assignmentsByPreset[pHref] ?? []
                let resolved = expandLinkedLightTargets(ptr.resolvedTargets(fromCompiledBase: compiledBase))
                let synced = try await LEAPSyncEngine.syncPreset(
                    client: client,
                    presetHref: pHref,
                    desiredTargets: resolved,
                    currentAssignments: current
                )
                assignmentsByPreset[pHref] = synced
                if let pIdx = userStore.pointers.firstIndex(where: { $0.id == ptr.id }) {
                    userStore.pointers[pIdx].lastSyncedAt = Date()
                }
            }
            // Refresh project timestamp so our own write doesn't look like external drift
            if let projR = try? await client.read("/project"),
               let projDict = projR.body?["Project"] as? [String: Any],
               let ts = projDict["ProjectModifiedTimestamp"] as? [String: Any],
               let y = ts["Year"] as? Int, let mo = ts["Month"] as? Int, let d = ts["Day"] as? Int,
               let h = ts["Hour"] as? Int, let mi = ts["Minute"] as? Int, let s = ts["Second"] as? Int {
                projectModifiedTimestamp = LutronTimestamp(Year: y, Month: mo, Day: d, Hour: h, Minute: mi, Second: s, Utc: ts["Utc"] as? String)
            }
            rebuildIndices()
            saveUserStore()
            saveSystemCache()
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Edit an unlinked/custom button's preset directly on RA3 hardware (and automatically mirror to all twin keypads!).
    func saveStandalonePreset(button: LutronButton, slot: PresetSlot, targets: [BehaviorTarget]) async {
        let expanded = expandLinkedLightTargets(targets)
        let targetsToUpdate = mirroredButtons(for: button)
        for mBtn in targetsToUpdate {
            guard let pHref = presetHref(for: mBtn, slot: slot) else { continue }
            await pushTargetsToHardwarePreset(presetHref: pHref, targets: expanded, markPointerKey: nil)
        }
        if targetsToUpdate.count > 1 {
            statusBanner = "Updated \(targetsToUpdate.count) linked keypads on RA3"
            clearStatusBannerSoon()
        }
    }

    /// Edit a motion sensor's Occupied or Unoccupied preset directly on RA3 hardware.
    func saveSensorPreset(presetHref: String, label: String, targets: [BehaviorTarget]) async {
        let expanded = expandLinkedLightTargets(targets)
        await pushTargetsToHardwarePreset(presetHref: presetHref, targets: expanded, markPointerKey: nil)
        statusBanner = "Updated motion sensor (\(label)) on RA3"
        clearStatusBannerSoon()
    }

    /// Preview/test a list of light targets live in the room with authentic Lutron fade timing.
    func previewTargetsLive(_ targets: [BehaviorTarget]) {
        let expanded = expandLinkedLightTargets(targets)
        for t in expanded {
            let lvl = t.kind == .dimmed ? t.level : (t.switchedOn ? 100 : 0)
            let fade: Double? = t.kind == .dimmed ? (Double(t.fadeTime) ?? 2.0) : nil
            setLiveZoneLevel(t.zoneHref, level: lvl, immediate: true, fadeSeconds: fade)
        }
    }

    /// Drift resolution: push OOP class (with this button's local overrides!) -> button hardware
    func resolveDriftPushClass(pointer: ButtonPointer) async {
        guard let beh = behaviorById[pointer.behaviorId],
              let btn = buttonByHref[pointer.buttonHref],
              let pHref = presetHref(for: btn, slot: pointer.slot) else { return }
        let resolved = expandLinkedLightTargets(pointer.resolvedTargets(fromCompiledBase: compiledTargets(for: beh)))
        await pushTargetsToHardwarePreset(presetHref: pHref, targets: resolved, markPointerKey: pointer.id)
    }

    // MARK: - Room Presets & 1-Level Scene Compiler

    /// All saved RoomPresets belonging to a room, sorted automatically brightest → darkest by lighting average (utility loads excluded; Off always last).
    func roomPresets(forRoom roomId: String) -> [RoomPreset] {
        userStore.roomPresets
            .filter { $0.roomId == roomId }
            .sorted { a, b in
                compareRoomPresetBrightness(a.targets, nameA: a.name, b.targets, nameB: b.name)
            }
    }

    /// Computes lighting-only brightness metrics (excluding utility loads like fans & sound machines) for automatic brightest → darkest sorting.
    private func lightingBrightnessMetrics(for targets: [BehaviorTarget]) -> (allOff: Bool, avg: Double, litCount: Int, totalCount: Int) {
        let lightingTargets = targets.filter { t in
            guard let z = zoneByHref[t.zoneHref] else { return true }
            return !isFanOrUnsafeToPulse(z)
        }
        guard !lightingTargets.isEmpty else {
            return (true, 0, 0, targets.count)
        }
        var sum = 0
        var lit = 0
        for t in lightingTargets {
            let lvl = t.kind == .dimmed ? t.level : (t.switchedOn ? 100 : 0)
            sum += lvl
            if lvl > 0 { lit += 1 }
        }
        let avg = Double(sum) / Double(lightingTargets.count)
        return (lit == 0, avg, lit, lightingTargets.count)
    }

    private func compareRoomPresetBrightness(_ targetsA: [BehaviorTarget], nameA: String, _ targetsB: [BehaviorTarget], nameB: String) -> Bool {
        let mA = lightingBrightnessMetrics(for: targetsA)
        let mB = lightingBrightnessMetrics(for: targetsB)
        // 1. Any lit preset always precedes All-Off presets
        if mA.allOff != mB.allOff { return !mA.allOff }
        // 2. Higher average lighting brightness comes first
        if abs(mA.avg - mB.avg) > 0.05 { return mA.avg > mB.avg }
        // 3. Tie-break: more lit lights, then more total lighting targets, then alphabetical
        if mA.litCount != mB.litCount { return mA.litCount > mB.litCount }
        if mA.totalCount != mB.totalCount { return mA.totalCount > mB.totalCount }
        return nameA.localizedCaseInsensitiveCompare(nameB) == .orderedAscending
    }

    /// Deterministic 1-level compiler: merges bound RoomPresets over direct/custom targets and expands Linked Lights.
    func compiledTargets(roomBindings: [RoomPresetBinding], directTargets: [BehaviorTarget]) -> [BehaviorTarget] {
        var map: [String: BehaviorTarget] = [:]
        for t in expandLinkedLightTargets(directTargets) {
            map[t.zoneHref] = t
        }
        for binding in roomBindings {
            guard let preset = roomPresetById[binding.presetId] else { continue }
            for t in expandLinkedLightTargets(preset.targets) {
                map[t.zoneHref] = t
            }
        }
        return map.values.sorted { $0.zoneHref < $1.zoneHref }
    }

    /// Compiled flat targets for a Scene (`LightingBehavior`), resolving all 1-level `roomPresetRefs`.
    func compiledTargets(for behavior: LightingBehavior) -> [BehaviorTarget] {
        compiledTargets(roomBindings: behavior.roomPresetRefs, directTargets: behavior.targets)
    }

    /// Active room preset bindings for a button (inheriting from its Scene if linked, otherwise its own bindings).
    func effectiveRoomBindings(forButtonHref buttonHref: String, slot: PresetSlot) -> [RoomPresetBinding] {
        let key = "\(buttonHref)::\(slot.rawValue)"
        if let ptr = pointer(for: buttonHref, slot: slot), let beh = behaviorById[ptr.behaviorId] {
            return beh.roomPresetRefs
        }
        return userStore.buttonRoomBindings[key] ?? []
    }

    /// True if every target in this RoomPreset matches the real-time live levels right now (±2% for dimmers).
    func isRoomPresetLiveMatch(_ preset: RoomPreset) -> Bool {
        let expanded = expandLinkedLightTargets(preset.targets)
        guard !expanded.isEmpty else { return false }
        for t in expanded {
            let live = zoneLevels[t.zoneHref] ?? 0
            switch t.kind {
            case .dimmed:
                if t.level == 0 {
                    if live != 0 { return false }
                } else {
                    if abs(live - t.level) > 2 { return false }
                }
            case .switched:
                if t.switchedOn != (live > 0) { return false }
            }
        }
        return true
    }

    /// Live-activates a RoomPreset directly over LEAP right now (no wall button required).
    func activateRoomPreset(_ preset: RoomPreset) {
        previewTargetsLive(preset.targets)
        let rName = room(byId: preset.roomId)?.name ?? "Room"
        statusBanner = "Activated \(rName) · \(preset.name)"
        clearStatusBannerSoon()
    }

    /// True if every lighting target in this Scene matches real-time live levels (±2% for dimmers).
    func isSceneLiveMatch(_ scene: LightingBehavior) -> Bool {
        let expanded = compiledTargets(for: scene)
        guard !expanded.isEmpty else { return false }
        for t in expanded {
            let live = zoneLevels[t.zoneHref] ?? 0
            switch t.kind {
            case .dimmed:
                if t.level == 0 {
                    if live != 0 { return false }
                } else {
                    if abs(live - t.level) > 2 { return false }
                }
            case .switched:
                if t.switchedOn != (live > 0) { return false }
            }
        }
        return true
    }

    /// Live-activates any Scene (mapped or unmapped, e.g. Party / Cleaning) directly over LEAP right now.
    func activateScene(_ scene: LightingBehavior) {
        let targets = compiledTargets(for: scene)
        guard !targets.isEmpty else { return }
        previewTargetsLive(targets)
        statusBanner = "Activated Scene '\(scene.name)' (\(targets.count) light\(targets.count == 1 ? "" : "s"))"
        clearStatusBannerSoon()
    }

    /// Captures the current live dimmer/switch state of a room into a new RoomPreset.
    @discardableResult
    func snapshotRoomPreset(roomId: String, name: String) -> RoomPreset {
        let roomZones = zones.filter { self.roomId(for: $0) == roomId }
        var targets: [BehaviorTarget] = []
        for z in roomZones {
            let lvl = zoneLevels[z.href] ?? 0
            // Skip utility fans/sound machines unless currently turned on so snapshots stay clean
            if isFanOrUnsafeToPulse(z) && lvl == 0 { continue }
            if z.isSwitched {
                targets.append(BehaviorTarget(zoneHref: z.href, kind: .switched, level: lvl > 0 ? 100 : 0, switchedOn: lvl > 0, fadeTime: "0", delayTime: "0"))
            } else {
                targets.append(BehaviorTarget(zoneHref: z.href, kind: .dimmed, level: lvl, switchedOn: lvl > 0, fadeTime: "2", delayTime: "0"))
            }
        }
        return createRoomPreset(roomId: roomId, name: name, targets: targets)
    }

    @discardableResult
    func createRoomPreset(roomId: String, name: String, targets: [BehaviorTarget]) -> RoomPreset {
        let expanded = expandLinkedLightTargets(targets)
        let preset = RoomPreset(roomId: roomId, name: name.trimmingCharacters(in: .whitespacesAndNewlines), targets: expanded)
        userStore.roomPresets.append(preset)
        rebuildIndices()
        saveUserStore()
        return preset
    }

    func deleteRoomPreset(_ id: UUID) {
        // Materialize preset targets back into any Scene that referenced it so nothing is lost
        if let preset = roomPresetById[id] {
            let expanded = expandLinkedLightTargets(preset.targets)
            for idx in userStore.behaviors.indices {
                if userStore.behaviors[idx].roomPresetRefs.contains(where: { $0.presetId == id }) {
                    userStore.behaviors[idx].roomPresetRefs.removeAll { $0.presetId == id }
                    var map = Dictionary(uniqueKeysWithValues: userStore.behaviors[idx].targets.map { ($0.zoneHref, $0) })
                    for t in expanded { map[t.zoneHref] = t }
                    userStore.behaviors[idx].targets = map.values.sorted { $0.zoneHref < $1.zoneHref }
                }
            }
        }
        for key in Array(userStore.buttonRoomBindings.keys) {
            userStore.buttonRoomBindings[key]?.removeAll { $0.presetId == id }
            if userStore.buttonRoomBindings[key]?.isEmpty == true {
                userStore.buttonRoomBindings.removeValue(forKey: key)
            }
        }
        userStore.roomPresets.removeAll { $0.id == id }
        userStore.pinnedHomeItems.removeAll { $0 == .roomPreset(id) }
        if focusedRoomPresetId == id { focusedRoomPresetId = nil }
        rebuildIndices()
        saveUserStore()
    }

    /// Saves edits to a RoomPreset and compiles + pushes updates to EVERY Scene & Button referencing it on RA3!
    /// Preserves unrelated lights in the same room on partial presets (e.g. closet lights alongside a bedroom lighting preset).
    func saveRoomPresetAndPushAll(_ updated: RoomPreset) async {
        guard let idx = userStore.roomPresets.firstIndex(where: { $0.id == updated.id }) else { return }
        let oldZoneSet = Set(expandLinkedLightTargets(userStore.roomPresets[idx].targets).map(\.zoneHref))
        var copy = updated
        copy.targets = expandLinkedLightTargets(copy.targets)
        let newZoneSet = Set(copy.targets.map(\.zoneHref))
        let ownedByPreset = oldZoneSet.union(newZoneSet)
        copy.updatedAt = Date()
        userStore.roomPresets[idx] = copy
        rebuildIndices()
        saveUserStore()

        // 1. Update all Scenes referencing this preset
        let affectedScenes = userStore.behaviors.filter { $0.roomPresetRefs.contains { $0.presetId == copy.id } }
        var pushedButtonKeys: Set<String> = []

        for scene in affectedScenes {
            await saveBehaviorAndPushAll(scene)
            for ptr in userStore.pointers where ptr.behaviorId == scene.id {
                pushedButtonKeys.insert(ptr.id)
            }
        }

        // 2. Update all standalone buttons referencing this preset (not already covered by a Scene)
        for (btnKey, bindings) in userStore.buttonRoomBindings where bindings.contains(where: { $0.presetId == copy.id }) {
            guard !pushedButtonKeys.contains(btnKey) else { continue }
            let parts = btnKey.components(separatedBy: "::")
            guard parts.count == 2,
                  let btn = buttonByHref[parts[0]],
                  let slot = PresetSlot(rawValue: parts[1]),
                  let pHref = presetHref(for: btn, slot: slot) else { continue }

            let current = assignmentsByPreset[pHref] ?? []
            let direct = current.map { a in
                BehaviorTarget(zoneHref: a.zoneHref, kind: a.kind, level: a.level ?? 0, switchedOn: a.switchedOn ?? false, fadeTime: a.fadeTime, delayTime: a.delayTime)
            }.filter { !ownedByPreset.contains($0.zoneHref) }
            let compiled = compiledTargets(roomBindings: bindings, directTargets: direct)
            await pushTargetsToHardwarePreset(presetHref: pHref, targets: compiled, markPointerKey: nil)
            pushedButtonKeys.insert(btnKey)
        }

        let rName = room(byId: copy.roomId)?.name ?? "Room"
        let totalButtons = pushedButtonKeys.count
        if totalButtons > 0 {
            statusBanner = "Updated '\(rName) · \(copy.name)' across \(totalButtons) button\(totalButtons == 1 ? "" : "s") on RA3"
        } else {
            statusBanner = "Saved '\(rName) · \(copy.name)'"
        }
        clearStatusBannerSoon()
    }

    /// All Scenes and standalone Buttons referencing a RoomPreset ("Used by" provenance, deduplicated by mirror group).
    func usages(of presetId: UUID) -> [RoomPresetUsage] {
        var result: [RoomPresetUsage] = []
        for beh in userStore.behaviors where beh.roomPresetRefs.contains(where: { $0.presetId == presetId }) {
            let btnCount = linkedButtons(for: beh.id).count
            let sub = btnCount > 0 ? "Scene · \(btnCount) button\(btnCount == 1 ? "" : "s")" : "Unmapped Scene"
            result.append(RoomPresetUsage(id: "scene::\(beh.id.uuidString)", title: beh.name, subtitle: sub, kind: .scene(beh.id)))
        }

        var seenMirrorSlot: Set<String> = []
        for (btnKey, bindings) in userStore.buttonRoomBindings where bindings.contains(where: { $0.presetId == presetId }) {
            let parts = btnKey.components(separatedBy: "::")
            guard parts.count == 2,
                  let btn = buttonByHref[parts[0]],
                  let kp = keypadByHref[btn.deviceHref],
                  let slot = PresetSlot(rawValue: parts[1]) else { continue }
            if pointer(for: btn.href, slot: slot) != nil { continue }

            if let mg = mirrorGroup(for: kp.href) {
                let dedupe = "\(mg.id.uuidString)::\(btn.buttonNumber)::\(slot.rawValue)"
                if !seenMirrorSlot.insert(dedupe).inserted { continue }
                result.append(RoomPresetUsage(
                    id: "btn::\(btnKey)",
                    title: "\(mg.name) · #\(btn.buttonNumber) \(btn.displayLabel)",
                    subtitle: "Mirrored Keypads",
                    kind: .button(keypadHref: kp.href, buttonHref: btn.href, slot: slot)
                ))
            } else {
                result.append(RoomPresetUsage(
                    id: "btn::\(btnKey)",
                    title: "\(displayName(for: kp)) · #\(btn.buttonNumber) \(btn.displayLabel)",
                    subtitle: roomName(for: kp),
                    kind: .button(keypadHref: kp.href, buttonHref: btn.href, slot: slot)
                ))
            }
        }
        return result.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    /// Binds a Room to a RoomPreset on a standalone Button (plus mirrored twins) or on its linked Scene, pushing to RA3.
    func bindRoomPreset(
        roomId: String,
        presetId: UUID,
        onButton button: LutronButton,
        slot: PresetSlot,
        currentDraftTargets: [BehaviorTarget]
    ) async {
        guard let preset = roomPresetById[presetId] else { return }

        let newPresetZones = Set(expandLinkedLightTargets(preset.targets).map(\.zoneHref))

        if let ptr = pointer(for: button.href, slot: slot), var beh = behaviorById[ptr.behaviorId] {
            let prevZones: Set<String> = {
                guard let prevRef = beh.roomPresetRefs.first(where: { $0.roomId == roomId }),
                      let prevRP = roomPresetById[prevRef.presetId] else { return [] }
                return Set(expandLinkedLightTargets(prevRP.targets).map(\.zoneHref))
            }()
            let replaced = prevZones.union(newPresetZones)
            beh.roomPresetRefs.removeAll { $0.roomId == roomId }
            beh.roomPresetRefs.append(RoomPresetBinding(roomId: roomId, presetId: presetId))
            beh.targets.removeAll { replaced.contains($0.zoneHref) }
            await saveBehaviorAndPushAll(beh)
            return
        }

        let siblings = mirroredButtons(for: button)
        let prevZones: Set<String> = {
            let key = "\(button.href)::\(slot.rawValue)"
            guard let prevRef = userStore.buttonRoomBindings[key]?.first(where: { $0.roomId == roomId }),
                  let prevRP = roomPresetById[prevRef.presetId] else { return [] }
            return Set(expandLinkedLightTargets(prevRP.targets).map(\.zoneHref))
        }()
        let replaced = prevZones.union(newPresetZones)

        for mBtn in siblings {
            let key = "\(mBtn.href)::\(slot.rawValue)"
            var list = userStore.buttonRoomBindings[key] ?? []
            list.removeAll { $0.roomId == roomId }
            list.append(RoomPresetBinding(roomId: roomId, presetId: presetId))
            userStore.buttonRoomBindings[key] = list
        }
        rebuildIndices()
        saveUserStore()

        let preserved = expandLinkedLightTargets(currentDraftTargets).filter { !replaced.contains($0.zoneHref) }
        let merged = compiledTargets(roomBindings: [RoomPresetBinding(roomId: roomId, presetId: presetId)], directTargets: preserved)
        await saveStandalonePreset(button: button, slot: slot, targets: merged)
        statusBanner = "Bound \(room(byId: roomId)?.name ?? "Room") → '\(preset.name)'"
        clearStatusBannerSoon()
    }

    /// Detaches a Room Preset binding on a Button or its Scene while keeping the exact same light levels as Custom.
    func detachRoomPreset(roomId: String, onButton button: LutronButton, slot: PresetSlot) {
        if let ptr = pointer(for: button.href, slot: slot),
           let idx = userStore.behaviors.firstIndex(where: { $0.id == ptr.behaviorId }) {
            let beh = userStore.behaviors[idx]
            if let ref = beh.roomPresetRefs.first(where: { $0.roomId == roomId }),
               let preset = roomPresetById[ref.presetId] {
                var map = Dictionary(uniqueKeysWithValues: beh.targets.map { ($0.zoneHref, $0) })
                for t in expandLinkedLightTargets(preset.targets) { map[t.zoneHref] = t }
                userStore.behaviors[idx].targets = map.values.sorted { $0.zoneHref < $1.zoneHref }
                userStore.behaviors[idx].roomPresetRefs.removeAll { $0.roomId == roomId }
            }
        } else {
            for mBtn in mirroredButtons(for: button) {
                let key = "\(mBtn.href)::\(slot.rawValue)"
                userStore.buttonRoomBindings[key]?.removeAll { $0.roomId == roomId }
                if userStore.buttonRoomBindings[key]?.isEmpty == true {
                    userStore.buttonRoomBindings.removeValue(forKey: key)
                }
            }
        }
        rebuildIndices()
        saveUserStore()
    }

    /// Canonical signature of a room's target list for deduplicating Auto-Discovered presets.
    private func canonicalRoomSignature(_ targets: [BehaviorTarget]) -> String {
        expandLinkedLightTargets(targets)
            .sorted { $0.zoneHref < $1.zoneHref }
            .map { t in
                t.kind == .dimmed ? "\(t.zoneHref)=d\(t.level)" : "\(t.zoneHref)=s\(t.switchedOn ? 1 : 0)"
            }
            .joined(separator: "|")
    }

    /// Scans every keypad button in the home and auto-discovers distinct light settings for `roomId` not yet saved as Presets.
    func discoveredRoomPresets(forRoom roomId: String) -> [DiscoveredRoomPreset] {
        let existingSigs = Set(roomPresets(forRoom: roomId).map { canonicalRoomSignature($0.targets) })

        struct Bucket {
            var targets: [BehaviorTarget]
            var buttonKeys: [String] = []
            var behaviorIds: Set<UUID> = []
            var rawButtonNames: [String] = []
            var sourceLabels: [String] = []
            var seenCallers: Set<String> = []
        }

        var buckets: [String: Bucket] = [:]

        for kp in primaryKeypads where !kp.isPhantom || showPhantomKeypads {
            for btn in kp.programmedButtons {
                let slot: PresetSlot = .primary
                guard let pHref = presetHref(for: btn, slot: slot),
                      let assigns = assignmentsByPreset[pHref], !assigns.isEmpty else { continue }
                let roomAssigns = assigns.filter { a in
                    guard let z = zoneByHref[a.zoneHref] else { return false }
                    return self.roomId(for: z) == roomId
                }
                guard !roomAssigns.isEmpty else { continue }

                let targets = roomAssigns.map { a in
                    BehaviorTarget(
                        zoneHref: a.zoneHref,
                        kind: a.kind,
                        level: a.level ?? 0,
                        switchedOn: a.switchedOn ?? false,
                        fadeTime: a.fadeTime,
                        delayTime: a.delayTime
                    )
                }
                let sig = canonicalRoomSignature(targets)
                if existingSigs.contains(sig) { continue }

                var bucket = buckets[sig] ?? Bucket(targets: expandLinkedLightTargets(targets))
                let btnKey = "\(btn.href)::\(slot.rawValue)"

                if let ptr = pointer(for: btn.href, slot: slot), let beh = behaviorById[ptr.behaviorId] {
                    let behRoomTargets = compiledTargets(for: beh).filter { t in
                        guard let z = zoneByHref[t.zoneHref] else { return false }
                        return self.roomId(for: z) == roomId
                    }
                    if canonicalRoomSignature(behRoomTargets) == sig {
                        bucket.buttonKeys.append(btnKey)
                        bucket.behaviorIds.insert(beh.id)
                        let callerKey = "beh::\(beh.id.uuidString)"
                        if bucket.seenCallers.insert(callerKey).inserted {
                            bucket.sourceLabels.append(beh.name)
                            bucket.rawButtonNames.append(beh.name)
                        }
                    } else {
                        // Local override on a linked button — never bind onto the shared Scene!
                        let callerKey = "btn::\(btnKey)"
                        if bucket.seenCallers.insert(callerKey).inserted {
                            bucket.sourceLabels.append("\(displayName(for: kp)) · \(btn.displayLabel) (override)")
                            bucket.rawButtonNames.append(btn.displayLabel)
                        }
                    }
                } else if let mg = mirrorGroup(for: kp.href) {
                    bucket.buttonKeys.append(btnKey)
                    let callerKey = "mg::\(mg.id.uuidString)::\(btn.buttonNumber)::\(slot.rawValue)"
                    if bucket.seenCallers.insert(callerKey).inserted {
                        bucket.sourceLabels.append("\(mg.name) · \(btn.displayLabel)")
                        bucket.rawButtonNames.append(btn.displayLabel)
                    }
                } else {
                    bucket.buttonKeys.append(btnKey)
                    let callerKey = "btn::\(btnKey)"
                    if bucket.seenCallers.insert(callerKey).inserted {
                        bucket.sourceLabels.append("\(displayName(for: kp)) · \(btn.displayLabel)")
                        bucket.rawButtonNames.append(btn.displayLabel)
                    }
                }
                buckets[sig] = bucket
            }
        }

        return buckets.map { sig, b in
            let suggested = inferDiscoveredPresetName(from: b.rawButtonNames, targets: b.targets, roomName: room(byId: roomId)?.name ?? "")
            return DiscoveredRoomPreset(
                id: sig,
                roomId: roomId,
                suggestedName: suggested,
                targets: b.targets,
                sourceButtonKeys: b.buttonKeys,
                sourceBehaviorIds: Array(b.behaviorIds),
                sourceLabels: b.sourceLabels,
                callerCount: b.seenCallers.count
            )
        }
        .sorted { a, b in
            compareRoomPresetBrightness(a.targets, nameA: a.suggestedName, b.targets, nameB: b.suggestedName)
        }
    }

    private func inferDiscoveredPresetName(from names: [String], targets: [BehaviorTarget], roomName: String) -> String {
        let allOff = !targets.isEmpty && targets.allSatisfy { $0.kind == .dimmed ? $0.level == 0 : !$0.switchedOn }
        if allOff {
            let targetRoomId = targets.first.flatMap { zoneByHref[$0.zoneHref] }.map { self.roomId(for: $0) } ?? ""
            let roomTotal = zones.filter { self.roomId(for: $0) == targetRoomId }.count
            if targets.count < roomTotal && targets.count <= 2 {
                let firstNames = targets.compactMap { zoneByHref[$0.zoneHref]?.name.lowercased() }
                if firstNames.allSatisfy({ $0.contains("closet") }) { return "Closets Off" }
                if firstNames.allSatisfy({ $0.contains("fan") }) { return "Fan Off" }
            }
            return "Off"
        }

        let cleaned = names.map { raw -> String in
            let s = raw.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            let low = s.lowercased()
            if low.contains("morning") || low.contains("home") || low == "day" { return "Bright" }
            if low == roomName.lowercased() || low == "foyer" || low == "on" || low == "on / off" { return "Bright" }
            return s
        }
        var counts: [String: Int] = [:]
        for c in cleaned where !c.isEmpty { counts[c, default: 0] += 1 }
        if let best = counts.max(by: { a, b in
            if a.value != b.value { return a.value < b.value }
            return a.key.count > b.key.count
        })?.key {
            return best
        }
        let avg = targets.compactMap { $0.kind == .dimmed ? $0.level : ($0.switchedOn ? 100 : 0) }.reduce(0, +) / max(1, targets.count)
        return avg >= 70 ? "Bright" : (avg >= 30 ? "Medium" : "Low")
    }

    /// Promotes an auto-discovered room setting into a real RoomPreset and auto-links every matching Scene & Button!
    @discardableResult
    func promoteDiscoveredPreset(_ discovered: DiscoveredRoomPreset, customName: String? = nil, autoLink: Bool = true) -> RoomPreset {
        let existingNames = Set(roomPresets(forRoom: discovered.roomId).map { $0.name.lowercased() })
        var finalName = (customName ?? discovered.suggestedName).trimmingCharacters(in: .whitespacesAndNewlines)
        if finalName.isEmpty { finalName = "Preset" }
        if existingNames.contains(finalName.lowercased()) {
            var n = 2
            while existingNames.contains("\(finalName) \(n)".lowercased()) { n += 1 }
            finalName = "\(finalName) \(n)"
        }

        let preset = createRoomPreset(roomId: discovered.roomId, name: finalName, targets: discovered.targets)
        guard autoLink else { return preset }

        let presetZoneSet = Set(expandLinkedLightTargets(preset.targets).map(\.zoneHref))
        for behId in discovered.sourceBehaviorIds {
            if let idx = userStore.behaviors.firstIndex(where: { $0.id == behId }) {
                userStore.behaviors[idx].roomPresetRefs.removeAll { $0.roomId == discovered.roomId }
                userStore.behaviors[idx].roomPresetRefs.append(RoomPresetBinding(roomId: discovered.roomId, presetId: preset.id))
                userStore.behaviors[idx].targets.removeAll { presetZoneSet.contains($0.zoneHref) }
            }
        }

        let linkedBehSet = Set(discovered.sourceBehaviorIds)
        for btnKey in discovered.sourceButtonKeys {
            if let ptr = pointerByKey[btnKey], linkedBehSet.contains(ptr.behaviorId) { continue }
            var list = userStore.buttonRoomBindings[btnKey] ?? []
            list.removeAll { $0.roomId == discovered.roomId }
            list.append(RoomPresetBinding(roomId: discovered.roomId, presetId: preset.id))
            userStore.buttonRoomBindings[btnKey] = list
        }

        rebuildIndices()
        saveUserStore()
        statusBanner = "Saved '\(room(byId: discovered.roomId)?.name ?? "Room") · \(preset.name)' & linked \(discovered.callerCount) caller\(discovered.callerCount == 1 ? "" : "s")"
        clearStatusBannerSoon()
        return preset
    }

    /// Creates a brand-new Scene (initially unmapped, e.g. Party / Movie / Cleaning) — immediately playable in Dimwit!
    @discardableResult
    func createScene(
        name: String,
        roomPresetRefs: [RoomPresetBinding] = [],
        targets: [BehaviorTarget] = [],
        colorHex: String? = nil
    ) -> LightingBehavior {
        let palette = ["#F59E0B", "#38BDF8", "#A78BFA", "#34D399", "#FB7185", "#F97316"]
        let color = colorHex ?? palette[userStore.behaviors.count % palette.count]
        let beh = LightingBehavior(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            colorHex: color,
            roomPresetRefs: roomPresetRefs,
            targets: expandLinkedLightTargets(targets)
        )
        userStore.behaviors.append(beh)
        // Auto-pin newly created unmapped scenes so they appear right on the Home Quick Controls strip
        let pin = HomePin.scene(beh.id)
        if !userStore.pinnedHomeItems.contains(pin) {
            userStore.pinnedHomeItems.append(pin)
        }
        rebuildIndices()
        saveUserStore()
        selection = .behavior(beh.id)
        return beh
    }

    // MARK: - Home Screen Pinned Quick Controls (★ Favorites)

    func isPinnedToHome(_ pin: HomePin) -> Bool {
        userStore.pinnedHomeItems.contains(pin)
    }

    func toggleHomePin(_ pin: HomePin) {
        if let idx = userStore.pinnedHomeItems.firstIndex(of: pin) {
            userStore.pinnedHomeItems.remove(at: idx)
            statusBanner = "Removed from Home Quick Controls"
        } else {
            userStore.pinnedHomeItems.append(pin)
            statusBanner = "Pinned to Home Quick Controls"
        }
        saveUserStore()
        clearStatusBannerSoon()
    }

    /// Resolves any valid pinned Home item into display metadata, live match state, and preview targets.
    func homePinSummary(for pin: HomePin) -> (title: String, subtitle: String, symbol: String, tint: Color, isLive: Bool, targets: [BehaviorTarget])? {
        switch pin {
        case .scene(let id):
            guard let scene = behaviorById[id] else { return nil }
            let compiled = compiledTargets(for: scene)
            let linksCount = linkedButtons(for: id).count
            let sub = linksCount == 0 ? "\(compiled.count) lights" : "\(linksCount) linked"
            return (scene.name, sub, scene.autoSymbol, scene.swiftColor, isSceneLiveMatch(scene), compiled)
        case .button(let btnHref, let slot):
            guard let btn = buttonByHref[btnHref],
                  let kp = keypadByHref[btn.deviceHref] else { return nil }
            let pHref = presetHref(for: btn, slot: slot)
            let assigns = pHref.flatMap { assignmentsByPreset[$0] } ?? []
            let targets = assigns.map { a in
                BehaviorTarget(zoneHref: a.zoneHref, kind: a.kind, level: a.level ?? 0, switchedOn: a.switchedOn ?? false, fadeTime: a.fadeTime, delayTime: a.delayTime)
            }
            let isLive = !targets.isEmpty && targetsMatchLive(targets)
            let sub = mirrorGroup(for: kp.href)?.name ?? displayName(for: kp)
            let sym = RoomPreset.inferredSymbol(for: btn.displayLabel)
            return (btn.displayLabel, sub, sym, .amberAccent, isLive, targets)
        case .roomPreset(let id):
            guard let rp = roomPresetById[id] else { return nil }
            let rName = room(byId: rp.roomId)?.name ?? "Room"
            return ("\(rName) · \(rp.name)", "\(rp.targets.count) lights", rp.autoSymbol, .amberAccent, isRoomPresetLiveMatch(rp), rp.targets)
        }
    }

    func isButtonLiveMatch(_ button: LutronButton, slot: PresetSlot = .primary) -> Bool {
        guard let pHref = presetHref(for: button, slot: slot),
              let assigns = assignmentsByPreset[pHref], !assigns.isEmpty else {
            return false
        }
        let targets = assigns.map {
            BehaviorTarget(
                zoneHref: $0.zoneHref,
                kind: $0.kind,
                level: $0.level ?? 0,
                switchedOn: $0.switchedOn ?? false,
                fadeTime: $0.fadeTime,
                delayTime: $0.delayTime
            )
        }
        return targetsMatchLive(targets)
    }

    private func targetsMatchLive(_ targets: [BehaviorTarget]) -> Bool {
        let expanded = expandLinkedLightTargets(targets)
        guard !expanded.isEmpty else { return false }
        for t in expanded {
            let live = zoneLevels[t.zoneHref] ?? 0
            switch t.kind {
            case .dimmed:
                if t.level == 0 {
                    if live != 0 { return false }
                } else if abs(live - t.level) > 2 {
                    return false
                }
            case .switched:
                if t.switchedOn != (live > 0) { return false }
            }
        }
        return true
    }

    func activateHomePin(_ pin: HomePin) {
        switch pin {
        case .scene(let id):
            if let scene = behaviorById[id] {
                activateScene(scene)
            }
        case .button(let btnHref, _):
            pressButtonLive(btnHref)
        case .roomPreset(let id):
            if let rp = roomPresetById[id] {
                activateRoomPreset(rp)
            }
        }
    }

    func inspectHomePin(_ pin: HomePin) {
        switch pin {
        case .scene(let id):
            selection = .behavior(id)
        case .button(let btnHref, let slot):
            if let btn = buttonByHref[btnHref] {
                selection = .keypad(btn.deviceHref)
                selectedButtonHref = btnHref
                selectedSlot = slot
            }
        case .roomPreset(let id):
            if let rp = roomPresetById[id] {
                focusedRoomPresetId = id
                selection = .area(rp.roomId)
            }
        }
    }

    /// One-click magic: creates a Cleaning Scene setting every indoor light (skipping fans, sound machines & exterior lights) to 100%!
    @discardableResult
    func createCleaningScene(name: String = "Cleaning") -> LightingBehavior {
        var targets: [BehaviorTarget] = []
        for z in zones where !isFanOrUnsafeToPulse(z) {
            let lower = "\(roomName(for: z)) \(z.name)".lowercased()
            if lower.contains("balcony") || lower.contains("patio") || lower.contains("terrace") || lower.contains("exterior") || lower.contains("outdoor") {
                continue
            }
            if z.isSwitched {
                targets.append(BehaviorTarget(zoneHref: z.href, kind: .switched, level: 100, switchedOn: true, fadeTime: "0", delayTime: "0"))
            } else {
                targets.append(BehaviorTarget(zoneHref: z.href, kind: .dimmed, level: 100, switchedOn: true, fadeTime: "2", delayTime: "0"))
            }
        }
        return createScene(name: name, targets: targets, colorHex: "#38BDF8")
    }

    /// Duplicates an existing physical button (inheriting its Room Preset bindings + custom lights!) into a new unmapped Scene (e.g. Party from Lounge).
    @discardableResult
    func duplicateButtonToScene(button: LutronButton, slot: PresetSlot, name: String) -> LightingBehavior {
        let bindings = effectiveRoomBindings(forButtonHref: button.href, slot: slot)
        var boundZones: Set<String> = []
        for b in bindings {
            if let rp = roomPresetById[b.presetId] {
                for t in expandLinkedLightTargets(rp.targets) { boundZones.insert(t.zoneHref) }
            }
        }
        let pHref = presetHref(for: button, slot: slot)
        let assigns = pHref.flatMap { assignmentsByPreset[$0] } ?? []
        let direct = assigns.compactMap { a -> BehaviorTarget? in
            if boundZones.contains(a.zoneHref) { return nil }
            return BehaviorTarget(zoneHref: a.zoneHref, kind: a.kind, level: a.level ?? 0, switchedOn: a.switchedOn ?? false, fadeTime: a.fadeTime, delayTime: a.delayTime)
        }
        return createScene(name: name, roomPresetRefs: bindings, targets: direct)
    }

    /// Duplicates an existing Scene (keeping all its Room Preset bindings + direct targets) into a new unmapped Scene.
    @discardableResult
    func duplicateScene(_ source: LightingBehavior, name: String) -> LightingBehavior {
        createScene(name: name, roomPresetRefs: source.roomPresetRefs, targets: source.targets)
    }

    /// Drift resolution: pull button hardware -> OOP class (and optionally sync sibling buttons)
    func resolveDriftPullToClass(pointer: ButtonPointer, syncSiblings: Bool) async {
        guard var beh = behaviorById[pointer.behaviorId],
              let btn = buttonByHref[pointer.buttonHref],
              let pHref = presetHref(for: btn, slot: pointer.slot) else { return }
        let actuals = assignmentsByPreset[pHref] ?? []
        beh.targets = actuals.map { a in
            BehaviorTarget(
                zoneHref: a.zoneHref,
                kind: a.kind,
                level: a.level ?? 0,
                switchedOn: a.switchedOn ?? false,
                fadeTime: a.fadeTime,
                delayTime: a.delayTime
            )
        }
        if syncSiblings {
            await saveBehaviorAndPushAll(beh)
        } else {
            if let idx = userStore.behaviors.firstIndex(where: { $0.id == beh.id }) {
                beh.updatedAt = Date()
                userStore.behaviors[idx] = beh
            }
            rebuildIndices()
            saveUserStore()
        }
    }

    func engravingStyle(for buttonHref: String, keypad: LutronKeypadDevice) -> ButtonEngravingStyle {
        if let saved = userStore.buttonEngravings[buttonHref] {
            return saved
        }
        let spec = LutronEngravingSpec.forKeypad(keypad)
        return ButtonEngravingStyle(alignment: spec.defaultAlignment, textCase: .asWritten, icon: nil)
    }

    func updateButtonEngraving(button: LutronButton, newText: String, style: ButtonEngravingStyle? = nil) async {
        // Trim leading/trailing spaces on each line while preserving intentional blank ("") and multi-line "\n"
        let cleanedLines = newText
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let finalText = cleanedLines.allSatisfy(\.isEmpty) ? "" : cleanedLines.joined(separator: "\n")
        let targetsToUpdate = mirroredButtons(for: button)

        // Optimistic update across this button + all mirrored twins
        for mBtn in targetsToUpdate {
            updateLocalButtonEngraving(deviceHref: mBtn.deviceHref, buttonHref: mBtn.href, text: finalText)
            if let style {
                userStore.buttonEngravings[mBtn.href] = style
            }
        }
        rebuildIndices()
        saveUserStore()
        saveSystemCache()

        guard let client = leapClient else { return }

        do {
            for mBtn in targetsToUpdate {
                try await LEAPSyncEngine.updateButtonEngraving(client: client, button: mBtn, newText: finalText)
            }
            let verb = finalText.isEmpty ? "Cleared engraving" : "Updated engraving"
            statusBanner = targetsToUpdate.count > 1
                ? "\(verb) across \(targetsToUpdate.count) linked keypads"
                : "\(verb) on RA3"
            clearStatusBannerSoon()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func displayName(for keypad: LutronKeypadDevice) -> String {
        if let custom = userStore.customDeviceNames[keypad.href], !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return custom
        }
        return keypad.shortTitle
    }

    func displayName(forFloorPlanRoom room: RoomZone) -> String {
        if let custom = userStore.customFloorPlanRoomNames[room.id],
           !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return custom
        }
        let linked = linkedRooms(forFloorPlanRoom: room.id)
        if linked.count == 1 {
            return linked[0].name.uppercased()
        }
        if linked.count > 1 {
            return linked.map(\.name).joined(separator: " / ").uppercased()
        }
        return room.shortName ?? room.name.uppercased()
    }

    func renameArea(_ areaHref: String, to newName: String) async {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let client = leapClient else { return }

        // Optimistic instant update across areas, zones, and keypads
        for idx in areas.indices where areas[idx].href == areaHref {
            areas[idx].name = trimmed
        }
        for idx in zones.indices where zones[idx].areaHref == areaHref {
            zones[idx].areaName = trimmed
        }
        for idx in keypads.indices where keypads[idx].areaHref == areaHref {
            keypads[idx].areaName = trimmed
        }
        rebuildIndices()
        saveSystemCache()

        do {
            try await LEAPSyncEngine.renameArea(client: client, areaHref: areaHref, newName: trimmed)
            statusBanner = "Renamed room to '\(trimmed)' on RA3"
            clearStatusBannerSoon()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func renameZone(_ zoneHref: String, to newName: String) async {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let client = leapClient else { return }

        for idx in zones.indices where zones[idx].href == zoneHref {
            zones[idx].name = trimmed
        }
        rebuildIndices()
        saveSystemCache()

        do {
            try await LEAPSyncEngine.renameZone(client: client, zoneHref: zoneHref, newName: trimmed)
            statusBanner = "Renamed light to '\(trimmed)' on RA3"
            clearStatusBannerSoon()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func renameControlStation(_ stationHref: String, to newName: String) async {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let client = leapClient else { return }

        for idx in keypads.indices where keypads[idx].controlStationHref == stationHref {
            keypads[idx].stationName = trimmed
        }
        rebuildIndices()
        saveSystemCache()

        do {
            try await LEAPSyncEngine.renameControlStation(client: client, stationHref: stationHref, newName: trimmed)
            statusBanner = "Renamed keypad station to '\(trimmed)' on RA3"
            clearStatusBannerSoon()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func setDeviceNickname(_ deviceHref: String, to nickname: String) {
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            userStore.customDeviceNames.removeValue(forKey: deviceHref)
        } else {
            userStore.customDeviceNames[deviceHref] = trimmed
        }
        saveUserStore()
    }

    func finish(for deviceHref: String) -> FaceplateFinish {
        if let raw = userStore.deviceFinishes[deviceHref], let f = FaceplateFinish(rawValue: raw) {
            return f
        }
        return .white
    }

    func setFinish(_ finish: FaceplateFinish, for deviceHref: String) {
        userStore.deviceFinishes[deviceHref] = finish.rawValue
        saveUserStore()
    }

    // MARK: - Low-End Trim (Minimum Dim Level per Load)

    func lowEndTrim(for zoneHref: String) -> Int? {
        let hrefs = linkedLightGroup(for: zoneHref)?.zoneHrefs ?? [zoneHref]
        let trims = hrefs.compactMap { userStore.zoneMinLevels[$0] }.filter { $0 > 0 }
        return trims.max()
    }

    func setLowEndTrim(_ minLevel: Int?, for zoneHref: String) {
        let hrefs = linkedLightGroup(for: zoneHref)?.zoneHrefs ?? [zoneHref]
        if let minLevel, minLevel > 0 {
            let clamped = max(1, min(60, minLevel))
            for h in hrefs {
                userStore.zoneMinLevels[h] = clamped
            }
        } else {
            for h in hrefs {
                userStore.zoneMinLevels.removeValue(forKey: h)
            }
        }
        auditWarningCount = ApartmentAuditor.run(on: self).filter { $0.severity == .warning }.count
        saveUserStore()
    }

    /// Snaps any non-zero level below the Load's Low-End Trim up to its trim floor (0% stays Off).
    func snapToLowEndTrim(zoneHref: String, level: Int) -> Int {
        let clamped = max(0, min(100, level))
        guard clamped > 0, let minTrim = lowEndTrim(for: zoneHref), clamped < minTrim else {
            return clamped
        }
        return minTrim
    }

    func setFloorPlanRoomName(_ roomId: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            userStore.customFloorPlanRoomNames.removeValue(forKey: roomId)
        } else {
            userStore.customFloorPlanRoomNames[roomId] = trimmed
        }
        saveUserStore()
    }

    // MARK: - Living Floor Plan: Room <-> Blueprint Polygon Connections

    func linkedRooms(forFloorPlanRoom fpRoomId: String) -> [DimwitRoom] {
        let ids = userStore.floorPlanRoomLinks[fpRoomId] ?? []
        return ids.compactMap { room(byId: $0) }
    }

    func linkedFloorPlanRooms(forRoom roomId: String) -> [RoomZone] {
        let matchedIds = Set(userStore.floorPlanRoomLinks.compactMap { (fpId, rIds) in
            rIds.contains(roomId) ? fpId : nil
        })
        return apartment.rooms.filter { matchedIds.contains($0.id) }
    }

    func focusRoom(_ roomId: String?, selectArea: Bool = true) {
        focusedRoomId = roomId
        if selectArea {
            selection = roomId.map { .area($0) } ?? .none
            selectedButtonHref = nil
        }
    }

    func exitRoomFocus(clearSelection: Bool = false) {
        focusedRoomId = nil
        if clearSelection {
            selection = .none
            selectedButtonHref = nil
        }
    }

    func focusedFloorPlanRoomIds() -> Set<String> {
        guard let roomId = focusedRoomId else { return [] }
        return Set(linkedFloorPlanRooms(forRoom: roomId).map(\.id))
    }

    /// Computes plan-space bounding box (in feet, with breathing margin) for zooming the Floor Plan into a room.
    func floorPlanBounds(forRoom roomId: String, marginFeet: CGFloat = 2.6) -> CGRect? {
        var minX = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude
        var minY = CGFloat.greatestFiniteMagnitude
        var maxY = -CGFloat.greatestFiniteMagnitude

        func include(_ pt: CGPoint) {
            minX = min(minX, pt.x)
            maxX = max(maxX, pt.x)
            minY = min(minY, pt.y)
            maxY = max(maxY, pt.y)
        }

        let linkedFP = linkedFloorPlanRooms(forRoom: roomId)
        for fp in linkedFP {
            for pt in fp.cgPolygon {
                include(pt)
            }
        }

        // Also include any already-placed pins belonging to this room so nothing is clipped
        for z in zones where self.roomId(for: z) == roomId {
            for fx in fixtures(for: z.href) {
                include(fx.midpoint)
            }
        }
        for kp in allWallControls where self.roomId(for: kp) == roomId {
            if let pin = userStore.keypadPins[kp.href] {
                include(pin.point)
            }
        }

        guard minX < maxX, minY < maxY else { return nil }
        return CGRect(
            x: minX - marginFeet,
            y: minY - marginFeet,
            width: max(6.0, (maxX - minX) + marginFeet * 2),
            height: max(6.0, (maxY - minY) + marginFeet * 2)
        )
    }

    func isZoneInFocusedRoom(_ zoneHref: String) -> Bool {
        guard let focused = focusedRoomId, let z = zoneByHref[zoneHref] else { return false }
        return roomId(for: z) == focused
    }

    func isWallboxInFocusedRoom(_ devices: [LutronKeypadDevice]) -> Bool {
        guard let focused = focusedRoomId else { return false }
        return devices.contains { roomId(for: $0) == focused }
    }

    func toggleFloorPlanLink(floorPlanRoomId: String, roomId: String) {
        var current = userStore.floorPlanRoomLinks[floorPlanRoomId] ?? []
        if let idx = current.firstIndex(of: roomId) {
            current.remove(at: idx)
        } else {
            current.append(roomId)
        }
        if current.isEmpty {
            userStore.floorPlanRoomLinks.removeValue(forKey: floorPlanRoomId)
        } else {
            userStore.floorPlanRoomLinks[floorPlanRoomId] = current
        }
        saveUserStore()
    }

    /// Deterministically connects Lutron RA3 rooms to matching floor-plan room polygons using generic name & synonym matching.
    @discardableResult
    func autoConnectFloorPlanRooms(silent: Bool = false) -> Int {
        let rooms = allRooms
        guard !rooms.isEmpty else { return 0 }

        let synonyms: [String: [String]] = [
            "living": ["living", "great room", "family", "dining"],
            "kitchen": ["kitchen"],
            "entry": ["entry", "foyer", "vestibule", "mudroom"],
            "vestibule": ["entry", "foyer", "vestibule"],
            "master": ["master", "primary", "bed 1", "suite 1"],
            "primary": ["master", "primary", "bed 1"],
            "bath": ["bath", "bathroom", "powder"],
            "hall": ["hall", "hallway", "gallery", "corridor"],
            "gallery": ["gallery", "hallway", "corridor"],
            "laundry": ["laundry", "utility"],
            "office": ["office", "study", "den"],
            "balcony": ["balcony", "terrace", "patio", "deck"]
        ]

        var matchedCount = 0
        for fp in apartment.rooms where fp.category != "core" {
            let fpText = "\(fp.id) \(fp.name) \(fp.shortName ?? "")".lowercased()
            let fpTokens = Set(fpText.split { !$0.isLetter && !$0.isNumber }.map(String.init))

            var matchedRoomIds: [String] = []
            for r in rooms {
                let rLower = r.name.lowercased()
                let rTokens = Set(rLower.split { !$0.isLetter && !$0.isNumber }.map(String.init))

                // Direct meaningful token overlap (ignore generic words like "room" or single digits alone)
                let shared = fpTokens.intersection(rTokens).filter { $0.count >= 3 && $0 != "room" }
                var isMatch = !shared.isEmpty

                // Category-aware common synonym matching
                if !isMatch {
                    for (fpKey, rKeywords) in synonyms where fpText.contains(fpKey) {
                        if rKeywords.contains(where: { rLower.contains($0) }) {
                            // Keep bathrooms distinct from bedrooms/hallways
                            if fp.category == "bath" && !rLower.contains("bath") && !rLower.contains("powder") { continue }
                            if fp.category == "bedroom" && (rLower.contains("bath") || rLower.contains("hall")) { continue }
                            if fp.category == "circulation" && rLower.contains("bath") { continue }
                            isMatch = true
                            break
                        }
                    }
                }

                if isMatch {
                    matchedRoomIds.append(r.id)
                }
            }

            if !matchedRoomIds.isEmpty {
                userStore.floorPlanRoomLinks[fp.id] = matchedRoomIds
                matchedCount += 1
            }
        }

        saveUserStore()
        if !silent {
            statusBanner = "Connected \(matchedCount) rooms to the floor plan"
            clearStatusBannerSoon()
        }
        return matchedCount
    }

    /// Blueprint Preview: target levels (0..100) for every zone controlled by `previewButtonHref`.
    var previewButtonTargets: [String: Int]? {
        guard let btnHref = previewButtonHref,
              let btn = buttonByHref[btnHref],
              let pHref = presetHref(for: btn, slot: previewSlot) else {
            return nil
        }
        var map: [String: Int] = [:]
        for a in assignmentsByPreset[pHref] ?? [] {
            let lvl = a.kind == .dimmed ? (a.level ?? 0) : ((a.switchedOn ?? false) ? 100 : 0)
            map[a.zoneHref] = lvl
        }
        return map
    }

    /// Smart trim-aware scaling for a single button or an entire dimming ladder (e.g. ••••• -> •).
    func scaledTargets(
        from base: [BehaviorTarget],
        percent: Int,
        belowTrim: BelowTrimPolicy = .clampToTrim
    ) -> [BehaviorTarget] {
        let pct = max(0, min(200, percent))
        return base.map { t in
            var copy = t
            if pct == 0 {
                copy.level = 0
                copy.switchedOn = false
                return copy
            }
            if t.kind == .switched {
                // Keep switched fixtures On for normal dim steps; turn Off on ultra-low nightlight steps (<25%)
                copy.switchedOn = t.switchedOn && (pct >= 25)
                return copy
            }
            guard t.level > 0 else {
                copy.level = 0
                return copy
            }
            let raw = Int(round(Double(t.level) * Double(pct) / 100.0))
            if let minTrim = lowEndTrim(for: t.zoneHref), raw < minTrim {
                copy.level = (belowTrim == .clampToTrim) ? minTrim : 0
            } else {
                copy.level = max(1, min(100, raw))
            }
            return copy
        }
    }

    /// Applies an entire multi-button dimming ladder to RA3 (automatically syncing all Linked Keypads & Linked Buttons!).
    func applyLadderScale(
        baseTargets: [BehaviorTarget],
        steps: [(button: LutronButton, slot: PresetSlot, percent: Int)],
        belowTrim: BelowTrimPolicy
    ) async {
        guard !steps.isEmpty else { return }
        for step in steps {
            let scaled = scaledTargets(from: baseTargets, percent: step.percent, belowTrim: belowTrim)
            await saveButtonTargetsInPlace(button: step.button, slot: step.slot, targets: scaled)
        }
        statusBanner = "Updated \(steps.count) ladder button\(steps.count == 1 ? "" : "s") on RA3"
        clearStatusBannerSoon()
    }

    func roomLiveBrightness(forFloorPlanRoom fpRoomId: String) -> (brightness: Double, anyOn: Bool, avgPercent: Int, litCount: Int, isOccupied: Bool) {
        let rIds = userStore.floorPlanRoomLinks[fpRoomId] ?? []
        guard !rIds.isEmpty else { return (0, false, 0, 0, false) }

        var matchingZones: [LutronZone] = []
        var occupied = false
        for rId in rIds {
            if areaOccupancy[rId]?.lowercased() == "occupied" { occupied = true }
            if let list = displayZonesByRoomId[rId] {
                for z in list where !isFanOrUnsafeToPulse(z) {
                    matchingZones.append(z)
                }
            }
        }
        guard !matchingZones.isEmpty else { return (0, false, 0, 0, occupied) }

        if let previewMap = previewButtonTargets {
            let affected = matchingZones.filter { previewMap[primaryZoneHref(for: $0.href)] != nil }
            guard !affected.isEmpty else { return (0, false, 0, 0, false) }
            var litLevels: [Int] = []
            for z in affected {
                let lvl = previewMap[primaryZoneHref(for: z.href)] ?? 0
                if lvl > 0 { litLevels.append(lvl) }
            }
            guard !litLevels.isEmpty else { return (0, false, 0, 0, false) }
            let litAvg = Int(round(Double(litLevels.reduce(0, +)) / Double(litLevels.count)))
            let coverage = Double(litLevels.count) / Double(affected.count)
            let glow = min(1.0, (Double(litAvg) / 100.0) * (0.35 + 0.65 * coverage))
            return (glow, true, litAvg, litLevels.count, false)
        }

        var litLevels: [Int] = []
        for z in matchingZones {
            let lvl = zoneLevels[primaryZoneHref(for: z.href)] ?? 0
            if lvl > 0 { litLevels.append(lvl) }
        }
        guard !litLevels.isEmpty else { return (0, false, 0, 0, occupied) }
        let litAvg = Int(round(Double(litLevels.reduce(0, +)) / Double(litLevels.count)))
        let coverage = Double(litLevels.count) / Double(matchingZones.count)
        let glow = min(1.0, (Double(litAvg) / 100.0) * (0.35 + 0.65 * coverage))
        return (glow, true, litAvg, litLevels.count, occupied)
    }

    func roomLiveAverage(forRoom roomId: String) -> (avgPercent: Int, anyOn: Bool) {
        guard let list = displayZonesByRoomId[roomId], !list.isEmpty else { return (0, false) }
        var litLevels: [Int] = []
        for z in list where !isFanOrUnsafeToPulse(z) {
            let lvl = zoneLevels[primaryZoneHref(for: z.href)] ?? 0
            if lvl > 0 { litLevels.append(lvl) }
        }
        guard !litLevels.isEmpty else { return (0, false) }
        return (Int(round(Double(litLevels.reduce(0, +)) / Double(litLevels.count))), true)
    }

    func setRoomLiveLevel(roomId: String, level: Int, immediate: Bool = false) {
        let matchingZones = zones.filter { self.roomId(for: $0) == roomId && !isFanOrUnsafeToPulse($0) }
        for z in matchingZones {
            if z.isDimmed {
                setLiveZoneLevel(z.href, level: level, immediate: immediate)
            } else if level == 0 || level == 100 {
                setLiveZoneLevel(z.href, level: level, immediate: true)
            }
        }
    }

    func floorPlanRoom(containingPlanPoint pt: CGPoint) -> RoomZone? {
        for room in apartment.rooms where room.category != "core" {
            let poly = room.cgPolygon
            guard poly.count >= 3 else { continue }
            var inside = false
            var j = poly.count - 1
            for i in 0..<poly.count {
                let xi = poly[i].x, yi = poly[i].y
                let xj = poly[j].x, yj = poly[j].y
                let intersect = ((yi > pt.y) != (yj > pt.y))
                    && (pt.x < (xj - xi) * (pt.y - yi) / ((yj - yi) == 0 ? 0.0001 : (yj - yi)) + xi)
                if intersect { inside.toggle() }
                j = i
            }
            if inside { return room }
        }
        return nil
    }

    // MARK: - Room Organization (Create, Delete/Hide, Move Lights & Keypads)

    @discardableResult
    func createCustomRoom(name: String) -> DimwitRoom {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let custom = CustomRoom(name: trimmed)
        userStore.customRooms.append(custom)
        saveUserStore()
        return DimwitRoom(id: custom.id, name: custom.name, isNativeRA3: false)
    }

    func renameRoom(id: String, to newName: String) async {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // Keep uniquely linked floor plan polygon labels in sync automatically
        var clearedOverride = false
        for (fpId, rIds) in userStore.floorPlanRoomLinks where rIds == [id] {
            if userStore.customFloorPlanRoomNames.removeValue(forKey: fpId) != nil {
                clearedOverride = true
            }
        }
        if let idx = userStore.customRooms.firstIndex(where: { $0.id == id }) {
            userStore.customRooms[idx].name = trimmed
            saveUserStore()
            statusBanner = "Renamed room to '\(trimmed)'"
            clearStatusBannerSoon()
        } else {
            if clearedOverride { saveUserStore() }
            await renameArea(id, to: trimmed)
        }
    }

    func deleteOrHideRoom(id: String, reassignTo fallbackRoomId: String? = nil) {
        // Reassign any zones/keypads currently in this room if a fallback was chosen
        if let target = fallbackRoomId, target != id {
            for z in zones where roomId(for: z) == id {
                userStore.zoneRoomOverrides[z.href] = target
            }
            for kp in keypads where roomId(for: kp) == id {
                userStore.keypadRoomOverrides[kp.href] = target
            }
        }

        if userStore.customRooms.contains(where: { $0.id == id }) {
            userStore.customRooms.removeAll { $0.id == id }
            // Clear stale overrides pointing to deleted room
            userStore.zoneRoomOverrides = userStore.zoneRoomOverrides.filter { $0.value != id }
            userStore.keypadRoomOverrides = userStore.keypadRoomOverrides.filter { $0.value != id }
        } else {
            if !userStore.hiddenAreaHrefs.contains(id) {
                userStore.hiddenAreaHrefs.append(id)
            }
        }

        if selection == .area(id) {
            selection = .none
        }
        saveUserStore()
    }

    func restoreHiddenArea(_ areaHref: String) {
        userStore.hiddenAreaHrefs.removeAll { $0 == areaHref }
        saveUserStore()
    }

    func moveZone(_ zoneHref: String, toRoom roomId: String) {
        let targets = linkedLightGroup(for: zoneHref)?.zoneHrefs ?? [zoneHref]
        for zh in targets {
            if let zone = zoneByHref[zh], zone.areaHref == roomId {
                userStore.zoneRoomOverrides.removeValue(forKey: zh)
            } else {
                userStore.zoneRoomOverrides[zh] = roomId
            }
        }
        saveUserStore()
    }

    func moveKeypad(_ keypadHref: String, toRoom roomId: String) {
        if let kp = keypadByHref[keypadHref], kp.areaHref == roomId {
            userStore.keypadRoomOverrides.removeValue(forKey: keypadHref)
        } else {
            userStore.keypadRoomOverrides[keypadHref] = roomId
        }
        saveUserStore()
    }

    func clearStatusBannerSoon() {
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !self.isSyncing {
                self.statusBanner = nil
            }
        }
    }

    private func pushTargetsToHardwarePreset(
        presetHref: String,
        targets: [BehaviorTarget],
        markPointerKey: String?
    ) async {
        guard let client = leapClient else {
            lastError = "Not connected to RadioRA 3 processor"
            return
        }
        isSyncing = true
        lastError = nil
        defer { isSyncing = false }

        do {
            let current = assignmentsByPreset[presetHref] ?? []
            let synced = try await LEAPSyncEngine.syncPreset(
                client: client,
                presetHref: presetHref,
                desiredTargets: targets,
                currentAssignments: current
            )
            assignmentsByPreset[presetHref] = synced
            if let key = markPointerKey,
               let pIdx = userStore.pointers.firstIndex(where: { $0.id == key }) {
                userStore.pointers[pIdx].lastSyncedAt = Date()
            }
            rebuildIndices()
            saveUserStore()
            saveSystemCache()
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: - Live Hover X-Ray & Plain-English / AI Explanations

    /// Instant (<1ms) physical + logical connection summary for hovering a light fixture on the floor plan.
    func hoverSummary(forZone zoneHref: String) -> HoverXRaySummary? {
        guard let zone = zoneByHref[zoneHref] else { return nil }
        let level = zoneLevels[zoneHref] ?? 0
        let levelText = zone.isSwitched ? (level > 0 ? "On" : "Off") : "\(level)%"
        let room = roomName(for: zone)
        let roleBadge = zone.isSwitched ? "Switched Load" : "Dimmed Load"

        // 1. Physical hardwired dimmer/switch carrying electricity to THIS specific circuit (RF + wired 3-way companions!)
        let directHardwired = allWallControls.filter { $0.localZoneHrefs.contains(zoneHref) }
        let directCompanions = wiredCompanions(forZone: zoneHref)
        var hardwiredPairs: [(String, String, Bool)] = directHardwired.map { ($0.href, zoneHref, true) }
        for comp in directCompanions {
            if !hardwiredPairs.contains(where: { $0.0 == comp.anchor.href && $0.1 == zoneHref }) {
                hardwiredPairs.append((comp.anchor.href, zoneHref, true))
            }
        }

        let linkedGroup = linkedLightGroup(for: zoneHref)
        let siblingZoneHrefs = linkedGroup?.zoneHrefs.filter { $0 != zoneHref } ?? []
        for sibHref in siblingZoneHrefs {
            for ctrl in allWallControls where ctrl.localZoneHrefs.contains(sibHref) {
                hardwiredPairs.append((ctrl.href, sibHref, false))
            }
            for comp in wiredCompanions(forZone: sibHref) {
                hardwiredPairs.append((comp.anchor.href, sibHref, false))
            }
        }

        let electricityLine: String
        if !directHardwired.isEmpty || !directCompanions.isEmpty {
            var parts: [String] = []
            if !directHardwired.isEmpty {
                let names = directHardwired.map { "\(roomName(for: $0)) · \(displayName(for: $0))" }.joined(separator: ", ")
                let suffix = directHardwired.allSatisfy({ $0.isPrimaryKeypad }) ? " (hybrid keypad)" : " (hardwired)"
                parts.append("Wired to \(names)\(suffix)")
            }
            if !directCompanions.isEmpty {
                let cNames = directCompanions.map { "\(roomName(for: $0.anchor)) · \($0.slot.label)" }.joined(separator: ", ")
                parts.append("3-way companion in \(cNames)")
            }
            electricityLine = parts.joined(separator: " + ")
        } else {
            electricityLine = "Remote / panel-wired circuit (no local wall dimmer mapped)"
        }

        // 2. Linked Lights
        var linkLine: String? = nil
        if let grp = linkedGroup {
            let siblingNames = siblingZoneHrefs.compactMap { zoneByHref[$0]?.name }.joined(separator: " + ")
            linkLine = "Linked with \(siblingNames) → controlled together as \"\(grp.name)\""
        }

        // 3. Wireless keypad buttons + motion sensors (split cleanly into Local Room vs Whole-Home, whisper-only on hover!)
        let buttonRefs = controllersByZone[zoneHref] ?? []
        let sensors = allWallControls.filter { kp in
            guard kp.isOccupancySensor else { return false }
            let occHits = kp.occupiedPresetHref.flatMap { assignmentsByPreset[$0] }?.contains { $0.zoneHref == zoneHref } ?? false
            let unoccHits = kp.unoccupiedPresetHref.flatMap { assignmentsByPreset[$0] }?.contains { $0.zoneHref == zoneHref } ?? false
            return occHits || unoccHits
        }

        let localRefs = buttonRefs.filter { !isWholeHomeButton($0.button, slot: $0.slot) }
        let wholeHomeRefs = buttonRefs.filter { isWholeHomeButton($0.button, slot: $0.slot) }

        var wirelessParts: [String] = []
        if !localRefs.isEmpty {
            let uniqueKeypads = Set(localRefs.map(\.keypad.href)).count
            let sample = localRefs.prefix(3).map { "\($0.button.displayLabel)" }.joined(separator: ", ")
            let more = localRefs.count > 3 ? " +\(localRefs.count - 3)" : ""
            wirelessParts.append("\(localRefs.count) room button\(localRefs.count == 1 ? "" : "s") on \(uniqueKeypads) keypad\(uniqueKeypads == 1 ? "" : "s") (\(sample)\(more))")
        }
        if !wholeHomeRefs.isEmpty {
            wirelessParts.append("+\(wholeHomeRefs.count) whole-home scene\(wholeHomeRefs.count == 1 ? "" : "s")")
        }
        if !sensors.isEmpty {
            let sNames = sensors.map { "\(roomName(for: $0)) Motion Sensor" }.joined(separator: ", ")
            wirelessParts.append("Triggered by \(sNames)")
        }
        let wirelessLine = wirelessParts.isEmpty ? "Not assigned to any keypad scene buttons" : wirelessParts.joined(separator: " · ")

        // Whisper mode: highlight only this circuit + linked partner + physical hardwired control(s) (ZERO wireless spiderwebs!)
        var hiZones: Set<String> = [zoneHref]
        for sib in siblingZoneHrefs { hiZones.insert(sib) }
        let hiKeypads: Set<String> = Set(hardwiredPairs.map(\.0))

        return HoverXRaySummary(
            entityKey: zoneHref,
            title: "\(zone.name) · \(levelText)",
            subtitle: room,
            roleBadge: roleBadge,
            roleColorName: "amber",
            electricityLine: electricityLine,
            linkLine: linkLine,
            wirelessLine: wirelessLine,
            hardwiredPairs: hardwiredPairs,
            wirelessPairs: [],
            linkedZoneHrefs: linkedGroup?.zoneHrefs ?? [],
            linkedKeypadHrefs: [],
            buttonPeerKeypadHrefs: [],
            highlightedZones: hiZones,
            highlightedKeypads: hiKeypads
        )
    }

    /// Instant (<1ms) physical + logical connection summary for hovering a keypad, dimmer, or motion sensor.
    func hoverSummary(forKeypad deviceHref: String) -> HoverXRaySummary? {
        guard let kp = keypadByHref[deviceHref] else { return nil }
        let room = roomName(for: kp)
        let title = displayName(for: kp)

        let isSensor = kp.isOccupancySensor
        let isHybrid = kp.isPrimaryKeypad && !kp.localZoneHrefs.isEmpty
        let isDimmerOnly = !kp.isPrimaryKeypad && !isSensor

        let roleBadge: String
        let roleColor: String
        if isSensor {
            roleBadge = isOccupied(kp) ? "Motion Sensor · Occupied" : "Motion Sensor"
            roleColor = "teal"
        } else if isDimmerOnly {
            roleBadge = isHiddenControl(kp.href) ? "Hidden Dimmer Bank" : "Hardwired Dimmer"
            roleColor = "green"
        } else if isHybrid {
            roleBadge = "Hybrid Keypad"
            roleColor = "cyan"
        } else {
            roleBadge = "Wireless Keypad"
            roleColor = "cyan"
        }

        // 1. Physical electrical load (includes sibling slots + wired 3-way companions in the same wallbox!)
        let sibs = wallboxSiblings(for: kp)
        let boxPassives = passiveSlots(for: sibs)
        var hardwiredPairs: [(String, String, Bool)] = []
        var seenHwZones = Set<String>()
        for dev in sibs {
            for zh in dev.localZoneHrefs where seenHwZones.insert(zh).inserted {
                hardwiredPairs.append((kp.href, zh, true))
            }
        }
        for p in boxPassives where p.kind == .wiredCompanion {
            if let tz = p.targetZoneHref, seenHwZones.insert(tz).inserted {
                hardwiredPairs.append((kp.href, tz, true))
            }
        }

        let electricityLine: String
        let companionZones = boxPassives.compactMap { p -> String? in
            guard p.kind == .wiredCompanion, let tz = p.targetZoneHref, let z = zoneByHref[tz] else { return nil }
            return "\(roomName(for: z)) · \(z.name) (3-way)"
        }
        let allDirectZones = sibs.flatMap(\.localZoneHrefs)
        if !allDirectZones.isEmpty || !companionZones.isEmpty {
            var parts: [String] = []
            if !allDirectZones.isEmpty {
                let zDesc = allDirectZones.compactMap { zh -> String? in
                    guard let z = zoneByHref[zh] else { return nil }
                    let lv = zoneLevels[zh] ?? 0
                    return "\(z.name) (\(z.isSwitched ? (lv > 0 ? "On" : "Off") : "\(lv)%"))"
                }.joined(separator: ", ")
                parts.append("Directly powers \(zDesc)")
            }
            if !companionZones.isEmpty {
                parts.append("Wired companion: \(companionZones.joined(separator: ", "))")
            }
            electricityLine = parts.joined(separator: " · ")
        } else if isSensor {
            let bat = sensorBattery[kp.href]
            electricityLine = "Wireless ceiling/wall occupancy sensor" + (bat.map { " · Battery: \($0)" } ?? "")
        } else {
            electricityLine = "No local load wired — sends wireless scene commands to RA3"
        }

        // 2. Linked Keypads, Linked Buttons, or Linked Local Load
        var linkParts: [String] = []
        let mGroup = mirrorGroup(for: kp.href)
        let linkedKeypadHrefs = mGroup?.keypadHrefs ?? []
        if let mg = mGroup {
            let peers = mg.keypadHrefs.filter { $0 != kp.href }.compactMap { keypadByHref[$0] }
                .map { "\(roomName(for: $0)) · \(displayName(for: $0))" }
            if !peers.isEmpty {
                linkParts.append("Linked Keypad twin with \(peers.joined(separator: ", "))")
            }
        }

        var buttonPeerSet: Set<String> = []
        var linkedButtonCount = 0
        for btn in kp.buttons {
            for slot in [PresetSlot.primary, PresetSlot.secondary] {
                if let ptr = pointer(for: btn.href, slot: slot) {
                    let peers = userStore.pointers.filter { $0.behaviorId == ptr.behaviorId && $0.buttonHref != btn.href }
                    if !peers.isEmpty {
                        linkedButtonCount += 1
                        for p in peers {
                            if let otherBtn = buttonByHref[p.buttonHref], otherBtn.deviceHref != kp.href {
                                buttonPeerSet.insert(otherBtn.deviceHref)
                            }
                        }
                    }
                }
            }
        }
        if linkedButtonCount > 0 {
            linkParts.append("\(linkedButtonCount) linked button\(linkedButtonCount == 1 ? "" : "s") synced with \(buttonPeerSet.count) other keypad\(buttonPeerSet.count == 1 ? "" : "s")")
        }

        var linkedZoneHrefs: [String] = []
        for lz in kp.localZoneHrefs {
            if let lgrp = linkedLightGroup(for: lz) {
                linkedZoneHrefs.append(contentsOf: lgrp.zoneHrefs)
                let sibs = lgrp.zoneHrefs.filter { $0 != lz }.compactMap { zoneByHref[$0]?.name }.joined(separator: ", ")
                if !sibs.isEmpty {
                    linkParts.append("Local load is linked with \(sibs) (\"\(lgrp.name)\")")
                }
            }
        }
        let linkLine = linkParts.isEmpty ? nil : linkParts.joined(separator: " · ")

        // 3. Wireless controls / scenes
        let wirelessPairs: [(String, String)] = []
        var controlledZones: Set<String> = []
        let wirelessLine: String?

        if isSensor {
            let occList = kp.occupiedPresetHref.flatMap { assignmentsByPreset[$0] } ?? []
            let unoccList = kp.unoccupiedPresetHref.flatMap { assignmentsByPreset[$0] } ?? []
            for a in occList + unoccList {
                controlledZones.insert(a.zoneHref)
            }
            let zNames = controlledZones.compactMap { zoneByHref[$0]?.name }.sorted().prefix(3).joined(separator: ", ")
            wirelessLine = controlledZones.isEmpty
                ? "No lights assigned to motion presets"
                : "Controls \(controlledZones.count) light\(controlledZones.count == 1 ? "" : "s") (\(zNames))"
        } else if kp.isPrimaryKeypad {
            var affectedRooms = Set<String>()
            for btn in kp.buttons {
                for pHref in [btn.primaryPresetHref, btn.secondaryPresetHref].compactMap({ $0 }) {
                    for a in assignmentsByPreset[pHref] ?? [] {
                        controlledZones.insert(a.zoneHref)
                        if let z = zoneByHref[a.zoneHref] {
                            affectedRooms.insert(roomName(for: z))
                        }
                    }
                }
            }
            let btnLabels = kp.programmedButtons.prefix(4).map(\.displayLabel).joined(separator: ", ")
            if controlledZones.isEmpty {
                wirelessLine = "No lights programmed on buttons yet"
            } else {
                wirelessLine = "Controls \(affectedRooms.count) room\(affectedRooms.count == 1 ? "" : "s") (\(controlledZones.count) lights) across \(kp.programmedButtons.count) button\(kp.programmedButtons.count == 1 ? "" : "s") (\(btnLabels))"
            }
        } else {
            var remoteControllers: Set<String> = []
            for lz in kp.localZoneHrefs {
                for ref in controllersByZone[lz] ?? [] where ref.keypad.href != kp.href && !isWholeHomeButton(ref.button, slot: ref.slot) {
                    remoteControllers.insert(ref.keypad.href)
                }
            }
            if remoteControllers.isEmpty {
                wirelessLine = "Controlled locally at this dimmer"
            } else {
                let kpNames = remoteControllers.compactMap { keypadByHref[$0] }.prefix(3).map { "\(roomName(for: $0)) · \(displayName(for: $0))" }.joined(separator: ", ")
                wirelessLine = "Also controlled by \(remoteControllers.count) room keypad\(remoteControllers.count == 1 ? "" : "s") (\(kpNames))"
            }
        }

        // Whisper mode: only highlight physical local loads & linked keypad twins on hover (zero 45-beam explosions!)
        let hiZones = Set(hardwiredPairs.map(\.1)).union(linkedZoneHrefs)
        var hiKeypads: Set<String> = [kp.href]
        for h in linkedKeypadHrefs { hiKeypads.insert(h) }

        return HoverXRaySummary(
            entityKey: kp.href,
            title: title,
            subtitle: room,
            roleBadge: roleBadge,
            roleColorName: roleColor,
            electricityLine: electricityLine,
            linkLine: linkLine,
            wirelessLine: wirelessLine,
            hardwiredPairs: hardwiredPairs,
            wirelessPairs: wirelessPairs,
            linkedZoneHrefs: linkedZoneHrefs,
            linkedKeypadHrefs: linkedKeypadHrefs,
            buttonPeerKeypadHrefs: Array(buttonPeerSet),
            highlightedZones: hiZones,
            highlightedKeypads: hiKeypads
        )
    }

    // MARK: - Circuit Centroids, Whole-Home Classification & Cached AI Scene Summaries

    /// Single representative point for a multi-fixture circuit so wires & labels never duplicate N times.
    func circuitAnchorPoint(for zoneHref: String, nearestTo origin: CGPoint? = nil) -> CGPoint? {
        let list = fixtures(for: zoneHref)
        guard !list.isEmpty else { return nil }
        if list.count == 1 { return list[0].midpoint }
        if let origin {
            return list.min(by: {
                hypot($0.midpoint.x - origin.x, $0.midpoint.y - origin.y) <
                hypot($1.midpoint.x - origin.x, $1.midpoint.y - origin.y)
            })?.midpoint
        }
        let cx = list.map(\.midpoint.x).reduce(0, +) / CGFloat(list.count)
        let cy = list.map(\.midpoint.y).reduce(0, +) / CGFloat(list.count)
        return CGPoint(x: cx, y: cy)
    }

    /// Picks exactly ONE fixture dot per circuit to carry the pill label (closest to centroid).
    func primaryLabelFixtureId(for zoneHref: String) -> UUID? {
        let list = fixtures(for: zoneHref)
        guard !list.isEmpty else { return nil }
        if list.count == 1 { return list[0].id }
        let cx = list.map(\.midpoint.x).reduce(0, +) / CGFloat(list.count)
        let cy = list.map(\.midpoint.y).reduce(0, +) / CGFloat(list.count)
        return list.min(by: {
            hypot($0.midpoint.x - cx, $0.midpoint.y - cy) <
            hypot($1.midpoint.x - cx, $1.midpoint.y - cy)
        })?.id
    }

    /// Classifies a button as a "Whole-Home / Multi-Room Scene" (3+ rooms or 8+ lights) so it can be cleanly separated from local room controls.
    func isWholeHomeButton(_ button: LutronButton, slot: PresetSlot = .primary) -> Bool {
        guard let pHref = presetHref(for: button, slot: slot),
              let assigns = assignmentsByPreset[pHref], !assigns.isEmpty else { return false }
        return isWholeHomeAssignments(assigns)
    }

    func isWholeHomeAssignments(_ assigns: [PresetAssignment]) -> Bool {
        if assigns.count >= 8 { return true }
        let rooms = Set(assigns.compactMap { zoneByHref[$0.zoneHref] }.map { roomId(for: $0) })
        return rooms.count >= 3
    }

    /// Instant (<0.1ms) plain-English summary of any keypad button or scene.
    func sceneSummary(for assignments: [PresetAssignment]) -> String {
        guard !assignments.isEmpty else { return "No lights assigned yet." }
        return deterministicRoomSummary(for: assignments)
    }

    func deterministicRoomSummary(for assignments: [PresetAssignment]) -> String {
        guard !assignments.isEmpty else { return "Empty scene" }

        // Crisp device-specific phrasing for 1-load and 2-load controls (e.g., Sound Machine, Foyer, Hall)
        if assignments.count == 1, let a = assignments.first, let z = zoneByHref[a.zoneHref] {
            if a.kind == .switched {
                return (a.switchedOn ?? false) ? "Turns on \(z.name)." : "Turns off \(z.name)."
            } else {
                let lvl = a.level ?? 0
                if lvl == 0 { return "Turns off \(z.name)." }
                if lvl == 100 { return "Turns on \(z.name) (100%)." }
                return "Sets \(z.name) to \(lvl)%."
            }
        }
        if assignments.count == 2,
           let z1 = zoneByHref[assignments[0].zoneHref],
           let z2 = zoneByHref[assignments[1].zoneHref] {
            let pair = [(assignments[0], z1), (assignments[1], z2)].sorted { $0.1.name < $1.1.name }
            let isOn: (PresetAssignment) -> Bool = { a in
                a.kind == .dimmed ? (a.level ?? 0) > 0 : (a.switchedOn ?? false)
            }
            if !isOn(pair[0].0) && !isOn(pair[1].0) {
                return "Turns off \(pair[0].1.name) & \(pair[1].1.name)."
            }
            let fmt: (PresetAssignment, LutronZone) -> String = { a, z in
                if a.kind == .switched {
                    return "\(z.name) \((a.switchedOn ?? false) ? "On" : "Off")"
                }
                let lvl = a.level ?? 0
                return lvl == 0 ? "\(z.name) Off" : "\(z.name) \(lvl)%"
            }
            return "\(fmt(pair[0].0, pair[0].1)), \(fmt(pair[1].0, pair[1].1))."
        }

        var byRoom: [String: [PresetAssignment]] = [:]
        for a in assignments {
            guard let z = zoneByHref[a.zoneHref] else { continue }
            byRoom[roomName(for: z), default: []].append(a)
        }
        let roomNames = byRoom.keys.sorted()
        let lit = assignments.filter { ($0.kind == .dimmed && ($0.level ?? 0) > 0) || ($0.kind == .switched && ($0.switchedOn ?? false)) }
        if lit.isEmpty {
            if roomNames.count <= 3 {
                return "Turns off \(roomNames.joined(separator: ", "))."
            }
            return "Turns off \(roomNames.count) rooms (\(roomNames.prefix(3).joined(separator: ", ")) +\(roomNames.count - 3) more)."
        }
        let levels: [Int] = lit.map { a in
            a.kind == .dimmed ? (a.level ?? 0) : 100
        }
        let avg = Int((Double(levels.reduce(0, +)) / Double(max(1, levels.count))).rounded())
        let offCount = assignments.count - lit.count
        let roomPhrase = roomNames.count <= 3
            ? roomNames.joined(separator: ", ")
            : "\(roomNames.count) rooms"
        if offCount == 0 {
            return "\(roomPhrase): \(lit.count) light\(lit.count == 1 ? "" : "s") on (avg \(avg)%)."
        }
        return "\(roomPhrase): \(lit.count) on (avg \(avg)%), \(offCount) off."
    }
}
