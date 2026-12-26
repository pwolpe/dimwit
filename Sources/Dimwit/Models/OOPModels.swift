import Foundation
import SwiftUI

/// A single zone target inside an OOP Shared Lighting Behavior ("Class").
struct BehaviorTarget: Codable, Identifiable, Hashable, Sendable {
    var zoneHref: String
    var kind: AssignmentKind
    var level: Int            // 0..100 (used for .dimmed)
    var switchedOn: Bool      // On/Off (used for .switched)
    var fadeTime: String      // seconds string, e.g. "2"
    var delayTime: String     // seconds string, e.g. "0"

    var id: String { zoneHref }

    func matches(_ assignment: PresetAssignment) -> Bool {
        guard assignment.zoneHref == zoneHref && assignment.kind == kind else { return false }
        switch kind {
        case .dimmed:
            let fadeMatch = (Double(fadeTime) ?? 2) == (Double(assignment.fadeTime) ?? 2)
            let delayMatch = (Double(delayTime) ?? 0) == (Double(assignment.delayTime) ?? 0)
            return (assignment.level ?? 0) == level && fadeMatch && delayMatch
        case .switched:
            let delayMatch = (Double(delayTime) ?? 0) == (Double(assignment.delayTime) ?? 0)
            return (assignment.switchedOn ?? false) == switchedOn && delayMatch
        }
    }
}

/// A named, reusable lighting preset owned by a single Room (may target all or a subset of the room's lights).
struct RoomPreset: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var roomId: String            // DimwitRoom.id (Lutron areaHref or CustomRoom.id)
    var name: String              // e.g. "Bright", "Dinner", "Lounge", "Bedtime", "Off"
    var targets: [BehaviorTarget] // Zones within this room (untouched zones stay untouched)
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        roomId: String,
        name: String,
        targets: [BehaviorTarget] = [],
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.roomId = roomId
        self.name = name
        self.targets = targets
        self.updatedAt = updatedAt
    }

    /// Automatic SF Symbol inferred from the preset name (zero icon-picker clutter).
    var autoSymbol: String {
        RoomPreset.inferredSymbol(for: name, isAllOff: isAllOff)
    }

    var isAllOff: Bool {
        !targets.isEmpty && targets.allSatisfy { $0.kind == .dimmed ? $0.level == 0 : !$0.switchedOn }
    }

    static func inferredSymbol(for name: String, isAllOff: Bool = false) -> String {
        let n = name.lowercased()
        if isAllOff || (n.contains("off") && !n.contains("office")) { return "power" }
        if n.contains("away") { return "figure.walk" }
        if n.contains("clean") || n.contains("all on") || n.contains("full") { return "sun.max.fill" }
        if n.contains("bright") || n.contains("day") || n.contains("morning") || n.contains("home") { return "sun.max" }
        if n.contains("dinner") || n.contains("dine") || n.contains("cook") || n.contains("meal") { return "fork.knife" }
        if n.contains("party") || n.contains("entertain") || n.contains("cocktail") { return "sparkles" }
        if n.contains("lounge") || n.contains("relax") || n.contains("evening") || n.contains("cozy") { return "flame" }
        if n.contains("movie") || n.contains("tv") || n.contains("cinema") { return "tv" }
        if n.contains("night") || n.contains("bed") || n.contains("sleep") || n.contains("low") || n.contains("dim") { return "moon.stars" }
        if n.contains("closet") { return "door.left.hand.closed" }
        if n.contains("fan") { return "fan" }
        if n.contains("sound") { return "speaker.wave.2" }
        return "lightbulb.fill"
    }
}

/// A typed reference binding a Room to one of its RoomPresets inside a Scene or Button.
struct RoomPresetBinding: Codable, Identifiable, Hashable, Sendable {
    var roomId: String
    var presetId: UUID

    var id: String { roomId }
}

/// An item pinned to the Home Screen Quick Controls strip (a Scene, Keypad Button, or Room Preset).
enum HomePin: Codable, Identifiable, Hashable, Sendable {
    case scene(UUID)
    case button(buttonHref: String, slot: PresetSlot)
    case roomPreset(UUID)

    var id: String {
        switch self {
        case .scene(let id): return "scene::\(id.uuidString)"
        case .button(let href, let slot): return "btn::\(href)::\(slot.rawValue)"
        case .roomPreset(let id): return "preset::\(id.uuidString)"
        }
    }
}

/// An OOP-style Shared Lighting Scene ("Class") that 0, 1, or many physical keypad buttons can point to.
/// Supports 1-level composition: optional RoomPresetBindings + direct zone targets.
struct LightingBehavior: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var colorHex: String
    var notes: String
    var roomPresetRefs: [RoomPresetBinding]
    var targets: [BehaviorTarget]
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, name, colorHex, notes, roomPresetRefs, targets, updatedAt
    }

    init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = "#F59E0B",
        notes: String = "",
        roomPresetRefs: [RoomPresetBinding] = [],
        targets: [BehaviorTarget] = [],
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.notes = notes
        self.roomPresetRefs = roomPresetRefs
        self.targets = targets
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#F59E0B"
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        roomPresetRefs = try c.decodeIfPresent([RoomPresetBinding].self, forKey: .roomPresetRefs) ?? []
        targets = try c.decodeIfPresent([BehaviorTarget].self, forKey: .targets) ?? []
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    var swiftColor: Color {
        Color(hex: colorHex)
    }

    var autoSymbol: String {
        RoomPreset.inferredSymbol(for: name)
    }
}

/// Which preset slot on a button a pointer targets (Primary or Secondary for toggle buttons).
enum PresetSlot: String, Codable, Hashable, Sendable {
    case primary
    case secondary
}

/// A pointer linking a physical keypad button's preset to a shared LightingBehavior,
/// with optional per-button inheritance overrides (+ added/changed lights or - excluded lights).
struct ButtonPointer: Codable, Identifiable, Hashable, Sendable {
    let buttonHref: String
    let slot: PresetSlot
    var behaviorId: UUID
    var lastSyncedAt: Date?
    var overrides: [BehaviorTarget] = []        // Extra lights or modified levels ONLY on this button
    var excludedZoneHrefs: [String] = []        // Lights omitted from the shared base ONLY on this button

    var id: String { "\(buttonHref)::\(slot.rawValue)" }
    var overrideCount: Int { overrides.count + excludedZoneHrefs.count }
    var hasOverrides: Bool { !overrides.isEmpty || !excludedZoneHrefs.isEmpty }

    enum CodingKeys: String, CodingKey {
        case buttonHref, slot, behaviorId, lastSyncedAt, overrides, excludedZoneHrefs
    }

    init(
        buttonHref: String,
        slot: PresetSlot,
        behaviorId: UUID,
        lastSyncedAt: Date? = nil,
        overrides: [BehaviorTarget] = [],
        excludedZoneHrefs: [String] = []
    ) {
        self.buttonHref = buttonHref
        self.slot = slot
        self.behaviorId = behaviorId
        self.lastSyncedAt = lastSyncedAt
        self.overrides = overrides
        self.excludedZoneHrefs = excludedZoneHrefs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        buttonHref = try c.decode(String.self, forKey: .buttonHref)
        slot = try c.decode(PresetSlot.self, forKey: .slot)
        behaviorId = try c.decode(UUID.self, forKey: .behaviorId)
        lastSyncedAt = try c.decodeIfPresent(Date.self, forKey: .lastSyncedAt)
        overrides = try c.decodeIfPresent([BehaviorTarget].self, forKey: .overrides) ?? []
        excludedZoneHrefs = try c.decodeIfPresent([String].self, forKey: .excludedZoneHrefs) ?? []
    }

    /// Resolves effective targets for this button from an already-compiled base target list.
    func resolvedTargets(fromCompiledBase baseTargets: [BehaviorTarget]) -> [BehaviorTarget] {
        let excluded = Set(excludedZoneHrefs)
        var map: [String: BehaviorTarget] = [:]
        for t in baseTargets where !excluded.contains(t.zoneHref) {
            map[t.zoneHref] = t
        }
        for ov in overrides {
            map[ov.zoneHref] = ov
        }
        return map.values.sorted { $0.zoneHref < $1.zoneHref }
    }

    /// Resolves effective targets for this button: (base.targets - excludedZoneHrefs) merged with overrides.
    func resolvedTargets(from base: LightingBehavior) -> [BehaviorTarget] {
        resolvedTargets(fromCompiledBase: base.targets)
    }

    /// Computes minimal (overrides, excludedZoneHrefs) delta between a desired target list and a compiled base target list.
    static func computeOverrides(desired: [BehaviorTarget], compiledBase: [BehaviorTarget]) -> (overrides: [BehaviorTarget], excluded: [String]) {
        let baseMap = Dictionary(uniqueKeysWithValues: compiledBase.map { ($0.zoneHref, $0) })
        let desiredMap = Dictionary(uniqueKeysWithValues: desired.map { ($0.zoneHref, $0) })

        var overrides: [BehaviorTarget] = []
        for (zh, dt) in desiredMap {
            if let bt = baseMap[zh] {
                let same: Bool = {
                    guard bt.kind == dt.kind else { return false }
                    if bt.kind == .dimmed { return bt.level == dt.level }
                    return bt.switchedOn == dt.switchedOn
                }()
                if !same { overrides.append(dt) }
            } else {
                overrides.append(dt)
            }
        }
        overrides.sort { $0.zoneHref < $1.zoneHref }

        let excluded = baseMap.keys.filter { desiredMap[$0] == nil }.sorted()
        return (overrides, excluded)
    }

    /// Computes minimal (overrides, excludedZoneHrefs) delta between a desired target list and a shared base.
    static func computeOverrides(desired: [BehaviorTarget], base: LightingBehavior) -> (overrides: [BehaviorTarget], excluded: [String]) {
        computeOverrides(desired: desired, compiledBase: base.targets)
    }
}

/// Describes whether a linked button's live hardware assignments match its OOP Shared Behavior.
struct DriftDetail: Hashable, Sendable {
    let zoneHref: String
    let expected: String?   // nil if zone should not be in preset
    let actual: String?     // nil if zone missing from hardware preset
}

enum ButtonSyncState: Equatable, Sendable {
    case unlinked
    case inSync(behaviorId: UUID)
    case drifted(behaviorId: UUID, diffs: [DriftDetail])

    var isDrifted: Bool {
        if case .drifted = self { return true }
        return false
    }

    var behaviorId: UUID? {
        switch self {
        case .unlinked: return nil
        case .inSync(let id), .drifted(let id, _): return id
        }
    }
}

/// 2D position in architectural floor-plan feet.
struct PlanPin: Codable, Hashable, Sendable {
    var x: Double
    var y: Double

    var point: CGPoint { CGPoint(x: x, y: y) }
}

/// A custom Dimwit room (created locally in addition to Lutron RA3 Areas).
struct CustomRoom: Codable, Identifiable, Hashable, Sendable {
    let id: String   // e.g. "custom-room::<uuid>"
    var name: String

    init(id: String = "custom-room::\(UUID().uuidString)", name: String) {
        self.id = id
        self.name = name
    }
}

/// Unified Room descriptor (either a native Lutron RA3 Area or a custom Dimwit room).
struct DimwitRoom: Identifiable, Hashable, Sendable {
    let id: String          // Lutron areaHref OR CustomRoom.id
    let name: String
    let isNativeRA3: Bool
}

/// A group of 2+ identical physical keypads kept 100% mirrored (labels, lights, fades, and Scene links).
struct KeypadMirrorGroup: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var keypadHrefs: [String]      // 2+ compatible LutronKeypadDevice.href
    var colorHex: String
    var lastSyncedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        keypadHrefs: [String],
        colorHex: String = "#22D3EE",
        lastSyncedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.keypadHrefs = keypadHrefs
        self.colorHex = colorHex
        self.lastSyncedAt = lastSyncedAt
    }

    var swiftColor: Color {
        Color(hex: colorHex)
    }
}

/// Describes a button-level difference between two mirrored keypads.
struct MirrorButtonDiff: Identifiable, Hashable, Sendable {
    let buttonNumber: Int
    let labelA: String
    let labelB: String
    let zoneDiffs: [DriftDetail]
    let engravingDiffers: Bool

    var id: Int { buttonNumber }
}

/// Architectural light fixture type rendered on the floor plan.
enum FixtureVisualKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case downlight = "Downlight"
    case monopoint = "Monopoint"
    case sconce = "Wall Sconce"
    case pendant = "Pendant / Chandelier"
    case ledStrip = "LED Strip / Cove"
    case lamp = "Lamp"
    case fan = "Fan"
    case outlet = "Switched Load"

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        if let exact = FixtureVisualKind(rawValue: raw) {
            self = exact
        } else {
            self = FixtureVisualKind.infer(from: raw, isSwitched: false)
        }
    }

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .downlight: return "circle.inset.filled"
        case .monopoint: return "scope"
        case .sconce:    return "lamp.wall.fill"
        case .pendant:   return "lamp.ceiling.fill"
        case .ledStrip:  return "line.diagonal"
        case .lamp:      return "lamp.floor.fill"
        case .fan:       return "fan.fill"
        case .outlet:    return "powerplug.fill"
        }
    }

    var isLinear: Bool { self == .ledStrip }
    var isDirectional: Bool { self == .sconce || self == .monopoint }

    static func infer(from zoneName: String, isSwitched: Bool) -> FixtureVisualKind {
        let lower = zoneName.lowercased()
        if lower.contains("sconce") { return .sconce }
        if lower.contains("strip") || lower.contains("tape") || lower.contains("cove") || lower.contains("led") || lower.contains("under cabinet") || lower.contains("linear") {
            return .ledStrip
        }
        if lower.contains("pendant") || lower.contains("chandelier") || lower.contains("disc") { return .pendant }
        if lower.contains("mono") { return .monopoint }
        if lower.contains("lamp") { return .lamp }
        if lower.contains("fan") { return .fan }
        if lower.contains("sound") || isSwitched { return .outlet }
        return .downlight
    }
}

/// A single physical light fixture on the floor plan belonging to a Lutron Zone (1 zone -> 1..N fixtures on a shared circuit!).
struct ZoneFixture: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var kind: FixtureVisualKind
    var x: Double
    var y: Double
    var x2: Double?          // Endpoint for linear LED strips/coves
    var y2: Double?
    var angleDeg: Double     // Wall/beam orientation for sconces & monopoints
    var note: String

    init(
        id: UUID = UUID(),
        kind: FixtureVisualKind,
        x: Double,
        y: Double,
        x2: Double? = nil,
        y2: Double? = nil,
        angleDeg: Double = 0,
        note: String = ""
    ) {
        self.id = id
        self.kind = kind
        self.x = x
        self.y = y
        self.x2 = x2
        self.y2 = y2
        self.angleDeg = angleDeg
        self.note = note
    }

    var point: CGPoint { CGPoint(x: x, y: y) }
    var endPoint: CGPoint? {
        guard let x2, let y2 else { return nil }
        return CGPoint(x: x2, y: y2)
    }
    var midpoint: CGPoint {
        if let end = endPoint {
            return CGPoint(x: (x + end.x) / 2, y: (y + end.y) / 2)
        }
        return point
    }
}

/// Stored real photo + simplified illustration filenames (relative to Application Support/Dimwit/media/).
struct EntityMedia: Codable, Hashable, Sendable {
    var photoFilename: String?
    var illustrationFilename: String?
    var locationNote: String = ""

    var hasAnyImage: Bool {
        photoFilename != nil || illustrationFilename != nil
    }
}

/// A group of 2+ separate load circuits that always dim & program together as one light.
struct LinkedLightGroup: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var zoneHrefs: [String]
    var colorHex: String

    init(
        id: UUID = UUID(),
        name: String,
        zoneHrefs: [String],
        colorHex: String = "#F59E0B"
    ) {
        self.id = id
        self.name = name
        self.zoneHrefs = zoneHrefs
        self.colorHex = colorHex
    }

    var swiftColor: Color {
        Color(hex: colorHex)
    }
}

struct CustomWallboxGroup: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var deviceHrefs: [String] // Ordered left-to-right in the physical multi-gang wallbox

    init(id: UUID = UUID(), name: String, deviceHrefs: [String]) {
        self.id = id
        self.name = name
        self.deviceHrefs = deviceHrefs
    }
}

/// Non-RF physical slots sharing a Claro wallplate with Lutron RA3 devices
/// (e.g. a wired 3-way Maestro Companion RD-RD or a blank Claro filler plate).
enum PassiveSlotKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case wiredCompanion = "Wired 3-Way Companion"
    case blankPlate = "Blank Plate"

    var id: String { rawValue }
}

struct PassiveWallboxSlot: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var anchorDeviceHref: String     // Any RF device href in the same physical wallbox
    var slotIndex: Int               // 0-based left-to-right position in the wallplate
    var kind: PassiveSlotKind
    var label: String
    var targetZoneHref: String?      // For wiredCompanion: which RA3 load it controls via 3-way traveler wire
    var notes: String

    init(
        id: UUID = UUID(),
        anchorDeviceHref: String,
        slotIndex: Int,
        kind: PassiveSlotKind,
        label: String = "",
        targetZoneHref: String? = nil,
        notes: String = ""
    ) {
        self.id = id
        self.anchorDeviceHref = anchorDeviceHref
        self.slotIndex = slotIndex
        self.kind = kind
        self.label = label
        self.targetZoneHref = targetZoneHref
        self.notes = notes
    }
}

/// User-authored Dimwit configuration persisted locally in ~/Library/Application Support/Dimwit.
struct DimwitUserStore: Codable, Sendable {
    var host: String = ""
    var certsDirectory: String = ""
    var behaviors: [LightingBehavior] = []
    var roomPresets: [RoomPreset] = []
    var buttonRoomBindings: [String: [RoomPresetBinding]] = [:] // "\(buttonHref)::\(slot.rawValue)" -> room preset bindings
    var pinnedHomeItems: [HomePin] = []                         // User-pinned Scenes, Buttons, or Room Presets on Home screen
    var pointers: [ButtonPointer] = []
    var mirrorGroups: [KeypadMirrorGroup] = []
    var linkedLightGroups: [LinkedLightGroup] = []
    var zonePins: [String: PlanPin] = [:]                   // Legacy single-pin storage (auto-migrated to zoneFixtures)
    var zoneFixtures: [String: [ZoneFixture]] = [:]         // zoneHref -> 1..N physical fixtures on shared circuit
    var keypadPins: [String: PlanPin] = [:]                 // deviceHref -> PlanPin
    var mediaByEntity: [String: EntityMedia] = [:]          // zoneHref or deviceHref -> photo + illustration + note
    var customDeviceNames: [String: String] = [:]           // deviceHref -> local nickname
    var customFloorPlanRoomNames: [String: String] = [:]    // RoomZone.id -> custom blueprint label
    var customRooms: [CustomRoom] = []
    var hiddenAreaHrefs: [String] = []                      // Lutron areaHrefs hidden/deleted in Dimwit
    var zoneRoomOverrides: [String: String] = [:]           // zoneHref -> DimwitRoom.id
    var keypadRoomOverrides: [String: String] = [:]         // deviceHref -> DimwitRoom.id
    var deviceFinishes: [String: String] = [:]              // deviceHref -> FaceplateFinish.rawValue
    var buttonEngravings: [String: ButtonEngravingStyle] = [:] // buttonHref -> alignment, case, icon
    var floorPlanRoomLinks: [String: [String]] = [:]        // floorPlanRoomId -> [DimwitRoom.id]
    var zoneMinLevels: [String: Int] = [:]                  // zoneHref -> Low-End Trim % (1...60)
    var lastPhotoFolderPath: String? = nil                  // Persisted folder for Resume Photo Setup
    var resolvedPhotoFiles: [String: String] = [:]          // filename -> "placed:<wbId>" | "skipped" | "duplicate"
    var customWallboxGroups: [CustomWallboxGroup] = []      // User-grouped multi-gang wallboxes
    var ungroupedDeviceHrefs: [String] = []                 // RA3 station devices manually split into standalone
    var hiddenControlHrefs: [String] = []                   // Concealed load banks (inside pantry / closet / behind art)
    var passiveSlots: [PassiveWallboxSlot] = []             // Non-RF physical slots (3-way companions & blank plates)
    var dismissedAuditIds: [String] = []                    // Smart Audit finding IDs intentionally dismissed by user

    enum CodingKeys: String, CodingKey {
        case host, certsDirectory, behaviors, roomPresets, buttonRoomBindings, pinnedHomeItems, pointers, mirrorGroups, linkedLightGroups
        case zonePins, zoneFixtures, keypadPins, mediaByEntity
        case customDeviceNames, customFloorPlanRoomNames
        case customRooms, hiddenAreaHrefs, zoneRoomOverrides, keypadRoomOverrides
        case deviceFinishes, buttonEngravings, floorPlanRoomLinks, zoneMinLevels
        case lastPhotoFolderPath, resolvedPhotoFiles
        case customWallboxGroups, ungroupedDeviceHrefs, hiddenControlHrefs, passiveSlots
        case dismissedAuditIds
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        host = try c.decodeIfPresent(String.self, forKey: .host) ?? ""
        certsDirectory = try c.decodeIfPresent(String.self, forKey: .certsDirectory) ?? ""
        behaviors = try c.decodeIfPresent([LightingBehavior].self, forKey: .behaviors) ?? []
        roomPresets = try c.decodeIfPresent([RoomPreset].self, forKey: .roomPresets) ?? []
        buttonRoomBindings = try c.decodeIfPresent([String: [RoomPresetBinding]].self, forKey: .buttonRoomBindings) ?? [:]
        pinnedHomeItems = try c.decodeIfPresent([HomePin].self, forKey: .pinnedHomeItems) ?? []
        pointers = try c.decodeIfPresent([ButtonPointer].self, forKey: .pointers) ?? []
        mirrorGroups = try c.decodeIfPresent([KeypadMirrorGroup].self, forKey: .mirrorGroups) ?? []
        linkedLightGroups = try c.decodeIfPresent([LinkedLightGroup].self, forKey: .linkedLightGroups) ?? []
        zonePins = try c.decodeIfPresent([String: PlanPin].self, forKey: .zonePins) ?? [:]
        zoneFixtures = try c.decodeIfPresent([String: [ZoneFixture]].self, forKey: .zoneFixtures) ?? [:]
        keypadPins = try c.decodeIfPresent([String: PlanPin].self, forKey: .keypadPins) ?? [:]
        mediaByEntity = try c.decodeIfPresent([String: EntityMedia].self, forKey: .mediaByEntity) ?? [:]
        customDeviceNames = try c.decodeIfPresent([String: String].self, forKey: .customDeviceNames) ?? [:]
        customFloorPlanRoomNames = try c.decodeIfPresent([String: String].self, forKey: .customFloorPlanRoomNames) ?? [:]
        customRooms = try c.decodeIfPresent([CustomRoom].self, forKey: .customRooms) ?? []
        hiddenAreaHrefs = try c.decodeIfPresent([String].self, forKey: .hiddenAreaHrefs) ?? []
        zoneRoomOverrides = try c.decodeIfPresent([String: String].self, forKey: .zoneRoomOverrides) ?? [:]
        keypadRoomOverrides = try c.decodeIfPresent([String: String].self, forKey: .keypadRoomOverrides) ?? [:]
        deviceFinishes = try c.decodeIfPresent([String: String].self, forKey: .deviceFinishes) ?? [:]
        buttonEngravings = try c.decodeIfPresent([String: ButtonEngravingStyle].self, forKey: .buttonEngravings) ?? [:]
        floorPlanRoomLinks = try c.decodeIfPresent([String: [String]].self, forKey: .floorPlanRoomLinks) ?? [:]
        zoneMinLevels = try c.decodeIfPresent([String: Int].self, forKey: .zoneMinLevels) ?? [:]
        lastPhotoFolderPath = try c.decodeIfPresent(String.self, forKey: .lastPhotoFolderPath)
        resolvedPhotoFiles = try c.decodeIfPresent([String: String].self, forKey: .resolvedPhotoFiles) ?? [:]
        customWallboxGroups = try c.decodeIfPresent([CustomWallboxGroup].self, forKey: .customWallboxGroups) ?? []
        ungroupedDeviceHrefs = try c.decodeIfPresent([String].self, forKey: .ungroupedDeviceHrefs) ?? []
        hiddenControlHrefs = try c.decodeIfPresent([String].self, forKey: .hiddenControlHrefs) ?? []
        passiveSlots = try c.decodeIfPresent([PassiveWallboxSlot].self, forKey: .passiveSlots) ?? []
        dismissedAuditIds = try c.decodeIfPresent([String].self, forKey: .dismissedAuditIds) ?? []
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        } else {
            r = 0.96; g = 0.62; b = 0.04
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}
