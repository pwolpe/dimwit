import Foundation
import SwiftUI

enum EngravingAlignment: String, Codable, CaseIterable, Identifiable, Sendable {
    case left = "Left"
    case center = "Center"
    case right = "Right"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .left:   return "text.alignleft"
        case .center: return "text.aligncenter"
        case .right:  return "text.alignright"
        }
    }

    var textAlignment: TextAlignment {
        switch self {
        case .left:   return .leading
        case .center: return .center
        case .right:  return .trailing
        }
    }

    var frameAlignment: Alignment {
        switch self {
        case .left:   return .leading
        case .center: return .center
        case .right:  return .trailing
        }
    }
}

enum EngravingTextCase: String, Codable, CaseIterable, Identifiable, Sendable {
    case asWritten = "Free"
    case titleCase = "Title"
    case allCaps = "CAPS"
    case lowercase = "lower"

    var id: String { rawValue }

    func apply(to text: String) -> String {
        switch self {
        case .asWritten: return text
        case .titleCase: return text.capitalized
        case .allCaps:   return text.uppercased()
        case .lowercase: return text.lowercased()
        }
    }
}

/// Curated catalog of standard Lutron keypad engraving icons (lighting, scenes, rooms, shades, audio).
enum LutronEngravingIcon: String, Codable, CaseIterable, Identifiable, Sendable {
    case lightOn = "Light On"
    case lightOff = "Off / Power"
    case sun = "Sun / Day"
    case moon = "Moon / Night"
    case home = "Home"
    case away = "Away"
    case dim = "Dim / Scene"
    case lamp = "Lamp"
    case bed = "Bed"
    case dining = "Dining"
    case media = "TV / Media"
    case music = "Music"
    case fan = "Fan"
    case shadesOpen = "Shades Open"
    case shadesClosed = "Shades Closed"
    case lock = "Lock"
    case door = "Door / Entry"
    case star = "Favorite"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .lightOn:      return "lightbulb.fill"
        case .lightOff:     return "power"
        case .sun:          return "sun.max"
        case .moon:         return "moon"
        case .home:         return "house"
        case .away:         return "figure.walk"
        case .dim:          return "sparkles"
        case .lamp:         return "lamp.table"
        case .bed:          return "bed.double"
        case .dining:       return "fork.knife"
        case .media:        return "tv"
        case .music:        return "music.note"
        case .fan:          return "fan"
        case .shadesOpen:   return "blinds.horizontal.open"
        case .shadesClosed: return "blinds.horizontal.closed"
        case .lock:         return "lock"
        case .door:         return "door.left.hand.open"
        case .star:         return "star"
        }
    }
}

struct ButtonEngravingStyle: Codable, Hashable, Sendable {
    var alignment: EngravingAlignment = .left
    var textCase: EngravingTextCase = .asWritten
    var icon: LutronEngravingIcon? = nil
}

/// Official Lutron per-keypad engraving constraints (character set, limits, lines, font, alignment).
struct LutronEngravingSpec {
    let familyName: String
    let fontName: String
    let maxLines: Int
    let maxCharsStandard: Int
    let maxCharsCapsOrIcon: Int
    let supportedTextAlignments: [EngravingAlignment]
    let defaultAlignment: EngravingAlignment
    let supportsIcons: Bool

    /// Standard Lutron laser-engraved printable punctuation characters.
    static let allowedSymbols: [String] = ["&", "/", "-", "'", ".", ",", "+", "#", "(", ")", ":", "!"]

    static let allowedCharacterSet: CharacterSet = {
        var set = CharacterSet()
        set.insert(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 ")
        set.insert(charactersIn: "&/-'.,+#():!")
        return set
    }()

    static func forKeypad(_ keypad: LutronKeypadDevice) -> LutronEngravingSpec {
        let dtype = keypad.deviceType.lowercased()
        let model = (keypad.modelNumber ?? "").uppercased()

        if dtype.contains("sunnata") || model.hasPrefix("RRST") {
            return LutronEngravingSpec(
                familyName: "Sunnata",
                fontName: "Helvetica Neue",
                maxLines: 2,
                maxCharsStandard: 10,
                maxCharsCapsOrIcon: 7,
                supportedTextAlignments: [.left, .center],
                defaultAlignment: .left,
                supportsIcons: true
            )
        }

        if dtype.contains("pico") {
            let isLargeBtnPico = dtype.contains("pico2button") || dtype.contains("pico4button")
                || model.contains("2B") || model.contains("4B")
            return LutronEngravingSpec(
                familyName: "Pico",
                fontName: "Helvetica Neue",
                maxLines: isLargeBtnPico ? 2 : 1,
                maxCharsStandard: 10,
                maxCharsCapsOrIcon: 7,
                supportedTextAlignments: [.left, .center, .right],
                defaultAlignment: .center,
                supportsIcons: true
            )
        }

        // seeTouch (3-button spaced & 6-button)
        return LutronEngravingSpec(
            familyName: "seeTouch",
            fontName: "Arial",
            maxLines: 1,
            maxCharsStandard: 10,
            maxCharsCapsOrIcon: 7,
            supportedTextAlignments: [.left, .center, .right],
            defaultAlignment: .left,
            supportsIcons: true
        )
    }

    func maxCharsPerLine(text: String, textCase: EngravingTextCase, hasIcon: Bool) -> Int {
        let letters = text.filter(\.isLetter)
        let isEffectivelyAllCaps = textCase == .allCaps
            || (!letters.isEmpty && letters.allSatisfy(\.isUppercase) && letters.count >= 2)
        if hasIcon || isEffectivelyAllCaps {
            return maxCharsCapsOrIcon
        }
        return maxCharsStandard
    }

    /// Lutron rule: when text AND an icon share a button, text is left-justified and the icon sits on the right.
    func effectiveAlignments(hasText: Bool, hasIcon: Bool) -> [EngravingAlignment] {
        if hasIcon && hasText {
            return [.left]
        }
        if hasIcon && !hasText {
            return [.center]
        }
        return supportedTextAlignments
    }

    /// Strip any characters Lutron's engraving font won't accept, returning both cleaned text and rejected chars.
    func sanitize(_ input: String) -> (cleaned: String, rejected: [Character]) {
        var out = ""
        var rejected: [Character] = []
        for ch in input {
            if ch == "\n" && maxLines > 1 {
                out.append(ch)
                continue
            }
            let scalarsValid = ch.unicodeScalars.allSatisfy { Self.allowedCharacterSet.contains($0) }
            if scalarsValid {
                out.append(ch)
            } else if ch != "\r" {
                if !rejected.contains(ch) {
                    rejected.append(ch)
                }
            }
        }
        // Enforce maxLines
        let rawLines = out.components(separatedBy: "\n")
        if rawLines.count > maxLines {
            out = rawLines.prefix(maxLines).joined(separator: "\n")
        }
        return (out, rejected)
    }

    func validate(text: String, textCase: EngravingTextCase, hasIcon: Bool) -> (isValid: Bool, maxPerLine: Int, longestLine: Int, linesCount: Int) {
        let lines = text.isEmpty ? [""] : text.components(separatedBy: "\n")
        let effectiveMaxLines = hasIcon ? 1 : maxLines
        let limit = maxCharsPerLine(text: text, textCase: textCase, hasIcon: hasIcon)
        let longest = lines.map(\.count).max() ?? 0
        let valid = lines.count <= effectiveMaxLines && longest <= limit
        return (valid, limit, longest, lines.count)
    }
}
