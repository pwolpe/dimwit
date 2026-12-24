import Foundation

struct CopilotLightSetting: Codable, Hashable, Sendable {
    let zoneHref: String
    let level: Int              // 0..100 (for switched: 0=Off, >0=On)
    let fadeSeconds: Int?
}

struct CopilotProposedAction: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let type: String            // set_live_lights | set_button_lights | set_sensor_lights | rename_room | rename_light | rename_button | link_lights | link_keypads | link_buttons
    let summary: String
    let mode: String?           // "replace" or "merge" (for preset edits)
    let buttonHref: String?
    let sensorHref: String?
    let trigger: String?        // "occupied" or "unoccupied"
    let roomId: String?
    let zoneHref: String?
    let newName: String?
    let hrefA: String?
    let hrefB: String?
    let lights: [CopilotLightSetting]?

    enum CodingKeys: String, CodingKey {
        case id, type, summary, mode, buttonHref, sensorHref, trigger, roomId, zoneHref, newName, hrefA, hrefB, lights
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        type = try c.decode(String.self, forKey: .type)
        summary = try c.decode(String.self, forKey: .summary)
        mode = try c.decodeIfPresent(String.self, forKey: .mode)
        buttonHref = try c.decodeIfPresent(String.self, forKey: .buttonHref)
        sensorHref = try c.decodeIfPresent(String.self, forKey: .sensorHref)
        trigger = try c.decodeIfPresent(String.self, forKey: .trigger)
        roomId = try c.decodeIfPresent(String.self, forKey: .roomId)
        zoneHref = try c.decodeIfPresent(String.self, forKey: .zoneHref)
        newName = try c.decodeIfPresent(String.self, forKey: .newName)
        hrefA = try c.decodeIfPresent(String.self, forKey: .hrefA)
        hrefB = try c.decodeIfPresent(String.self, forKey: .hrefB)
        lights = try c.decodeIfPresent([CopilotLightSetting].self, forKey: .lights)
    }
}

struct CopilotReply: Codable, Sendable {
    let message: String
    let actions: [CopilotProposedAction]
}

struct CopilotChatMessage: Identifiable {
    let id = UUID()
    let isUser: Bool
    let text: String
    var actions: [CopilotProposedAction] = []
    var selectedActionIds: Set<String> = []
    var applied: Bool = false
}

enum GeminiCopilotError: LocalizedError {
    case missingAPIKey
    case httpError(Int, String)
    case invalidResponse(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Add your Gemini API key above to use the Copilot."
        case .httpError(let code, let msg):
            return "Gemini API error (\(code)): \(msg)"
        case .invalidResponse(let msg):
            return "Could not parse Gemini response: \(msg)"
        }
    }
}

/// Native Swift Gemini API client with secure local key storage (0600 file in Application Support, zero Keychain prompts).
enum GeminiCopilotService {
    private static var keyFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("Dimwit", isDirectory: true)
            .appendingPathComponent("gemini_api_key.txt")
    }

    static func loadAPIKey() -> String {
        if let raw = try? String(contentsOf: keyFileURL, encoding: .utf8) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        if let env = ProcessInfo.processInfo.environment["GEMINI_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            return env
        }
        return ""
    }

    static func saveAPIKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let dir = keyFileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if trimmed.isEmpty {
            try? FileManager.default.removeItem(at: keyFileURL)
            return
        }
        try? trimmed.write(to: keyFileURL, atomically: true, encoding: .utf8)
        // Lock permissions to owner-only (0600)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: keyFileURL.path)
    }

    /// Build a compact, token-efficient snapshot of the entire RA3 system + floor plan for Gemini.
    @MainActor
    static func buildSystemSnapshot(from appState: AppState) -> String {
        var lines: [String] = []
        lines.append("HOME: \(appState.projectName) (Home, RadioRA 3)")

        lines.append("\nROOMS:")
        for r in appState.allRooms {
            let fpNames = appState.linkedFloorPlanRooms(forRoom: r.id).map(\.name).joined(separator: ", ")
            let fpNote = fpNames.isEmpty ? "" : " [floorplan: \(fpNames)]"
            lines.append("- \(r.id) | \(r.name)\(fpNote)")
        }

        lines.append("\nLOADS (href | room | name | type | live% | hardwired dimmer | optional lowEndTrim):")
        for z in appState.zones {
            let lvl = appState.zoneLevels[z.href] ?? 0
            let grpNote = appState.linkedLightGroup(for: z.href).map { " [linked:\($0.name)]" } ?? ""
            let trimNote = appState.lowEndTrim(for: z.href).map { " [lowEndTrim:\($0)%]" } ?? ""
            let hw = appState.allWallControls.filter { $0.localZoneHrefs.contains(z.href) }
                .map { ctrl -> String in
                    let hid = appState.isHiddenControl(ctrl.href) ? " (hidden)" : ""
                    return "\(appState.roomName(for: ctrl)) · \(appState.displayName(for: ctrl))\(hid)"
                }
            let companions = appState.wiredCompanions(forZone: z.href).map {
                "\(appState.roomName(for: $0.anchor)) · \($0.slot.label) (3-way companion)"
            }
            let wiringDesc = (hw + companions).isEmpty ? "" : " [wired: \((hw + companions).joined(separator: " + "))]"
            lines.append("- \(z.href) | \(appState.roomName(for: z)) | \(z.name) | \(z.controlType) | \(lvl)%\(wiringDesc)\(trimNote)\(grpNote)")
        }

        lines.append("\nKEYPADS & BUTTONS:")
        for kp in appState.primaryKeypads {
            let mirrorNote = appState.mirrorGroup(for: kp.href).map { " [linkedKeypad:\($0.name)]" } ?? ""
            lines.append("* \(kp.href) | \(appState.roomName(for: kp)) | \(appState.displayName(for: kp)) (\(kp.deviceType))\(mirrorNote)")
            for btn in kp.programmedButtons {
                let assigns = btn.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
                let sample = assigns.prefix(12).map { a in
                    let zn = appState.zoneByHref[a.zoneHref]?.name ?? a.zoneHref
                    let rn = appState.zoneByHref[a.zoneHref].map { appState.roomName(for: $0) } ?? ""
                    return "\(rn):\(zn)=\(a.summaryValue)"
                }.joined(separator: ", ")
                let extra = assigns.count > 12 ? " +\(assigns.count - 12) more" : ""
                let behNote = appState.pointer(for: btn.href, slot: .primary)
                    .flatMap { appState.behaviorById[$0.behaviorId] }
                    .map { " [linkedButton:\($0.name)]" } ?? ""
                lines.append("  - \(btn.href) | #\(btn.buttonNumber) \"\(btn.engraving)\"\(behNote) (\(assigns.count) lights: \(sample)\(extra))")
            }
        }

        let sensors = appState.keypads.filter(\.isOccupancySensor)
        if !sensors.isEmpty {
            lines.append("\nMOTION SENSORS:")
            for s in sensors {
                let occ = s.occupiedPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
                let unocc = s.unoccupiedPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
                let occDesc = occ.map { "\(appState.zoneByHref[$0.zoneHref]?.name ?? $0.zoneHref)=\($0.summaryValue)" }.joined(separator: ", ")
                let unoccDesc = unocc.map { "\(appState.zoneByHref[$0.zoneHref]?.name ?? $0.zoneHref)=\($0.summaryValue)" }.joined(separator: ", ")
                lines.append("- \(s.href) | \(appState.roomName(for: s)) | \(appState.displayName(for: s)) | MotionDetected: [\(occDesc)] | RoomEmpties: [\(unoccDesc)]")
            }
        }

        return lines.joined(separator: "\n")
    }

    static func ask(prompt: String, systemSnapshot: String, apiKey: String) async throws -> CopilotReply {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw GeminiCopilotError.missingAPIKey }

        let instructions = """
        You are Dimwit Copilot, an expert Lutron RadioRA 3 lighting designer for your home.
        You have the exact live topology below. Always use the EXACT hrefs/IDs from the snapshot (never invent hrefs).
        Respect Lutron engraving limits: max 10 characters per line (7 if ALL CAPS) on seeTouch/Sunnata/Pico.
        Respect every load's [lowEndTrim:X%]: never set a dimmed load between 1% and X-1% (either 0% Off or >= X%).
        Never pulse or unnecessarily turn on bathroom exhaust fans unless explicitly asked.

        Respond ONLY as valid JSON matching this exact schema:
        {
          "message": "Short, friendly explanation of your recommendation or answer (2-5 sentences).",
          "actions": [
            {
              "id": "unique-id",
              "type": "set_live_lights | set_button_lights | set_sensor_lights | rename_room | rename_light | rename_button | link_lights | link_keypads | link_buttons",
              "summary": "Clear 1-line human summary of this action",
              "mode": "merge or replace (for set_button_lights / set_sensor_lights)",
              "buttonHref": "/button/...",
              "sensorHref": "/device/...",
              "trigger": "occupied or unoccupied (for set_sensor_lights)",
              "roomId": "/area/...",
              "zoneHref": "/zone/...",
              "newName": "New Name",
              "hrefA": "/zone/... or /device/... or /button/...",
              "hrefB": "/zone/... or /device/... or /button/...",
              "lights": [{"zoneHref": "/zone/...", "level": 40, "fadeSeconds": 2}]
            }
          ]
        }
        If the user is just asking a question and no changes are needed, return an empty "actions" array [].
        """

        let candidateModels = await discoverAvailableFlashModels(apiKey: key)
        var lastErr: Error = GeminiCopilotError.invalidResponse("No Gemini models available for this API key")

        for model in candidateModels {
            do {
                return try await callGemini(model: model, apiKey: key, instructions: instructions, snapshot: systemSnapshot, prompt: prompt)
            } catch let err as GeminiCopilotError {
                if case .httpError(let code, _) = err, (code == 404 || code == 400 || code == 503) {
                    lastErr = err
                    continue
                }
                throw err
            } catch {
                lastErr = error
            }
        }
        throw lastErr
    }

    /// Queries Gemini's live `/v1beta/models` endpoint to automatically choose the newest available Flash model
    /// so Dimwit never breaks when Google retires older model versions.
    static func discoverAvailableFlashModels(apiKey: String) async -> [String] {
        let fallbacks = [
            "gemini-3.8-flash",
            "gemini-3.5-flash",
            "gemini-3.0-flash",
            "gemini-2.5-flash",
            "gemini-flash-latest"
        ]
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models?key=\(apiKey)") else {
            return fallbacks
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = json["models"] as? [[String: Any]] else {
            return fallbacks
        }

        // Collect all models supporting generateContent
        var eligible: [String] = []
        for m in models {
            guard let fullName = m["name"] as? String else { continue }
            let methods = m["supportedGenerationMethods"] as? [String] ?? []
            guard methods.contains("generateContent") else { continue }
            let shortName = fullName.replacingOccurrences(of: "models/", with: "")
            guard shortName.hasPrefix("gemini-") else { continue }
            // Skip image/tts/embedding/vision-only/transcribe/omni/computer-use specialties
            let lower = shortName.lowercased()
            if lower.contains("embedding") || lower.contains("tts") || lower.contains("image")
                || lower.contains("audio") || lower.contains("robotics") || lower.contains("transcribe")
                || lower.contains("computer-use") || lower.contains("omni") {
                continue
            }
            eligible.append(shortName)
        }

        // Rank: stable flash models with highest version first, then preview flash, then pro
        func score(_ name: String) -> (Int, Double, Int) {
            let lower = name.lowercased()
            let isFlash = lower.contains("flash") && !lower.contains("lite") ? 3 : (lower.contains("flash") ? 2 : 1)
            let isStable = (!lower.contains("exp") && !lower.contains("preview")) ? 2 : 1
            // Extract numeric version e.g. 3.8, 2.5
            let parts = lower.split(separator: "-")
            let ver = parts.compactMap { Double($0) }.first ?? 0.0
            return (isFlash, ver, isStable)
        }

        let sorted = eligible.sorted { a, b in
            let sa = score(a), sb = score(b)
            if sa.0 != sb.0 { return sa.0 > sb.0 }
            if sa.1 != sb.1 { return sa.1 > sb.1 }
            return sa.2 > sb.2
        }

        var result = Array(sorted.prefix(4))
        for fb in fallbacks where !result.contains(fb) {
            result.append(fb)
        }
        return result
    }

    private static func callGemini(
        model: String,
        apiKey: String,
        instructions: String,
        snapshot: String,
        prompt: String
    ) async throws -> CopilotReply {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(apiKey)") else {
            throw GeminiCopilotError.invalidResponse("Invalid URL")
        }

        let reqBody: [String: Any] = [
            "systemInstruction": [
                "parts": [["text": instructions]]
            ],
            "contents": [
                [
                    "role": "user",
                    "parts": [
                        ["text": "CURRENT SYSTEM STATE:\n\(snapshot)\n\nUSER REQUEST:\n\(prompt)"]
                    ]
                ]
            ],
            "generationConfig": [
                "responseMimeType": "application/json",
                "temperature": 0.25
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 45
        request.httpBody = try JSONSerialization.data(withJSONObject: reqBody)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GeminiCopilotError.invalidResponse("No HTTP response")
        }
        guard (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw GeminiCopilotError.httpError(http.statusCode, String(errText.prefix(240)))
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let rawText = parts.first?["text"] as? String else {
            throw GeminiCopilotError.invalidResponse("Unexpected Gemini payload")
        }

        // Clean optional markdown fences if any
        let cleaned = rawText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let replyData = cleaned.data(using: .utf8) else {
            throw GeminiCopilotError.invalidResponse("Invalid UTF-8")
        }
        return try JSONDecoder().decode(CopilotReply.self, from: replyData)
    }

    /// Generates crisp, ultra-short (<= 14 words) plain-English summaries for keypad scenes in one batched Gemini Flash call.
    static func summarizeScenes(
        items: [(fingerprint: String, label: String, roomBreakdown: String)],
        apiKey: String
    ) async throws -> [String: String] {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw GeminiCopilotError.missingAPIKey }
        guard !items.isEmpty else { return [:] }

        let instructions = """
        You summarize Lutron RadioRA 3 keypad scenes for a homeowner so they can immediately understand each button at a glance.
        For each scene ID, write ONE crisp, natural sentence (maximum 14 words) describing the mood and which rooms are affected or left untouched.
        Avoid jargon like "zone" or "preset". Mention notable details (e.g. "leaves bedrooms untouched", "dims hallways to 15%", "turns off entire home").
        Return ONLY valid JSON: {"summaries": {"<fingerprint>": "<1-line summary>"}}.
        """

        let payloadLines = items.map { item in
            "ID: \(item.fingerprint)\nLabel: \(item.label)\nTargets: \(item.roomBreakdown)"
        }.joined(separator: "\n---\n")

        let candidateModels = await discoverAvailableFlashModels(apiKey: key)
        var lastErr: Error = GeminiCopilotError.invalidResponse("No Gemini models available")

        for model in candidateModels {
            guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(key)") else {
                continue
            }
            let reqBody: [String: Any] = [
                "systemInstruction": ["parts": [["text": instructions]]],
                "contents": [["role": "user", "parts": [["text": payloadLines]]]],
                "generationConfig": [
                    "responseMimeType": "application/json",
                    "temperature": 0.2
                ]
            ]
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 35
            request.httpBody = try JSONSerialization.data(withJSONObject: reqBody)

            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse else { continue }
                guard (200...299).contains(http.statusCode) else {
                    let errText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
                    lastErr = GeminiCopilotError.httpError(http.statusCode, String(errText.prefix(200)))
                    if http.statusCode == 404 || http.statusCode == 400 || http.statusCode == 503 { continue }
                    throw lastErr
                }
                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let candidates = json["candidates"] as? [[String: Any]],
                      let content = candidates.first?["content"] as? [String: Any],
                      let parts = content["parts"] as? [[String: Any]],
                      let rawText = parts.first?["text"] as? String else {
                    continue
                }
                let cleaned = rawText
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: "```json", with: "")
                    .replacingOccurrences(of: "```", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard let outData = cleaned.data(using: .utf8),
                      let parsed = try JSONSerialization.jsonObject(with: outData) as? [String: Any],
                      let map = parsed["summaries"] as? [String: String] else {
                    continue
                }
                return map
            } catch {
                lastErr = error
            }
        }
        throw lastErr
    }
}
