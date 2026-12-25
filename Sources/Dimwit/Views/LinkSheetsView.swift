import SwiftUI

/// Clean, searchable sheet for picking another button (or existing Shared Scene) to link with!
/// Surfaces Smart Matches (buttons controlling the same lights!) right at the top.
struct LinkButtonPickerSheet: View {
    @Environment(AppState.self) private var appState
    let picker: PendingButtonLinkPicker

    @State private var search = ""

    var body: some View {
        let sourceKp = appState.keypadByHref[picker.keypadHref]
        let sourceBtn = appState.buttonByHref[picker.buttonHref]
        let sourceTitle = "\(sourceKp.map { appState.displayName(for: $0) } ?? "Keypad") · \(sourceBtn?.displayLabel ?? "Button")"
        let sourceZones = Set(
            (sourceBtn.flatMap { appState.presetHref(for: $0, slot: picker.slot) }
                .flatMap { appState.assignmentsByPreset[$0] } ?? []).map(\.zoneHref)
        )
        let twinGroup = appState.mirrorGroup(for: picker.keypadHref)
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let otherKeypads = appState.primaryKeypads.filter { other in
            if other.href == picker.keypadHref { return false }
            if let twinGroup, twinGroup.keypadHrefs.contains(other.href) { return false }
            return !other.programmedButtons.isEmpty
        }.sorted { a, b in
            let ra = appState.roomName(for: a), rb = appState.roomName(for: b)
            if ra != rb { return ra.localizedCaseInsensitiveCompare(rb) == .orderedAscending }
            return appState.displayName(for: a).localizedCaseInsensitiveCompare(appState.displayName(for: b)) == .orderedAscending
        }

        // Smart Matches: buttons on other keypads sharing at least 1 light with this button
        let smartMatches: [(kp: LutronKeypadDevice, btn: LutronButton, sharedCount: Int, sharedSample: String)] = {
            guard !sourceZones.isEmpty else { return [] }
            var out: [(LutronKeypadDevice, LutronButton, Int, String)] = []
            for okp in otherKeypads {
                for obtn in okp.programmedButtons {
                    let oZones = Set((obtn.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []).map(\.zoneHref))
                    let shared = sourceZones.intersection(oZones)
                    guard !shared.isEmpty else { continue }
                    let sample = shared.prefix(2).compactMap { appState.zoneByHref[$0]?.name }.sorted().joined(separator: ", ")
                    out.append((okp, obtn, shared.count, sample))
                }
            }
            return out.sorted { $0.2 > $1.2 }.prefix(6).map { $0 }
        }()

        let filteredKeypads = otherKeypads.compactMap { kp -> (LutronKeypadDevice, [LutronButton])? in
            if q.isEmpty { return (kp, kp.programmedButtons) }
            let room = appState.roomName(for: kp).lowercased()
            let kpName = appState.displayName(for: kp).lowercased()
            if room.contains(q) || kpName.contains(q) { return (kp, kp.programmedButtons) }
            let matching = kp.programmedButtons.filter { $0.displayLabel.lowercased().contains(q) }
            return matching.isEmpty ? nil : (kp, matching)
        }

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "infinity.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Link '\(sourceTitle)'")
                        .font(.headline)
                    Text("Pick another button to keep permanently in sync — or link into an existing Shared Scene.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") {
                    appState.pendingButtonLinkPicker = nil
                }
                .keyboardShortcut(.cancelAction)
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Filter by room, keypad, or button name…", text: $search)
                    .textFieldStyle(.plain)
                    .font(.callout)
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.10), lineWidth: 1).allowsHitTesting(false))

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if q.isEmpty && !smartMatches.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("CONTROLS THE SAME LIGHTS")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .tracking(0.8)
                                .foregroundStyle(.purple)

                            ForEach(smartMatches, id: \.btn.href) { item in
                                Button {
                                    selectPeerButton(item.btn, sourceBtn: sourceBtn)
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "sparkles")
                                            .font(.caption)
                                            .foregroundStyle(.purple)
                                        VStack(alignment: .leading, spacing: 1.5) {
                                            Text("\(appState.roomName(for: item.kp)) · \(appState.displayName(for: item.kp)) — #\(item.btn.buttonNumber) \(item.btn.displayLabel)")
                                                .font(.callout.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text("Shares \(item.sharedCount) light\(item.sharedCount == 1 ? "" : "s"): \(item.sharedSample)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Text("Compare →")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.purple)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(Color.purple.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.purple.opacity(0.28), lineWidth: 1).allowsHitTesting(false))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if q.isEmpty && !appState.userStore.behaviors.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("EXISTING SHARED SCENES")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .tracking(0.8)
                                .foregroundStyle(.secondary)

                            ForEach(appState.userStore.behaviors) { beh in
                                Button {
                                    guard let sourceBtn else { return }
                                    appState.activeSheet = nil
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
                                        appState.requestButtonLink(button: sourceBtn, slot: picker.slot, toBehaviorId: beh.id)
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "infinity")
                                            .font(.caption.bold())
                                            .foregroundStyle(beh.swiftColor)
                                        Text(beh.name)
                                            .font(.callout.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Text("\(beh.targets.count) lights")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        Image(systemName: "chevron.right")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("ALL KEYPADS")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)

                        ForEach(filteredKeypads, id: \.0.href) { kp, btns in
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(appState.roomName(for: kp)) · \(appState.displayName(for: kp))")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                                    ForEach(btns) { obtn in
                                        Button {
                                            selectPeerButton(obtn, sourceBtn: sourceBtn)
                                        } label: {
                                            HStack(spacing: 6) {
                                                Text("#\(obtn.buttonNumber)")
                                                    .font(.caption2.bold().monospacedDigit())
                                                    .foregroundStyle(.secondary)
                                                Text(obtn.displayLabel)
                                                    .font(.caption.weight(.medium))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                Spacer()
                                            }
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 6)
                                            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 380)
        }
        .padding(20)
        .frame(width: 560)
    }

    private func selectPeerButton(_ peer: LutronButton, sourceBtn: LutronButton?) {
        guard let sourceBtn else { return }
        appState.activeSheet = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            appState.requestDirectButtonToButtonLink(button: sourceBtn, slot: picker.slot, peerButton: peer)
        }
    }
}

/// Crisp A vs. B Side-by-Side Comparison Grid when linking two keypads together.
/// Supports instant All-A / All-B OR cherry-picking a winner per button!
struct MirrorLinkConfirmSheet: View {
    @Environment(AppState.self) private var appState
    let pending: PendingMirrorLink

    @State private var groupName: String
    /// buttonNumber -> true (Keep Keypad A) | false (Keep Keypad B)
    @State private var winnersByButton: [Int: Bool]
    @State private var expandedButtons: Set<Int> = []

    init(pending: PendingMirrorLink) {
        self.pending = pending
        self._groupName = State(initialValue: pending.suggestedName)
        var initial: [Int: Bool] = [:]
        for d in pending.diffs {
            initial[d.buttonNumber] = true
        }
        self._winnersByButton = State(initialValue: initial)
    }

    private var aWinCount: Int { pending.diffs.filter { winnersByButton[$0.buttonNumber] ?? true }.count }
    private var bWinCount: Int { pending.diffs.count - aWinCount }

    var body: some View {
        let kpA = appState.keypadByHref[pending.keypadAHref]
        let kpB = appState.keypadByHref[pending.keypadBHref]
        let shortA = kpA.map { appState.displayName(for: $0) } ?? "Keypad A"
        let shortB = kpB.map { appState.displayName(for: $0) } ?? "Keypad B"
        let roomA = kpA.map { appState.roomName(for: $0) } ?? ""
        let roomB = kpB.map { appState.roomName(for: $0) } ?? ""

        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "infinity.circle.fill")
                    .font(.title)
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Compare & Link Keypads")
                        .font(.headline)
                    Text("Linked keypads stay 100% identical. Pick a winner overall or per button below.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if pending.diffs.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("All buttons on \(shortA) and \(shortB) already match 100%!")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            } else {
                // Crisp Tabular Comparison Header (Setting | Keypad A | Keypad B | Winner)
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Text("BUTTON / SETTING")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Button {
                            for d in pending.diffs { winnersByButton[d.buttonNumber] = true }
                        } label: {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text("A · \(shortA)")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.cyan)
                                    .lineLimit(1)
                                Text(roomA.isEmpty ? "Pick All A" : "\(roomA) · All A")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.cyan.opacity(0.75))
                            }
                        }
                        .buttonStyle(.plain)
                        .frame(width: 115, alignment: .trailing)
                        .help("Select Keypad A as the winner for all buttons")

                        Button {
                            for d in pending.diffs { winnersByButton[d.buttonNumber] = false }
                        } label: {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text("B · \(shortB)")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.purple)
                                    .lineLimit(1)
                                Text(roomB.isEmpty ? "Pick All B" : "\(roomB) · All B")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.purple.opacity(0.75))
                            }
                        }
                        .buttonStyle(.plain)
                        .frame(width: 115, alignment: .trailing)
                        .help("Select Keypad B as the winner for all buttons")

                        Text("WINNER")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .frame(width: 72, alignment: .center)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.06))

                    Divider()

                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(pending.diffs) { d in
                                let keepA = winnersByButton[d.buttonNumber] ?? true
                                let isExpanded = expandedButtons.contains(d.buttonNumber)
                                let visibleDiffs = isExpanded ? d.zoneDiffs : Array(d.zoneDiffs.prefix(4))

                                VStack(spacing: 0) {
                                    // Button Row Header with Per-Button A/B Winner Toggle
                                    HStack(spacing: 8) {
                                        HStack(spacing: 6) {
                                            Text("#\(d.buttonNumber)")
                                                .font(.caption2.bold().monospacedDigit())
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 4))
                                            Text(d.engravingDiffers ? "Label & \(d.zoneDiffs.count) lights" : "\(d.labelA) (\(d.zoneDiffs.count) diffs)")
                                                .font(.caption.weight(.semibold))
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                        Text(d.labelA)
                                            .font(.caption.weight(keepA ? .bold : .regular))
                                            .foregroundStyle(keepA ? Color.cyan : Color.secondary)
                                            .lineLimit(1)
                                            .frame(width: 115, alignment: .trailing)

                                        Text(d.labelB)
                                            .font(.caption.weight(!keepA ? .bold : .regular))
                                            .foregroundStyle(!keepA ? Color.purple : Color.secondary)
                                            .lineLimit(1)
                                            .frame(width: 115, alignment: .trailing)

                                        HStack(spacing: 3) {
                                            winnerPill("A", active: keepA, tint: .cyan) {
                                                winnersByButton[d.buttonNumber] = true
                                            }
                                            winnerPill("B", active: !keepA, tint: .purple) {
                                                winnersByButton[d.buttonNumber] = false
                                            }
                                        }
                                        .frame(width: 72, alignment: .center)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.035))

                                    // Crisp Aligned Light Rows
                                    ForEach(Array(visibleDiffs.enumerated()), id: \.element) { idx, zd in
                                        let zName = appState.zoneByHref[zd.zoneHref]?.displayName ?? zd.zoneHref
                                        HStack(spacing: 8) {
                                            Text(zName)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .padding(.leading, 18)
                                                .frame(maxWidth: .infinity, alignment: .leading)

                                            Text(zd.expected ?? "—")
                                                .font(.caption2.weight(keepA ? .semibold : .regular).monospacedDigit())
                                                .foregroundStyle(keepA ? Color.cyan : Color.secondary.opacity(0.6))
                                                .frame(width: 115, alignment: .trailing)

                                            Text(zd.actual ?? "—")
                                                .font(.caption2.weight(!keepA ? .semibold : .regular).monospacedDigit())
                                                .foregroundStyle(!keepA ? Color.purple : Color.secondary.opacity(0.6))
                                                .frame(width: 115, alignment: .trailing)

                                            Image(systemName: "checkmark")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(keepA ? Color.cyan.opacity(0.75) : Color.purple.opacity(0.75))
                                                .frame(width: 72, alignment: .center)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 4)
                                        .background(idx.isMultiple(of: 2) ? Color.clear : Color.white.opacity(0.018))
                                    }

                                    if d.zoneDiffs.count > 4 {
                                        Button {
                                            if isExpanded { expandedButtons.remove(d.buttonNumber) }
                                            else { expandedButtons.insert(d.buttonNumber) }
                                        } label: {
                                            Text(isExpanded ? "Show fewer" : "+ \(d.zoneDiffs.count - 4) more light differences")
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.cyan.opacity(0.85))
                                                .padding(.leading, 30)
                                                .padding(.vertical, 5)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    Divider().opacity(0.45)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 290)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.10), lineWidth: 1).allowsHitTesting(false))
            }

            Divider()

            HStack(spacing: 8) {
                Button("Cancel") {
                    appState.pendingMirrorLink = nil
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                if pending.diffs.isEmpty {
                    Button("Link Keypads") {
                        Task {
                            await appState.confirmMirrorLink(
                                masterHref: pending.keypadAHref,
                                followerHref: pending.keypadBHref,
                                existingGroupId: pending.existingGroupId,
                                groupName: groupName
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                    .keyboardShortcut(.defaultAction)
                } else {
                    let ctaTitle: String = {
                        if bWinCount == 0 { return "Link & Keep All A (\(shortA))" }
                        if aWinCount == 0 { return "Link & Keep All B (\(shortB))" }
                        return "Link & Merge (\(aWinCount) A, \(bWinCount) B)"
                    }()
                    Button(ctaTitle) {
                        var winnerMap: [Int: String] = [:]
                        for d in pending.diffs {
                            winnerMap[d.buttonNumber] = (winnersByButton[d.buttonNumber] ?? true)
                                ? pending.keypadAHref
                                : pending.keypadBHref
                        }
                        Task {
                            if aWinCount == 0 {
                                await appState.confirmMirrorLink(
                                    masterHref: pending.keypadBHref,
                                    followerHref: pending.keypadAHref,
                                    existingGroupId: pending.existingGroupId,
                                    groupName: groupName
                                )
                            } else {
                                await appState.confirmMirrorLink(
                                    masterHref: pending.keypadAHref,
                                    followerHref: pending.keypadBHref,
                                    existingGroupId: pending.existingGroupId,
                                    groupName: groupName,
                                    buttonWinners: bWinCount > 0 ? winnerMap : nil
                                )
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(aWinCount == 0 ? .purple : .cyan)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 650)
    }

    private func winnerPill(_ title: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: active ? .bold : .medium))
                .frame(width: 28, height: 20)
                .background(active ? tint.opacity(0.28) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(active ? tint : Color.white.opacity(0.10), lineWidth: 1).allowsHitTesting(false))
                .foregroundStyle(active ? tint : Color.secondary)
        }
        .buttonStyle(.plain)
    }
}

/// Crisp A vs. B Comparison Table when linking two buttons together so they always stay in sync.
struct ButtonLinkConfirmSheet: View {
    @Environment(AppState.self) private var appState
    let pending: PendingButtonLink

    @State private var keepThisButton: Bool = false

    var body: some View {
        let btn = appState.buttonByHref[pending.buttonHref]
        let kp = btn.flatMap { appState.keypadByHref[$0.deviceHref] }
        let btnTitle = "\(kp.map { appState.displayName(for: $0) } ?? "Keypad") · \(btn?.displayLabel ?? "Button")"

        let targetTitle: String = {
            if let pHref = pending.targetPeerButtonHref, let pBtn = appState.buttonByHref[pHref] {
                let pKp = appState.keypadByHref[pBtn.deviceHref]
                return "\(pKp.map { appState.displayName(for: $0) } ?? "Keypad") · \(pBtn.displayLabel)"
            }
            if let behId = pending.targetBehaviorId, let beh = appState.behaviorById[behId] {
                return beh.name
            }
            return "Other Button"
        }()

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "infinity.circle.fill")
                    .font(.title)
                    .foregroundStyle(.purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Compare & Link Buttons")
                        .font(.headline)
                    Text("Once linked, editing either button keeps both synced on your RA3 processor.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if pending.diffs.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Both buttons already control the exact same lights!")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            } else {
                // Crisp 3-Column Comparison Table (Light | Button A | Button B)
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Text("LIGHT (\(pending.diffs.count) DIFF\(pending.diffs.count == 1 ? "" : "S"))")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Button { keepThisButton = true } label: {
                            HStack(spacing: 4) {
                                if keepThisButton {
                                    Image(systemName: "checkmark.circle.fill").font(.caption2)
                                }
                                Text("A · \(btnTitle)")
                                    .font(.caption2.bold())
                                    .lineLimit(1)
                            }
                            .foregroundStyle(keepThisButton ? Color.amberAccent : Color.amberAccent.opacity(0.65))
                        }
                        .buttonStyle(.plain)
                        .frame(width: 145, alignment: .trailing)

                        Button { keepThisButton = false } label: {
                            HStack(spacing: 4) {
                                if !keepThisButton {
                                    Image(systemName: "checkmark.circle.fill").font(.caption2)
                                }
                                Text("B · \(targetTitle)")
                                    .font(.caption2.bold())
                                    .lineLimit(1)
                            }
                            .foregroundStyle(!keepThisButton ? Color.purple : Color.purple.opacity(0.65))
                        }
                        .buttonStyle(.plain)
                        .frame(width: 145, alignment: .trailing)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.06))

                    Divider()

                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(pending.diffs.enumerated()), id: \.element) { idx, d in
                                let zName = appState.zoneByHref[d.zoneHref]?.displayName ?? d.zoneHref
                                HStack(spacing: 8) {
                                    Text(zName)
                                        .font(.caption)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                    Text(d.actual ?? "—")
                                        .font(.caption.weight(keepThisButton ? .bold : .regular).monospacedDigit())
                                        .foregroundStyle(keepThisButton ? Color.amberAccent : Color.secondary.opacity(0.65))
                                        .frame(width: 145, alignment: .trailing)

                                    Text(d.expected ?? "—")
                                        .font(.caption.weight(!keepThisButton ? .bold : .regular).monospacedDigit())
                                        .foregroundStyle(!keepThisButton ? Color.purple : Color.secondary.opacity(0.65))
                                        .frame(width: 145, alignment: .trailing)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(idx.isMultiple(of: 2) ? Color.clear : Color.white.opacity(0.025))
                            }
                        }
                    }
                    .frame(maxHeight: 230)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.10), lineWidth: 1).allowsHitTesting(false))

                // Clear winner toggle
                Picker("Keep Settings From", selection: $keepThisButton) {
                    Text("A · \(btnTitle)").tag(true)
                    Text("B · \(targetTitle)").tag(false)
                }
                .pickerStyle(.segmented)
                .controlSize(.regular)
            }

            Divider()

            HStack(spacing: 8) {
                Button("Cancel") {
                    appState.pendingButtonLink = nil
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button(pending.diffs.isEmpty
                       ? "Link Together"
                       : (keepThisButton ? "Link & Keep A (\(btn?.displayLabel ?? "This"))" : "Link & Keep B (\(targetTitle))")) {
                    Task {
                        await appState.confirmButtonLink(
                            pending: pending,
                            keepCurrentButtonLights: pending.diffs.isEmpty ? true : keepThisButton,
                            sceneName: pending.suggestedSceneName
                        )
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(pending.diffs.isEmpty ? .purple : (keepThisButton ? .amberAccent : .purple))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 600)
    }
}

/// Shows every existing wall keypad button that sets linked lights inconsistently (or misses one partner)
/// and offers 1-click hardware harmonization on RA3.
struct LinkedLightsAuditSheet: View {
    @Environment(AppState.self) private var appState
    let audit: PendingLinkedLightAudit

    @State private var editableMismatches: [LinkedLightButtonMismatch]

    init(audit: PendingLinkedLightAudit) {
        self.audit = audit
        self._editableMismatches = State(initialValue: audit.mismatches)
    }

    var body: some View {
        let memberZones = audit.group.zoneHrefs.compactMap { appState.zoneByHref[$0] }

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "infinity.circle.fill")
                    .font(.title)
                    .foregroundStyle(.amberAccent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Match '\(audit.group.name)' Across Keypads")
                        .font(.headline)
                    Text(memberZones.map(\.name).joined(separator: " + "))
                        .font(.caption)
                        .foregroundStyle(.amberAccent)
                }
            }

            if editableMismatches.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Every keypad button in your apartment already sets these linked lights identically!")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            } else {
                Text("Found \(editableMismatches.count) keypad button\(editableMismatches.count == 1 ? "" : "s") where these linked lights aren't matched yet. Pick the level you want both lights to use:")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(editableMismatches.indices, id: \.self) { idx in
                            auditRow(index: idx)
                        }
                    }
                }
                .frame(maxHeight: 290)
            }

            Divider()

            HStack {
                Button(editableMismatches.isEmpty ? "Done" : "Skip for Now") {
                    appState.pendingLinkedLightAudit = nil
                }
                Spacer()
                if !editableMismatches.isEmpty {
                    Button("Match \(editableMismatches.count) Button\(editableMismatches.count == 1 ? "" : "s") on RA3") {
                        let updated = PendingLinkedLightAudit(group: audit.group, mismatches: editableMismatches)
                        Task { await appState.applyLinkedLightAudit(updated) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.amberAccent)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 580)
    }

    private func auditRow(index idx: Int) -> some View {
        let item = editableMismatches[idx]
        let chosen = item.proposedTarget
        let targetDesc = chosen.kind == .dimmed
            ? "Both \(chosen.level)%"
            : (chosen.switchedOn ? "Both On" : "Both Off")

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(appState.roomName(for: item.keypad)) · \(appState.displayName(for: item.keypad))")
                    .font(.callout.bold())
                Text("— \(item.button.displayLabel)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("→ \(targetDesc)")
                    .font(.callout.bold().monospacedDigit())
                    .foregroundStyle(.amberAccent)
            }

            // Clickable current-value pills so you can pick either existing side in 1 click!
            HStack(spacing: 6) {
                Text("Pick:")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                ForEach(audit.group.zoneHrefs, id: \.self) { zh in
                    auditPickPill(index: idx, zoneHref: zh)
                }
                Spacer()
            }

            // Or set any custom level directly with a slider / toggle
            if chosen.kind == .dimmed {
                HStack(spacing: 8) {
                    Slider(
                        value: Binding(
                            get: { Double(editableMismatches[idx].proposedTarget.level) },
                            set: { editableMismatches[idx].proposedTarget.level = Int($0.rounded()) }
                        ),
                        in: 0...100,
                        step: 1
                    )
                    .tint(.amberAccent)
                    .controlSize(.small)

                    Text("\(editableMismatches[idx].proposedTarget.level)%")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(.amberAccent)
                        .frame(width: 36, alignment: .trailing)
                }
            } else {
                Toggle("Set Both On", isOn: Binding(
                    get: { editableMismatches[idx].proposedTarget.switchedOn },
                    set: { editableMismatches[idx].proposedTarget.switchedOn = $0 }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
    }

    @ViewBuilder
    private func auditPickPill(index idx: Int, zoneHref zh: String) -> some View {
        let item = editableMismatches[idx]
        let chosen = item.proposedTarget
        let name = appState.zoneByHref[zh]?.name ?? zh
        let cur = item.currentByZone[zh] ?? "not set"

        if let t = item.currentTargetsByZone[zh] {
            let isSelected = (t.kind == .dimmed && chosen.level == t.level)
                || (t.kind == .switched && chosen.switchedOn == t.switchedOn)
            let fill: Color = isSelected ? Color.amberAccent.opacity(0.26) : Color.white.opacity(0.07)
            let stroke: Color = isSelected ? Color.amberAccent : Color.white.opacity(0.12)
            let fg: Color = isSelected ? Color.amberAccent : Color.secondary
            let weight: Font.Weight = isSelected ? .bold : .medium

            Button {
                editableMismatches[idx].proposedTarget = t
            } label: {
                Text("\(name): \(cur)")
                    .font(.caption2.weight(weight))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(fill, in: Capsule())
                    .overlay(Capsule().stroke(stroke, lineWidth: 1).allowsHitTesting(false))
                    .foregroundStyle(fg)
            }
            .buttonStyle(.plain)
        } else {
            Text("\(name): not set")
                .font(.caption2)
                .foregroundStyle(.orange.opacity(0.85))
        }
    }
}
