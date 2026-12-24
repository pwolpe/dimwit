import Foundation

struct LutronTimestamp: Codable, Equatable, Hashable, Sendable {
    let Year: Int
    let Month: Int
    let Day: Int
    let Hour: Int
    let Minute: Int
    let Second: Int
    let Utc: String?

    var displayString: String {
        String(format: "%04d-%02d-%02d %02d:%02d:%02d UTC", Year, Month, Day, Hour, Minute, Second)
    }
}

struct LutronArea: Codable, Identifiable, Hashable, Sendable {
    let href: String
    var name: String
    let parentHref: String?
    let isLeaf: Bool
    let sortOrder: Int

    var id: String { href }
}

struct LutronZone: Codable, Identifiable, Hashable, Sendable {
    let href: String
    var name: String
    let areaHref: String
    var areaName: String
    let controlType: String // "Dimmed" | "Switched" | etc.
    let sortOrder: Int

    var id: String { href }
    var isDimmed: Bool { controlType.lowercased() == "dimmed" }
    var isSwitched: Bool { controlType.lowercased() == "switched" }
    var displayName: String { "\(areaName) · \(name)" }
}

struct LutronKeypadDevice: Codable, Identifiable, Hashable, Sendable {
    let href: String
    var name: String
    let controlStationHref: String?
    var stationName: String
    let areaHref: String
    var areaName: String
    let deviceType: String
    let modelNumber: String?
    let serialNumber: Int?
    let localZoneHrefs: [String]
    var buttons: [LutronButton]
    var occupiedPresetHref: String? = nil
    var unoccupiedPresetHref: String? = nil

    var id: String { href }

    var isPrimaryKeypad: Bool {
        let lower = deviceType.lowercased()
        return lower.contains("keypad") || lower.contains("pico")
    }

    var isWallDimmer: Bool {
        let lower = deviceType.lowercased()
        return lower.contains("dimmer") || lower.contains("switch")
    }

    var isOccupancySensor: Bool {
        let lower = deviceType.lowercased()
        return lower.contains("sensor") || lower.contains("occupancy")
    }

    var isPhantom: Bool {
        deviceType.lowercased().contains("phantom")
    }

    var shortTitle: String {
        if stationName.lowercased() == areaName.lowercased() || stationName.isEmpty {
            return "\(areaName) \(name)"
        }
        return "\(stationName)"
    }

    var programmedButtons: [LutronButton] {
        buttons.filter { $0.primaryPresetHref != nil }
    }
}

struct LutronButton: Codable, Identifiable, Hashable, Sendable {
    let href: String
    let deviceHref: String
    let buttonNumber: Int
    var name: String
    var engraving: String
    let programmingModelHref: String?
    let programmingModelType: String?
    let primaryPresetHref: String?
    let secondaryPresetHref: String?
    let ledHref: String?

    var id: String { href }

    var displayLabel: String {
        let trimmed = engraving.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed.replacingOccurrences(of: "\n", with: " / ")
        }
        return name
    }

    var isToggle: Bool {
        programmingModelType == "AdvancedToggleProgrammingModel"
    }
}

enum AssignmentKind: String, Codable, Hashable, Sendable {
    case dimmed
    case switched
}

struct PresetAssignment: Codable, Identifiable, Hashable, Sendable {
    let href: String           // e.g. /dimmedlevelassignment/101
    let presetHref: String     // Parent: /preset/100
    let zoneHref: String       // AssignableResource: /zone/42
    let kind: AssignmentKind
    var level: Int?            // 0..100 for dimmed
    var switchedOn: Bool?      // true="On", false="Off" for switched
    var fadeTime: String       // e.g. "2"
    var delayTime: String      // e.g. "0"

    var id: String { href }

    var fadeSeconds: Double {
        Double(fadeTime) ?? 2.0
    }

    var delaySeconds: Double {
        Double(delayTime) ?? 0.0
    }

    var summaryValue: String {
        switch kind {
        case .dimmed:
            return "\(level ?? 0)%"
        case .switched:
            return (switchedOn ?? false) ? "On" : "Off"
        }
    }
}

/// Snapshot persisted to disk for instant <5ms cold start.
struct CachedSystemSnapshot: Codable, Sendable {
    let host: String
    let projectName: String
    let projectModifiedTimestamp: LutronTimestamp?
    let areas: [LutronArea]
    let zones: [LutronZone]
    let keypads: [LutronKeypadDevice]
    var assignmentsByPreset: [String: [PresetAssignment]]
    var zoneLevels: [String: Int]
    let cachedAt: Date
}

/// A physical wallbox / control station that can hold 1..N ganged devices (keypads, Picos, Maestro dimmers).
struct LutronWallbox: Identifiable, Hashable, Sendable {
    let id: String                 // controlStationHref or fallback deviceHref
    let name: String
    let areaHref: String
    let areaName: String
    let devices: [LutronKeypadDevice]

    var hasKeypad: Bool { devices.contains { $0.isPrimaryKeypad && !$0.isPhantom } }
    var hasDimmer: Bool { devices.contains { $0.isWallDimmer } }
    var localZoneHrefs: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for d in devices {
            for z in d.localZoneHrefs where seen.insert(z).inserted {
                out.append(z)
            }
        }
        return out
    }
    var gangCount: Int { devices.count }
    var primaryDevice: LutronKeypadDevice? {
        devices.first(where: { $0.isPrimaryKeypad && !$0.isPhantom }) ?? devices.first
    }
}
