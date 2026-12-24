import SwiftUI

/// Side-by-side safety diff sheet when mirroring two identical keypads together.
struct MirrorLinkConfirmSheet: View {
    @Environment(AppState.self) private var appState
    let pending: PendingMirrorLink

    @State private var groupName: String

    init(pending: PendingMirrorLink) {
        self.pending = pending
        self._groupName = State(initialValue: pending.suggestedName)
    }

    var body: some View {
        let kpA = appState.keypadByHref[pending.keypadAHref]
        let kpB = appState.keypadByHref[pending.keypadBHref]
        let nameA = kpA.map { "\(appState.roomName(for: $0)) · \(appState.displayName(for: $0))" } ?? pending.keypadAHref
        let nameB = kpB.map { "\(appState.roomName(for: $0)) · \(appState.displayName(for: $0))" } ?? pending.keypadBHref

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "infinity.circle.fill")
                    .font(.title)
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Link Keypads Together")
                        .font(.headline)
                    Text("Linked keypads stay 100% identical — labels, lights, fade times, and button links.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // Side-by-side cards
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("KEYPAD A")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.cyan)
                    Text(nameA)
                        .font(.callout.weight(.semibold))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.cyan.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.cyan.opacity(0.35), lineWidth: 1))

                Image(systemName: "arrow.left.arrow.right")
                    .foregroundStyle(.cyan)

                VStack(alignment: .leading, spacing: 3) {
                    Text("KEYPAD B")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.purple)
                    Text(nameB)
                        .font(.callout.weight(.semibold))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.purple.opacity(0.35), lineWidth: 1))
            }

            // Differences preview
            if pending.diffs.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("All buttons already match! Locking them together won't overwrite any settings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Differences Found (\(pending.diffs.count) button\(pending.diffs.count == 1 ? "" : "s"))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(pending.diffs) { d in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Button #\(d.buttonNumber)")
                                            .font(.caption.bold())
                                        if d.engravingDiffers {
                                            Text("Label: \"\(d.labelA)\" vs \"\(d.labelB)\"")
                                                .font(.caption2)
                                                .foregroundStyle(.orange)
                                        }
                                    }
                                    ForEach(d.zoneDiffs.prefix(5), id: \.self) { zd in
                                        let zName = appState.zoneByHref[zd.zoneHref]?.displayName ?? zd.zoneHref
                                        HStack {
                                            Text(zName)
                                                .font(.caption2)
                                                .lineLimit(1)
                                            Spacer()
                                            Text("A: \(zd.expected ?? "—")")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.cyan)
                                            Text("vs")
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                            Text("B: \(zd.actual ?? "—")")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.purple)
                                        }
                                    }
                                    if d.zoneDiffs.count > 5 {
                                        Text("+ \(d.zoneDiffs.count - 5) more light differences")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .padding(8)
                                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                            }
                        }
                    }
                    .frame(maxHeight: 220)
                }
            }

            Divider()

            HStack(spacing: 8) {
                Button("Cancel") {
                    appState.pendingMirrorLink = nil
                }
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
                    Button("Keep Keypad B → Copy to A") {
                        Task {
                            await appState.confirmMirrorLink(
                                masterHref: pending.keypadBHref,
                                followerHref: pending.keypadAHref,
                                existingGroupId: pending.existingGroupId,
                                groupName: groupName
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)

                    Button("Keep Keypad A → Copy to B") {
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
                }
            }
        }
        .padding(20)
        .frame(width: 560)
    }
}

/// Side-by-side safety diff sheet when linking two buttons together so they always stay in sync.
struct ButtonLinkConfirmSheet: View {
    @Environment(AppState.self) private var appState
    let pending: PendingButtonLink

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
                    Text("Link Buttons Together")
                        .font(.headline)
                    Text("Once linked, editing either button updates both on your RA3 processor automatically.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("THIS BUTTON")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.amberAccent)
                    Text(btnTitle)
                        .font(.callout.weight(.semibold))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(9)
                .background(Color.amberAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                Image(systemName: "infinity")
                    .foregroundStyle(.purple)

                VStack(alignment: .leading, spacing: 2) {
                    Text("LINKED BUTTON")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.purple)
                    Text(targetTitle)
                        .font(.callout.weight(.semibold))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(9)
                .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }

            if pending.diffs.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Both buttons already control the exact same lights!")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Light Differences (\(pending.diffs.count))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)

                    ScrollView {
                        VStack(spacing: 5) {
                            ForEach(pending.diffs, id: \.self) { d in
                                let zName = appState.zoneByHref[d.zoneHref]?.displayName ?? d.zoneHref
                                HStack {
                                    Text(zName)
                                        .font(.caption)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("This: \(d.actual ?? "—")")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.amberAccent)
                                    Text("vs")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                    Text("Other: \(d.expected ?? "—")")
                                        .font(.caption.bold().monospacedDigit())
                                        .foregroundStyle(.purple)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                    .frame(maxHeight: 200)
                }
            }

            Divider()

            HStack(spacing: 8) {
                Button("Cancel") {
                    appState.pendingButtonLink = nil
                }
                Spacer()
                if pending.diffs.isEmpty {
                    Button("Link Together") {
                        Task {
                            await appState.confirmButtonLink(
                                pending: pending,
                                keepCurrentButtonLights: true,
                                sceneName: pending.suggestedSceneName
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("Keep This Button's Lights") {
                        Task {
                            await appState.confirmButtonLink(
                                pending: pending,
                                keepCurrentButtonLights: true,
                                sceneName: pending.suggestedSceneName
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.amberAccent)

                    Button("Keep Other Button's Lights") {
                        Task {
                            await appState.confirmButtonLink(
                                pending: pending,
                                keepCurrentButtonLights: false,
                                sceneName: pending.suggestedSceneName
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 540)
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
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08), lineWidth: 1))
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
                    .overlay(Capsule().stroke(stroke, lineWidth: 1))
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
