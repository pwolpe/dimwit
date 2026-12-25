import Foundation
import SwiftUI

enum AuditSeverity: String {
    case warning = "Issue"
    case suggestion = "Suggestion"
    case info = "Tip"

    var color: Color {
        switch self {
        case .warning:    return .orange
        case .suggestion: return .cyan
        case .info:       return .secondary
        }
    }

    var icon: String {
        switch self {
        case .warning:    return "exclamationmark.triangle.fill"
        case .suggestion: return "sparkles"
        case .info:       return "info.circle.fill"
        }
    }
}

enum AuditAction {
    case fixLinkedLight(groupId: UUID)
    case addMissingOffLights(buttonHref: String, slot: PresetSlot, zoneHrefs: [String])
    case raiseToLowEndTrim(presetHref: String, zoneHref: String, minLevel: Int)
    case linkKeypads(keypadA: String, keypadB: String)
    case linkLights(zoneA: String, zoneB: String)
    case inspectButton(keypadHref: String, buttonHref: String)
}

struct AuditFinding: Identifiable {
    let id: String
    let severity: AuditSeverity
    let title: String
    let detail: String
    let actionLabel: String
    let action: AuditAction
}

/// Instant (<5ms) deterministic auditor scanning all Home rooms, lights, keypads,
/// presets, and engravings to catch real Lutron Designer bugs and suggest helpful Links.
@MainActor
enum ApartmentAuditor {
    static func run(on appState: AppState, includeDismissed: Bool = false) -> [AuditFinding] {
        var findings: [AuditFinding] = []
        let dismissed = Set(appState.userStore.dismissedAuditIds)

        // 1. Linked lights with mismatched keypad buttons
        for grp in appState.userStore.linkedLightGroups {
            let mismatches = appState.auditButtons(for: grp)
            if !mismatches.isEmpty {
                let sample = mismatches.prefix(2).map { "\($0.keypad.shortTitle) · \($0.button.displayLabel)" }.joined(separator: ", ")
                findings.append(AuditFinding(
                    id: "linked-mismatch::\(grp.id.uuidString)",
                    severity: .warning,
                    title: "\(grp.name): \(mismatches.count) mismatched keypad button\(mismatches.count == 1 ? "" : "s")",
                    detail: "Buttons set these linked lights to different brightnesses (\(sample)).",
                    actionLabel: "Fix…",
                    action: .fixLinkedLight(groupId: grp.id)
                ))
            }
        }

        // 1b. Presets setting a dimmed Load below its Low-End Trim (flicker / dropout zone!)
        for kp in appState.primaryKeypads {
            for btn in kp.programmedButtons {
                guard let pHref = btn.primaryPresetHref else { continue }
                for a in appState.assignmentsByPreset[pHref] ?? [] {
                    guard a.kind == .dimmed, let lvl = a.level, lvl > 0,
                          let minTrim = appState.lowEndTrim(for: a.zoneHref),
                          lvl < minTrim else { continue }
                    let zName = appState.zoneByHref[a.zoneHref].map { appState.lightFullDisplayName(for: $0) } ?? a.zoneHref
                    findings.append(AuditFinding(
                        id: "below-trim::\(pHref)::\(a.zoneHref)",
                        severity: .warning,
                        title: "\(appState.displayName(for: kp)) · \(btn.displayLabel) sets \(zName) to \(lvl)%",
                        detail: "Below this load's \(minTrim)% Low-End Trim (may flicker or fail to turn on).",
                        actionLabel: "Raise to \(minTrim)%",
                        action: .raiseToLowEndTrim(presetHref: pHref, zoneHref: a.zoneHref, minLevel: minTrim)
                    ))
                }
            }
        }

        // 2. Incomplete "Away" / "All Off" / "Goodnight" buttons
        //    - For Away / All Off: check all non-fan zones across the whole home.
        //    - For Goodnight: only flag missing lights INSIDE rooms where Goodnight already turns off a light
        //      (ignoring fan-only safety sweeps and occupancy-sensor rooms that auto-off themselves!).
        //    - Deduplicate across Linked Keypad Twin groups so twin keypads don't repeat the same finding.
        let nonFanZones = appState.zones.filter { !appState.isFanOrUnsafeToPulse($0) }
        let nonFanSet = Set(nonFanZones.map(\.href))
        let sensorRoomIds = Set(appState.keypads.filter(\.isOccupancySensor).map { appState.roomId(for: $0) })
        var seenMirrorButtonKeys = Set<String>()
        for kp in appState.primaryKeypads {
            let mg = appState.mirrorGroup(for: kp.href)
            for btn in kp.programmedButtons {
                let label = btn.displayLabel.lowercased()
                let isAwayOrAllOff = label.contains("away") || label.contains("all off")
                let isGoodnight = label.contains("goodnight")
                guard (isAwayOrAllOff || isGoodnight), let pHref = btn.primaryPresetHref else { continue }
                if let mg {
                    let dedupKey = "\(mg.id.uuidString)::\(btn.buttonNumber)"
                    guard seenMirrorButtonKeys.insert(dedupKey).inserted else { continue }
                }
                let assigns = appState.assignmentsByPreset[pHref] ?? []
                let offAssigns = assigns.filter { a in
                    (a.kind == .dimmed && (a.level ?? 0) == 0) || (a.kind == .switched && !(a.switchedOn ?? false))
                }
                guard offAssigns.count >= 10 else { continue }
                let covered = Set(assigns.map(\.zoneHref))

                let candidatePool: Set<String>
                if isGoodnight && !isAwayOrAllOff {
                    // Only consider rooms where Goodnight turns off an actual light (not just an exhaust fan sweep)
                    let lightTouchedRooms = Set(offAssigns.compactMap { a -> String? in
                        guard let z = appState.zoneByHref[a.zoneHref], !appState.isFanOrUnsafeToPulse(z) else { return nil }
                        return appState.roomId(for: z)
                    }).subtracting(sensorRoomIds)
                    candidatePool = Set(nonFanZones.filter { lightTouchedRooms.contains(appState.roomId(for: $0)) }.map(\.href))
                } else {
                    candidatePool = nonFanSet
                }

                let missing = candidatePool.subtracting(covered).sorted { a, b in
                    (appState.zoneByHref[a]?.displayName ?? a) < (appState.zoneByHref[b]?.displayName ?? b)
                }
                if !missing.isEmpty && missing.count <= 15 {
                    let ownerName = mg?.name ?? appState.displayName(for: kp)
                    let names = missing.prefix(4).compactMap { appState.zoneByHref[$0]?.displayName }.joined(separator: ", ")
                    let more = missing.count > 4 ? " +\(missing.count - 4) more" : ""
                    findings.append(AuditFinding(
                        id: "incomplete-off::\(btn.href)",
                        severity: .warning,
                        title: "\(ownerName) · \(btn.displayLabel) misses \(missing.count) light\(missing.count == 1 ? "" : "s")",
                        detail: "Turns off \(offAssigns.count) loads, but leaves out: \(names)\(more).",
                        actionLabel: "Add All as Off",
                        action: .addMissingOffLights(buttonHref: btn.href, slot: .primary, zoneHrefs: missing)
                    ))
                }
            }
        }

        // 3. Likely Linked Load pairs (e.g. matching fixtures in the same room sharing a prefix)
        let unlinkedZones = appState.zones.filter { appState.linkedLightGroup(for: $0.href) == nil && !appState.isFanOrUnsafeToPulse($0) }
        var pairedSeen = Set<String>()
        for i in 0..<unlinkedZones.count {
            let zA = unlinkedZones[i]
            let wordsA = zA.name.lowercased().split(separator: " ").map(String.init)
            guard wordsA.count >= 2 else { continue }
            for j in (i + 1)..<unlinkedZones.count {
                let zB = unlinkedZones[j]
                guard zA.isDimmed == zB.isDimmed,
                      appState.roomId(for: zA) == appState.roomId(for: zB) else { continue }
                let wordsB = zB.name.lowercased().split(separator: " ").map(String.init)
                guard wordsB.count >= 2 else { continue }
                if wordsA[0] == wordsB[0] && wordsA[1] == wordsB[1] {
                    let pairKey = [zA.href, zB.href].sorted().joined(separator: "::")
                    guard pairedSeen.insert(pairKey).inserted else { continue }
                    findings.append(AuditFinding(
                        id: "suggest-light-link::\(pairKey)",
                        severity: .suggestion,
                        title: "Link '\(zA.name)' & '\(zB.name)'?",
                        detail: "Both are in \(appState.roomName(for: zA)) and look like paired fixtures that could dim as one.",
                        actionLabel: "Link Lights",
                        action: .linkLights(zoneA: zA.href, zoneB: zB.href)
                    ))
                }
            }
        }

        // 4. Nearly-identical unlinked Keypads: compare BUTTON-BY-BUTTON (matching button numbers!)
        //    so a bedroom keypad that happens to share ONE "Morning" button with a living room keypad never false-positives.
        let kps = appState.primaryKeypads
        var kpPairsSeen = Set<String>()
        for i in 0..<kps.count {
            let kpA = kps[i]
            for j in (i + 1)..<kps.count {
                let kpB = kps[j]
                guard appState.areKeypadsCompatible(kpA, kpB) else { continue }
                if let gA = appState.mirrorGroup(for: kpA.href), gA.keypadHrefs.contains(kpB.href) {
                    continue
                }
                let pairKey = [kpA.href, kpB.href].sorted().joined(separator: "::")
                guard kpPairsSeen.insert(pairKey).inserted else { continue }

                let btnsA = Dictionary(uniqueKeysWithValues: kpA.programmedButtons.map { ($0.buttonNumber, $0) })
                let btnsB = Dictionary(uniqueKeysWithValues: kpB.programmedButtons.map { ($0.buttonNumber, $0) })
                let allNums = Set(btnsA.keys).union(btnsB.keys)
                guard allNums.count >= 2 else { continue }

                var matchingButtons = 0
                for num in allNums {
                    let zA = Set((btnsA[num]?.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []).map(\.zoneHref))
                    let zB = Set((btnsB[num]?.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []).map(\.zoneHref))
                    let union = zA.union(zB).count
                    if union > 0 && Double(zA.intersection(zB).count) / Double(union) >= 0.50 {
                        matchingButtons += 1
                    }
                }
                let matchRatio = Double(matchingButtons) / Double(allNums.count)
                if matchRatio >= 0.60 {
                    findings.append(AuditFinding(
                        id: "suggest-kp-link::\(pairKey)",
                        severity: .suggestion,
                        title: "Link '\(appState.displayName(for: kpA))' & '\(appState.displayName(for: kpB))'?",
                        detail: "Same keypad layout with \(matchingButtons) of \(allNums.count) buttons controlling the same lights.",
                        actionLabel: "Compare & Link…",
                        action: .linkKeypads(keypadA: kpA.href, keypadB: kpB.href)
                    ))
                }
            }
        }

        // 5. Empty / unprogrammed buttons & over-length Lutron engravings
        for kp in appState.primaryKeypads {
            let spec = LutronEngravingSpec.forKeypad(kp)
            for btn in kp.programmedButtons {
                let assigns = btn.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
                if assigns.isEmpty {
                    findings.append(AuditFinding(
                        id: "empty-btn::\(btn.href)",
                        severity: .info,
                        title: "\(appState.displayName(for: kp)) · #\(btn.buttonNumber) '\(btn.displayLabel)' has 0 lights",
                        detail: "Pressing this button currently does nothing.",
                        actionLabel: "Inspect",
                        action: .inspectButton(keypadHref: kp.href, buttonHref: btn.href)
                    ))
                }

                let trimmed = btn.engraving.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    let style = appState.engravingStyle(for: btn.href, keypad: kp)
                    let v = spec.validate(text: trimmed, textCase: style.textCase, hasIcon: style.icon != nil)
                    if !v.isValid {
                        findings.append(AuditFinding(
                            id: "long-eng::\(btn.href)",
                            severity: .info,
                            title: "Engraving too long: '\(btn.displayLabel)' (\(v.longestLine)/\(v.maxPerLine) chars)",
                            detail: "On \(appState.displayName(for: kp)) (\(spec.familyName)), Lutron limits engraving to \(v.maxPerLine) chars per line.",
                            actionLabel: "Shorten",
                            action: .inspectButton(keypadHref: kp.href, buttonHref: btn.href)
                        ))
                    }
                }
            }
        }

        if includeDismissed {
            return findings
        }
        return findings.filter { !dismissed.contains($0.id) }
    }
}
