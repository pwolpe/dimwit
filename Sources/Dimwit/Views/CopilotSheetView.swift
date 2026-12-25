import SwiftUI

struct CopilotSheetView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    enum AssistantTab: String, CaseIterable, Identifiable {
        case audit = "Smart Audit"
        case copilot = "Gemini Copilot"

        var id: String { rawValue }
    }

    @State private var tab: AssistantTab = .audit
    @State private var findings: [AuditFinding] = []
    @State private var apiKeyDraft: String = ""
    @State private var hasSavedKey: Bool = false
    @State private var showKeyField: Bool = false
    @State private var promptDraft: String = ""
    @State private var messages: [CopilotChatMessage] = []
    @State private var isThinking: Bool = false
    @State private var copilotError: String? = nil

    private let starterPrompts = [
        "Find any programming mistakes or forgotten lights in Away / Home",
        "Suggest cleaner names for messy rooms and buttons (under 10 chars)",
        "Dim the living room and kitchen for a cozy dinner right now",
        "Check if any keypads or lights should be linked together"
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(.purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dimwit Assistant")
                        .font(.headline)
                    Text("Instant Apartment Audit & Gemini Lighting Copilot")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()

                Picker("Tab", selection: $tab) {
                    ForEach(AssistantTab.allCases) { t in
                        Text(t.rawValue).tag(t)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 240)

                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(16)

            Divider()

            switch tab {
            case .audit:
                auditTabView
            case .copilot:
                copilotTabView
            }
        }
        .frame(width: 680, height: 560)
        .onAppear {
            findings = ApartmentAuditor.run(on: appState)
            let existing = GeminiCopilotService.loadAPIKey()
            apiKeyDraft = existing
            hasSavedKey = !existing.isEmpty
            showKeyField = existing.isEmpty
        }
    }

    // MARK: - Tab 1: Instant Smart Audit (Zero API Key Needed!)

    private var auditTabView: some View {
        let dismissedCount = appState.userStore.dismissedAuditIds.count
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                let warnCount = findings.filter { $0.severity == .warning }.count
                let sugCount = findings.filter { $0.severity == .suggestion }.count

                Label("\(warnCount) Issue\(warnCount == 1 ? "" : "s")", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(warnCount > 0 ? Color.orange : Color.secondary)

                Label("\(sugCount) Link Suggestion\(sugCount == 1 ? "" : "s")", systemImage: "infinity")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(sugCount > 0 ? Color.cyan : Color.secondary)

                Spacer()

                if dismissedCount > 0 {
                    Button("Restore \(dismissedCount) Dismissed") {
                        appState.restoreDismissedAuditFindings()
                        findings = ApartmentAuditor.run(on: appState)
                    }
                    .buttonStyle(.plain)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                }

                Button {
                    appState.autoConnectFloorPlanRooms()
                } label: {
                    Label("Auto-Connect Rooms", systemImage: "map")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    findings = ApartmentAuditor.run(on: appState)
                } label: {
                    Label("Re-Scan", systemImage: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.03))

            Divider()

            if findings.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(.green)
                    Text("Home Looks Super Clean!")
                        .font(.headline)
                    Text("No mismatched linked lights, low-end trim violations, or obvious issues found.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if dismissedCount > 0 {
                        Button("Show \(dismissedCount) dismissed suggestion\(dismissedCount == 1 ? "" : "s")") {
                            appState.restoreDismissedAuditFindings()
                            findings = ApartmentAuditor.run(on: appState)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .padding(.top, 4)
                    }
                    Spacer()
                }
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(findings) { f in
                            HStack(alignment: .center, spacing: 10) {
                                Image(systemName: f.severity.icon)
                                    .foregroundStyle(f.severity.color)
                                    .font(.callout)
                                    .frame(width: 20)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.title)
                                        .font(.callout.weight(.semibold))
                                    Text(f.detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer(minLength: 8)

                                Button(f.actionLabel) {
                                    runAuditAction(f.action)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(f.severity.color)
                                .controlSize(.small)

                                Button {
                                    appState.dismissAuditFinding(f.id)
                                    findings = ApartmentAuditor.run(on: appState)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 22, height: 22)
                                        .background(Color.white.opacity(0.06), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .help("Dismiss this suggestion")
                            }
                            .padding(11)
                            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(f.severity.color.opacity(0.28), lineWidth: 1).allowsHitTesting(false))
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private func runAuditAction(_ action: AuditAction) {
        switch action {
        case .fixLinkedLight(let groupId):
            if let grp = appState.userStore.linkedLightGroups.first(where: { $0.id == groupId }) {
                appState.activeSheet = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
                    appState.openLinkedLightAudit(for: grp)
                }
            }
        case .addMissingOffLights(let btnHref, let slot, let missingHrefs):
            guard let btn = appState.buttonByHref[btnHref],
                  let pHref = appState.presetHref(for: btn, slot: slot) else { return }
            let existing = appState.assignmentsByPreset[pHref] ?? []
            var targets = existing.map { a in
                BehaviorTarget(
                    zoneHref: a.zoneHref,
                    kind: a.kind,
                    level: a.level ?? 0,
                    switchedOn: a.switchedOn ?? false,
                    fadeTime: a.fadeTime,
                    delayTime: a.delayTime
                )
            }
            for zh in missingHrefs {
                guard let z = appState.zoneByHref[zh] else { continue }
                targets.append(BehaviorTarget(
                    zoneHref: zh,
                    kind: z.isSwitched ? .switched : .dimmed,
                    level: 0,
                    switchedOn: false,
                    fadeTime: "2",
                    delayTime: "0"
                ))
            }
            Task {
                await appState.saveButtonTargetsInPlace(button: btn, slot: slot, targets: targets)
                findings = ApartmentAuditor.run(on: appState)
            }
        case .raiseToLowEndTrim(let presetHref, let zoneHref, let minLevel):
            let existing = appState.assignmentsByPreset[presetHref] ?? []
            var targets = existing.map { a in
                BehaviorTarget(
                    zoneHref: a.zoneHref,
                    kind: a.kind,
                    level: a.level ?? 0,
                    switchedOn: a.switchedOn ?? false,
                    fadeTime: a.fadeTime,
                    delayTime: a.delayTime
                )
            }
            for i in targets.indices where targets[i].zoneHref == zoneHref {
                targets[i].level = minLevel
            }
            Task {
                await appState.saveSensorPreset(presetHref: presetHref, label: "Low-End Trim", targets: targets)
                findings = ApartmentAuditor.run(on: appState)
            }

        case .linkKeypads(let kpA, let kpB):
            appState.activeSheet = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
                appState.requestMirrorLink(sourceHref: kpA, targetHref: kpB)
            }
        case .linkLights(let zA, let zB):
            appState.linkLights(sourceHref: zA, partnerHref: zB)
            findings = ApartmentAuditor.run(on: appState)
        case .inspectButton(let kpHref, let btnHref):
            dismiss()
            appState.selection = .keypad(kpHref)
            appState.selectedButtonHref = btnHref
            appState.selectedSlot = .primary
        }
    }

    // MARK: - Tab 2: Gemini Lighting Copilot

    private var copilotTabView: some View {
        VStack(spacing: 0) {
            // Compact API Key Bar (stored locally with 0600 permissions, zero Keychain popups!)
            HStack(spacing: 8) {
                Image(systemName: "key.fill")
                    .font(.caption)
                    .foregroundStyle(hasSavedKey ? Color.green : Color.amberAccent)

                if showKeyField {
                    SecureField("Paste Gemini API key (saved locally, 0600)…", text: $apiKeyDraft)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                    Button("Save Key") {
                        GeminiCopilotService.saveAPIKey(apiKeyDraft)
                        hasSavedKey = !apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        showKeyField = !hasSavedKey
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)
                    .controlSize(.small)
                } else {
                    Text("Gemini API key saved locally (~/Library/Application Support/Dimwit)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Change Key") {
                        showKeyField = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.03))

            Divider()

            // Chat History + Action Preview Cards
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if messages.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Ask Gemini to design scenes, fix buttons, dim rooms, or clean up names:")
                                .font(.callout)
                                .foregroundStyle(.secondary)

                            ForEach(starterPrompts, id: \.self) { sample in
                                Button {
                                    promptDraft = sample
                                    sendPrompt()
                                } label: {
                                    HStack {
                                        Image(systemName: "sparkles")
                                            .font(.caption)
                                            .foregroundStyle(.purple)
                                        Text(sample)
                                            .font(.caption)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: "arrow.up.right")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(9)
                                    .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                                }
                                .buttonStyle(.plain)
                                .disabled(!hasSavedKey || isThinking)
                            }
                        }
                        .padding(.top, 8)
                    } else {
                        ForEach(messages.indices, id: \.self) { idx in
                            chatBubble(index: idx)
                        }
                    }

                    if isThinking {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Thinking with your home's live lighting state…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                    }

                    if let err = copilotError {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .padding(8)
                            .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(16)
            }

            Divider()

            // Prompt input bar
            HStack(spacing: 8) {
                TextField("Ask anything about your lights, buttons, or scenes…", text: $promptDraft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { sendPrompt() }
                    .disabled(isThinking)

                Button {
                    sendPrompt()
                } label: {
                    Label("Ask", systemImage: "paperplane.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .disabled(isThinking || promptDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !hasSavedKey)
            }
            .padding(12)
        }
    }

    private func chatBubble(index idx: Int) -> some View {
        let msg = messages[idx]
        let bubbleBg: Color = msg.isUser ? Color.purple.opacity(0.20) : Color.white.opacity(0.05)

        return VStack(alignment: .leading, spacing: 8) {
            Text(msg.isUser ? "You" : "Gemini Copilot")
                .font(.caption2.bold())
                .foregroundStyle(msg.isUser ? Color.purple : Color.cyan)

            Text(msg.text)
                .font(.callout)
                .textSelection(.enabled)

            if !msg.actions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Proposed RA3 Changes (review before applying):")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.amberAccent)

                    ForEach(msg.actions) { act in
                        let checked = msg.selectedActionIds.contains(act.id)
                        HStack(spacing: 8) {
                            Button {
                                if checked {
                                    messages[idx].selectedActionIds.remove(act.id)
                                } else {
                                    messages[idx].selectedActionIds.insert(act.id)
                                }
                            } label: {
                                Image(systemName: checked ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(checked ? Color.amberAccent : Color.secondary)
                            }
                            .buttonStyle(.plain)
                            .disabled(msg.applied)

                            Text(act.summary)
                                .font(.caption)
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                        .padding(7)
                        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))
                    }

                    HStack {
                        Spacer()
                        if msg.applied {
                            Label("Applied to RA3 ✓", systemImage: "checkmark.circle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.green)
                        } else {
                            let count = msg.selectedActionIds.count
                            Button("Apply \(count) Change\(count == 1 ? "" : "s") to RA3") {
                                applyProposedActions(messageIndex: idx)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.amberAccent)
                            .controlSize(.small)
                            .disabled(count == 0 || appState.isSyncing)
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(9)
                .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(bubbleBg, in: RoundedRectangle(cornerRadius: 10))
    }

    private func sendPrompt() {
        let q = promptDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !isThinking else { return }
        promptDraft = ""
        copilotError = nil
        messages.append(CopilotChatMessage(isUser: true, text: q))
        isThinking = true

        let snapshot = GeminiCopilotService.buildSystemSnapshot(from: appState)
        let key = GeminiCopilotService.loadAPIKey()

        Task {
            do {
                let reply = try await GeminiCopilotService.ask(prompt: q, systemSnapshot: snapshot, apiKey: key)
                await MainActor.run {
                    var msg = CopilotChatMessage(isUser: false, text: reply.message, actions: reply.actions)
                    msg.selectedActionIds = Set(reply.actions.map(\.id))
                    messages.append(msg)
                    isThinking = false
                }
            } catch {
                await MainActor.run {
                    copilotError = error.localizedDescription
                    isThinking = false
                }
            }
        }
    }

    private func applyProposedActions(messageIndex idx: Int) {
        let msg = messages[idx]
        let chosen = msg.actions.filter { msg.selectedActionIds.contains($0.id) }
        messages[idx].applied = true

        Task {
            for act in chosen {
                await executeAction(act)
            }
            findings = ApartmentAuditor.run(on: appState)
        }
    }

    private func executeAction(_ act: CopilotProposedAction) async {
        switch act.type {
        case "set_live_lights":
            for l in act.lights ?? [] {
                appState.setLiveZoneLevel(l.zoneHref, level: l.level, immediate: true)
            }

        case "set_button_lights":
            guard let bHref = act.buttonHref, let btn = appState.buttonByHref[bHref] else { return }
            let targets = buildTargets(existingPresetHref: btn.primaryPresetHref, mode: act.mode, lights: act.lights ?? [])
            await appState.saveButtonTargetsInPlace(button: btn, slot: .primary, targets: targets)

        case "set_sensor_lights":
            guard let sHref = act.sensorHref, let sensor = appState.keypadByHref[sHref] else { return }
            let isUnocc = (act.trigger ?? "").lowercased().contains("unocc")
            guard let pHref = isUnocc ? sensor.unoccupiedPresetHref : sensor.occupiedPresetHref else { return }
            let targets = buildTargets(existingPresetHref: pHref, mode: act.mode, lights: act.lights ?? [])
            await appState.saveSensorPreset(presetHref: pHref, label: isUnocc ? "Room Empties" : "Motion Detected", targets: targets)

        case "rename_room":
            if let rId = act.roomId, let name = act.newName {
                await appState.renameRoom(id: rId, to: name)
            }

        case "rename_light":
            if let zHref = act.zoneHref, let name = act.newName {
                await appState.renameZone(zHref, to: name)
            }

        case "rename_button":
            if let bHref = act.buttonHref, let btn = appState.buttonByHref[bHref], let name = act.newName {
                await appState.updateButtonEngraving(button: btn, newText: name)
            }

        case "link_lights":
            if let a = act.hrefA, let b = act.hrefB {
                appState.linkLights(sourceHref: a, partnerHref: b)
            }

        case "link_keypads":
            if let a = act.hrefA, let b = act.hrefB {
                appState.requestMirrorLink(sourceHref: a, targetHref: b)
            }

        case "link_buttons":
            if let a = act.hrefA, let b = act.hrefB,
               let btnA = appState.buttonByHref[a], let btnB = appState.buttonByHref[b] {
                appState.requestDirectButtonToButtonLink(button: btnA, slot: .primary, peerButton: btnB)
            }

        default:
            break
        }
    }

    private func buildTargets(existingPresetHref: String?, mode: String?, lights: [CopilotLightSetting]) -> [BehaviorTarget] {
        var byZone: [String: BehaviorTarget] = [:]
        if (mode ?? "merge").lowercased() != "replace", let pHref = existingPresetHref {
            for a in appState.assignmentsByPreset[pHref] ?? [] {
                byZone[a.zoneHref] = BehaviorTarget(
                    zoneHref: a.zoneHref,
                    kind: a.kind,
                    level: a.level ?? 0,
                    switchedOn: a.switchedOn ?? false,
                    fadeTime: a.fadeTime,
                    delayTime: a.delayTime
                )
            }
        }
        for l in lights {
            guard let z = appState.zoneByHref[l.zoneHref] else { continue }
            byZone[l.zoneHref] = BehaviorTarget(
                zoneHref: l.zoneHref,
                kind: z.isSwitched ? .switched : .dimmed,
                level: max(0, min(100, l.level)),
                switchedOn: l.level > 0,
                fadeTime: "\(l.fadeSeconds ?? 2)",
                delayTime: "0"
            )
        }
        return Array(byZone.values)
    }
}
