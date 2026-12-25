import AppKit
import Foundation

/// Generates a clean, 1-page-optimized, spatially ordered US Letter HTML lighting cheat sheet
/// directly from live RadioRA 3 keypads, Linked Keypads, Shared Behaviors, and floor plan layout.
@MainActor
enum CheatSheetExporter {

    @discardableResult
    static func exportAndOpen(from appState: AppState) -> URL? {
        let html = renderHTML(from: appState)
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("Dimwit", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let outURL = dir.appendingPathComponent("Lighting_Cheat_Sheet.html")
        do {
            try html.write(to: outURL, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(outURL)
            return outURL
        } catch {
            return nil
        }
    }

    // MARK: - Internal Data Structures

    private struct ButtonRow {
        let displayIndex: Int
        let name: String
        let isToggle: Bool
        let description: String
        let syncTag: String?
    }

    private struct CompanionNote {
        let title: String
        let summary: String
    }

    private struct CardItem {
        let roomId: String
        let roomName: String
        let title: String
        let badge: String
        let isLinked: Bool
        let hasDimmerRocker: Bool
        let location: String
        let rows: [ButtonRow]
        let maxRoomsReached: Int
        let spatialX: Double
        let spatialY: Double
        var isWide: Bool
        var companions: [CompanionNote]
        var sensorNote: String?
    }

    // MARK: - Main Renderer

    static func renderHTML(from appState: AppState) -> String {
        var allCards: [CardItem] = []
        var consumedHrefs = Set<String>()

        // 1. Linked Mirror Groups (combined into a single card)
        for mg in appState.userStore.mirrorGroups {
            let members = mg.keypadHrefs.compactMap { appState.keypadByHref[$0] }
            guard let lead = members.first else { continue }
            for m in members { consumedHrefs.insert(m.href) }

            let (rows, hasDimmer, maxReach) = buildButtonRows(for: lead, appState: appState)
            guard !rows.isEmpty else { continue }

            let uniqueRooms = orderedUnique(members.map { appState.roomName(for: $0) })
            let loc: String
            if uniqueRooms.count == 1 {
                let names = members.map { appState.displayName(for: $0) }.joined(separator: " & ")
                loc = "\(uniqueRooms[0]) — \(names)"
            } else {
                loc = members.map { "\(appState.roomName(for: $0)) (\(appState.displayName(for: $0)))" }
                    .joined(separator: " & ")
            }

            let pt = averageSpatialPoint(for: members, appState: appState)
            let cleanTitle = cleanMirrorGroupTitle(mg.name, members: members, appState: appState)
            let rId = appState.roomId(for: lead)
            let rName = uniqueRooms.count == 1 ? uniqueRooms[0] : cleanTitle

            allCards.append(CardItem(
                roomId: rId,
                roomName: rName,
                title: cleanTitle,
                badge: "∞ Linked Twins",
                isLinked: true,
                hasDimmerRocker: hasDimmer,
                location: loc,
                rows: rows,
                maxRoomsReached: maxReach,
                spatialX: pt.x,
                spatialY: pt.y,
                isWide: false,
                companions: [],
                sensorNote: nil
            ))
        }

        // 2. Standalone Keypads & Picos
        for kp in appState.primaryKeypads where !consumedHrefs.contains(kp.href) {
            let (rows, hasDimmer, maxReach) = buildButtonRows(for: kp, appState: appState)
            guard !rows.isEmpty else { continue }

            let rId = appState.roomId(for: kp)
            let rName = appState.roomName(for: kp)
            let dName = appState.displayName(for: kp)
            let title: String
            if dName.caseInsensitiveCompare(rName) == .orderedSame
                || dName.lowercased().hasPrefix(rName.lowercased()) {
                title = dName
            } else {
                title = "\(rName) · \(dName)"
            }

            let rawNote = appState.media(for: kp.href).locationNote
            let loc = conciseLocation(rawNote, roomName: rName)
            let pt = spatialPoint(for: kp, appState: appState)

            allCards.append(CardItem(
                roomId: rId,
                roomName: rName,
                title: title,
                badge: kp.hardwareShortLabel,
                isLinked: false,
                hasDimmerRocker: hasDimmer,
                location: loc,
                rows: rows,
                maxRoomsReached: maxReach,
                spatialX: pt.x,
                spatialY: pt.y,
                isWide: false,
                companions: [],
                sensorNote: nil
            ))
        }

        // 3. Classify into 3 intuitive architectural tiers
        var mainCards: [CardItem] = []
        var roomCards: [CardItem] = []
        var bathCards: [CardItem] = []

        for card in allCards {
            if isBathroomRoom(card.roomName) {
                bathCards.append(card)
            } else if isEntryOrTransition(card) || isMainLivingMultiRoom(card) {
                mainCards.append(card)
            } else {
                roomCards.append(card)
            }
        }

        // 4. Fold small companion Picos (<=2 buttons or tabletop/bedside secondary Pico when room already has a wall keypad)
        // into their parent room card so rooms stay visually unified and print cleanly on 1 page.
        roomCards = foldSameRoomCompanions(roomCards)

        // 5. Attach occupancy sensors directly onto their room's card (and collect any leftover sensors)
        var standaloneSensors: [(room: String, summary: String)] = []
        for sensor in appState.keypads where sensor.isOccupancySensor {
            let sRoomId = appState.roomId(for: sensor)
            let sRoomName = appState.roomName(for: sensor)
            let note = sensorDescription(for: sensor, appState: appState)

            if let idx = bathCards.firstIndex(where: { $0.roomId == sRoomId }) {
                bathCards[idx].sensorNote = note
            } else if let idx = roomCards.firstIndex(where: { $0.roomId == sRoomId }) {
                roomCards[idx].sensorNote = note
            } else if let idx = mainCards.firstIndex(where: { $0.roomId == sRoomId }) {
                mainCards[idx].sensorNote = note
            } else {
                standaloneSensors.append((sRoomName, note))
            }
        }

        // 6. Spatial & Walkthrough Ordering within each tier
        // Tier 1 (Entry & Main Space):
        //   - Entry / Foyer first, then Vestibule / Hallway transitions (paired side-by-side)
        //   - Main Living Room multi-button keypad as full-width hero card
        var entryTransitions = mainCards.filter { !isMainLivingMultiRoom($0) }
        var mainHeroes = mainCards.filter { isMainLivingMultiRoom($0) }
        entryTransitions.sort { a, b in
            let aEntry = isArrivalEntry(a) ? 0 : 1
            let bEntry = isArrivalEntry(b) ? 0 : 1
            if aEntry != bEntry { return aEntry < bEntry }
            return a.spatialX < b.spatialX
        }
        mainHeroes.sort { a, b in
            if a.rows.count != b.rows.count { return a.rows.count > b.rows.count }
            return a.maxRoomsReached > b.maxRoomsReached
        }
        for i in mainHeroes.indices {
            mainHeroes[i].isWide = mainHeroes[i].rows.count >= 5
        }
        let orderedMain = entryTransitions + mainHeroes

        // Tier 2 (Bedrooms & Office):
        //   - Primary/Master Suite first, then walk left-to-right (west -> east) across floor plan.
        //   - Within the same room, wall keypad first, bedside keypad second.
        let roomOrder = computeRoomWalkthroughOrder(roomCards)
        roomCards.sort { a, b in
            let ra = roomOrder[a.roomId] ?? 999
            let rb = roomOrder[b.roomId] ?? 999
            if ra != rb { return ra < rb }
            let aBed = a.title.lowercased().contains("bedside") ? 1 : 0
            let bBed = b.title.lowercased().contains("bedside") ? 1 : 0
            if aBed != bBed { return aBed < bBed }
            return a.rows.count > b.rows.count
        }

        // Tier 3 (Bathrooms):
        //   - Walk left-to-right (west -> east), then south -> north along the floor plan.
        bathCards.sort { a, b in
            if abs(a.spatialX - b.spatialX) > 4.0 { return a.spatialX < b.spatialX }
            return a.spatialY < b.spatialY
        }

        // 7. Render HTML Sections
        var sectionsHTML = ""

        if !orderedMain.isEmpty {
            let mainHTML = orderedMain.map { renderCard($0, compact: false) }.joined(separator: "\n")
            sectionsHTML += """
            <div class="section-label">Entry &amp; Main Living Space</div>
            <div class="grid">
              \(mainHTML)
            </div>
            """
        }

        if !roomCards.isEmpty {
            let roomHTML = roomCards.map { renderCard($0, compact: false) }.joined(separator: "\n")
            sectionsHTML += """
            <div class="section-label">Bedrooms &amp; Rooms</div>
            <div class="grid">
              \(roomHTML)
            </div>
            """
        }

        if !bathCards.isEmpty {
            let cols = min(3, max(1, bathCards.count))
            let bathHTML = bathCards.map { renderCard($0, compact: true) }.joined(separator: "\n")
            sectionsHTML += """
            <div class="section-label">Bathrooms</div>
            <div class="bath-grid" style="grid-template-columns: repeat(\(cols), 1fr);">
              \(bathHTML)
            </div>
            """
        }

        if !standaloneSensors.isEmpty {
            let items = standaloneSensors.map {
                "<li><b>\(escapeHTML($0.room))</b>: \(escapeHTML($0.summary))</li>"
            }.joined(separator: "\n")
            sectionsHTML += """
            <div class="section-label">Automatic Sensors</div>
            <div class="card">
              <ul class="sensor-list">\(items)</ul>
            </div>
            """
        }

        let title = escapeHTML(appState.projectName.isEmpty ? "Home" : appState.projectName)
        let dateStr = DateFormatter.localizedString(from: Date(), dateStyle: .medium, timeStyle: .none)

        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>\(title) &mdash; Lighting Cheat Sheet</title>
        <style>
          @page { size: letter portrait; margin: 0.30in 0.36in; }
          * { box-sizing: border-box; margin: 0; padding: 0; }
          body {
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", Arial, sans-serif;
            color: #18181b; background: #f4f4f5; line-height: 1.32;
            -webkit-print-color-adjust: exact; print-color-adjust: exact;
          }
          .sheet {
            max-width: 8.5in; margin: 18px auto; background: #fff;
            padding: 0.34in 0.40in; border-radius: 12px;
            box-shadow: 0 8px 30px rgba(0,0,0,0.08);
          }
          @media print {
            body { background: #fff; }
            .sheet { max-width: none; margin: 0; padding: 0; border-radius: 0; box-shadow: none; }
            .no-print { display: none !important; }
            .card { break-inside: avoid; page-break-inside: avoid; }
          }
          .header {
            display: flex; justify-content: space-between; align-items: flex-end;
            border-bottom: 1.8px solid #18181b; padding-bottom: 6px; margin-bottom: 9px;
          }
          .header h1 { font-size: 16.5px; font-weight: 700; letter-spacing: -0.35px; color: #09090b; }
          .header .subtitle { font-size: 9.2px; color: #52525b; margin-top: 1px; display: flex; gap: 8px; align-items: center; flex-wrap: wrap; }
          .legend-pill {
            font-size: 8.2px; font-weight: 600; padding: 0.5px 5px; border-radius: 4px;
            background: #f4f4f5; color: #52525b; border: 1px solid #e4e4e7;
          }
          .legend-pill.sync { background: #eef2ff; color: #4338ca; border-color: #c7d2fe; }
          .legend-pill.toggle { background: #fff7ed; color: #c2410c; border-color: #fed7aa; }
          .print-btn {
            background: #18181b; color: #fff; border: none; border-radius: 6px;
            padding: 6px 12px; font-size: 11px; font-weight: 600; cursor: pointer;
          }
          .print-btn:hover { background: #3f3f46; }
          .section-label {
            font-size: 8.3px; font-weight: 700; text-transform: uppercase;
            letter-spacing: 0.75px; color: #b45309;
            margin: 9px 0 4px; padding-left: 1px;
          }
          .section-label:first-of-type { margin-top: 2px; }
          .grid { display: grid; grid-template-columns: 1fr 1fr; gap: 7px; }
          .bath-grid { display: grid; gap: 7px; }
          .card {
            border: 1px solid #e4e4e7; border-radius: 7px; padding: 6.5px 9px;
            background: #fff; display: flex; flex-direction: column;
          }
          .card.wide { grid-column: span 2; }
          .card-head {
            display: flex; justify-content: space-between; align-items: center;
            gap: 6px; margin-bottom: 1.5px;
          }
          .card-title { font-size: 10.8px; font-weight: 700; color: #09090b; letter-spacing: -0.15px; }
          .badges { display: flex; gap: 4px; align-items: center; flex-shrink: 0; }
          .badge {
            font-size: 7.8px; font-weight: 600; padding: 1px 5.5px;
            border-radius: 999px; white-space: nowrap;
          }
          .badge-link { background: #ecfeff; color: #0e7490; border: 1px solid #a5f3fc; }
          .badge-local { background: #f4f4f5; color: #52525b; border: 1px solid #d4d4d8; }
          .badge-auto { background: #ecfdf5; color: #047857; border: 1px solid #a7f3d0; }
          .location { font-size: 8.5px; color: #71717a; margin-bottom: 4px; line-height: 1.25; }
          table.buttons { width: 100%; border-collapse: collapse; }
          table.buttons tr { border-top: 1px solid #f4f4f5; }
          table.buttons tr:first-child { border-top: none; }
          table.buttons td { padding: 2.3px 0; vertical-align: baseline; font-size: 9.1px; line-height: 1.28; }
          .btn-num {
            width: 14px; font-size: 8.2px; font-weight: 700; color: #a1a1aa;
            font-variant-numeric: tabular-nums;
          }
          .btn-name {
            width: 82px; font-weight: 700; color: #18181b; padding-right: 6px !important;
            white-space: nowrap;
          }
          .card.compact .btn-name { width: 62px; }
          .btn-desc { color: #3f3f46; }
          .toggle-tag {
            display: inline-block; font-size: 7.5px; font-weight: 700; color: #c2410c;
            background: #fff7ed; border: 1px solid #fed7aa; border-radius: 3px;
            padding: 0 3px; margin-left: 3px; vertical-align: middle;
          }
          .sync-tag {
            display: inline-block; font-size: 7.8px; font-weight: 600; color: #4338ca;
            background: #eef2ff; border-radius: 3.5px; padding: 0.5px 4px;
            margin-left: 4px; vertical-align: middle; white-space: nowrap;
          }
          .companion-box {
            margin-top: 5px; padding-top: 4px; border-top: 1px dashed #e4e4e7;
            font-size: 8.5px; color: #52525b; line-height: 1.28;
          }
          .companion-box b { color: #18181b; }
          .sensor-banner {
            margin-top: 4px; padding: 3.5px 6px; border-radius: 5px;
            background: #ecfdf5; border: 1px solid #d1fae5;
            font-size: 8.3px; color: #065f46; line-height: 1.25;
          }
          .sensor-list { margin-left: 14px; font-size: 9px; color: #3f3f46; }
          .footer {
            margin-top: 9px; padding-top: 5px; border-top: 1px solid #e4e4e7;
            display: flex; justify-content: space-between; font-size: 8.2px; color: #a1a1aa;
          }
        </style>
        </head>
        <body>
        <div class="sheet">
          <div class="header">
            <div>
              <h1>\(title) &mdash; Lighting Cheat Sheet</h1>
              <div class="subtitle">
                <span>Live RadioRA 3 Guide &middot; \(dateStr)</span>
                <span class="legend-pill sync">&infin; Synced Button</span>
                <span class="legend-pill toggle">&#8644; Toggle On/Off</span>
                <span class="legend-pill">&#9650;&#9660; Dimmer Rocker</span>
              </div>
            </div>
            <button class="print-btn no-print" onclick="window.print()">Print / Save PDF</button>
          </div>
          \(sectionsHTML)
          <div class="footer">
            <span>RadioRA 3 &middot; Generated by Dimwit</span>
            <span>\(appState.primaryKeypads.count) keypads &middot; \(appState.displayZones.count) zones</span>
          </div>
        </div>
        </body>
        </html>
        """
    }

    // MARK: - Card Rendering

    private static func renderCard(_ card: CardItem, compact: Bool) -> String {
        let rowsHTML = card.rows.map { row -> String in
            let toggleTag = row.isToggle ? "<span class=\"toggle-tag\" title=\"Press again to turn off\">&#8644;</span>" : ""
            let syncTag = row.syncTag.map { "<span class=\"sync-tag\">\(escapeHTML($0))</span>" } ?? ""
            return """
            <tr>
              <td class="btn-num">\(row.displayIndex)</td>
              <td class="btn-name">\(escapeHTML(row.name))\(toggleTag)</td>
              <td class="btn-desc">\(escapeHTML(row.description))\(syncTag)</td>
            </tr>
            """
        }.joined(separator: "\n")

        var badgesHTML = ""
        if card.sensorNote != nil {
            badgesHTML += "<span class=\"badge badge-auto\">Auto Motion</span>"
        }
        if card.hasDimmerRocker {
            badgesHTML += "<span class=\"badge badge-local\">&#9650;&#9660; Dim</span>"
        }
        badgesHTML += "<span class=\"badge \(card.isLinked ? "badge-link" : "badge-local")\">\(escapeHTML(card.badge))</span>"

        let locationHTML = card.location.isEmpty ? "" : "<div class=\"location\">\(escapeHTML(card.location))</div>"

        let companionsHTML = card.companions.map { c in
            "<div class=\"companion-box\"><b>\(escapeHTML(c.title)):</b> \(escapeHTML(c.summary))</div>"
        }.joined(separator: "\n")

        let sensorHTML = card.sensorNote.map { note in
            "<div class=\"sensor-banner\"><b>Motion Sensor:</b> \(escapeHTML(note))</div>"
        } ?? ""

        let classes = [
            "card",
            card.isWide ? "wide" : nil,
            compact ? "compact" : nil
        ].compactMap { $0 }.joined(separator: " ")

        return """
        <div class="\(classes)">
          <div class="card-head">
            <div class="card-title">\(escapeHTML(card.title))</div>
            <div class="badges">\(badgesHTML)</div>
          </div>
          \(locationHTML)
          <table class="buttons">\(rowsHTML)</table>
          \(companionsHTML)
          \(sensorHTML)
        </div>
        """
    }

    // MARK: - Button Rows & Plain-English Scene Summaries

    private static func buildButtonRows(
        for keypad: LutronKeypadDevice,
        appState: AppState
    ) -> (rows: [ButtonRow], hasDimmer: Bool, maxReach: Int) {
        var rows: [ButtonRow] = []
        var hasDimmer = false
        var maxReach = 0

        let sorted = keypad.programmedButtons.sorted { $0.buttonNumber < $1.buttonNumber }
        for btn in sorted {
            let model = btn.programmingModelType ?? ""
            if model == "SingleSceneRaiseProgrammingModel" || model == "SingleSceneLowerProgrammingModel" {
                hasDimmer = true
                continue
            }
            let assigns = btn.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
            let rooms = Set(assigns.compactMap { appState.zoneByHref[$0.zoneHref] }.map { appState.roomId(for: $0) })
            maxReach = max(maxReach, rooms.count)

            let desc = humanSceneDescription(
                for: assigns,
                keypadRoomId: appState.roomId(for: keypad),
                isToggle: btn.isToggle,
                appState: appState
            )
            let syncTag = appState.pointer(for: btn.href, slot: .primary).flatMap { ptr -> String? in
                guard let beh = appState.behaviorById[ptr.behaviorId] else { return nil }
                let suffix = ptr.hasOverrides ? " +\(ptr.overrideCount)" : ""
                return "∞ \(beh.name)\(suffix)"
            }
            rows.append(ButtonRow(
                displayIndex: rows.count + 1,
                name: btn.displayLabel,
                isToggle: btn.isToggle,
                description: desc,
                syncTag: syncTag
            ))
        }

        // Also detect dedicated raise/lower buttons on seeTouch / Sunnata keypads (buttons 18/19)
        if !hasDimmer && keypad.buttons.contains(where: { $0.buttonNumber == 18 || $0.buttonNumber == 19 }) {
            let lowerType = keypad.deviceType.lowercased()
            if lowerType.contains("sunnata") { hasDimmer = true }
        }

        return (rows, hasDimmer, maxReach)
    }

    private static func isAssignmentOn(_ a: PresetAssignment) -> Bool {
        a.kind == .dimmed ? (a.level ?? 0) > 0 : (a.switchedOn ?? false)
    }

    private static func humanSceneDescription(
        for assignments: [PresetAssignment],
        keypadRoomId: String,
        isToggle: Bool,
        appState: AppState
    ) -> String {
        guard !assignments.isEmpty else { return "Unassigned." }

        // Separate lights from non-light utilities (exhaust fans, sound machines, etc.)
        var lightPairs: [(PresetAssignment, LutronZone)] = []
        var utilityPairs: [(PresetAssignment, LutronZone)] = []
        for a in assignments {
            guard let z = appState.zoneByHref[a.zoneHref] else { continue }
            if appState.isFanOrUnsafeToPulse(z) {
                utilityPairs.append((a, z))
            } else {
                lightPairs.append((a, z))
            }
        }

        // 1. Single-load control (e.g., Sound Machine, Vestibule Recessed)
        if assignments.count == 1, let a = assignments.first, let z = appState.zoneByHref[a.zoneHref] {
            if a.kind == .switched {
                return (a.switchedOn ?? false) ? "Turns on \(z.name)." : "Turns off \(z.name)."
            }
            let lvl = a.level ?? 0
            if lvl == 0 { return "Turns off \(z.name)." }
            if lvl == 100 { return isToggle ? "Toggles \(z.name) (100%)." : "\(z.name) at 100%." }
            return isToggle ? "Toggles \(z.name) (\(lvl)% ↔ Off)." : "\(z.name) at \(lvl)%."
        }

        let litLights = lightPairs.filter { isAssignmentOn($0.0) }
        let offLights = lightPairs.filter { !isAssignmentOn($0.0) }
        let onUtilities = utilityPairs.filter { isAssignmentOn($0.0) }
        let offUtilities = utilityPairs.filter { !isAssignmentOn($0.0) }

        let allRooms = orderedUnique(
            assignments.compactMap { appState.zoneByHref[$0.zoneHref] }
                .map { appState.roomName(for: $0) }
                .sorted()
        )
        let totalActiveZones = appState.displayZones.filter { !$0.name.lowercased().contains("unused") }.count

        // 2. Whole-Home Off
        if litLights.isEmpty && onUtilities.isEmpty && assignments.count >= max(12, Int(Double(totalActiveZones) * 0.72)) {
            var extras: [String] = []
            if offUtilities.contains(where: { $0.1.name.lowercased().contains("fan") }) { extras.append("fans") }
            if offUtilities.contains(where: { $0.1.name.lowercased().contains("sound") }) { extras.append("sound machines") }
            if extras.isEmpty {
                return "Entire home off (\(allRooms.count) rooms)."
            }
            return "Entire home off — all lights, \(joinList(extras))."
        }

        // 3. Single-Room Scene
        if allRooms.count == 1 {
            return singleRoomDescription(
                roomId: keypadRoomId,
                litLights: litLights,
                offLights: offLights,
                onUtilities: onUtilities,
                offUtilities: offUtilities,
                isToggle: isToggle,
                appState: appState
            )
        }

        // 4. Multi-Room All Off
        if litLights.isEmpty && onUtilities.isEmpty {
            let summary = summarizeRoomList(allRooms, lightPairs: offLights, appState: appState)
            return "Turns off \(summary)."
        }

        // 5. Nightlight / Bedtime pattern (very few lights on, many turned off)
        if litLights.count <= 4 && offLights.count >= 6 {
            let litRooms = orderedUnique(litLights.map { appState.roomName(for: $0.1) }.sorted())
            let litLevels = litLights.map { $0.0.kind == .dimmed ? ($0.0.level ?? 0) : 100 }
            let lvlText = uniformOrRangeLevel(litLevels)
            var parts: [String] = []
            parts.append("Soft path: \(compactRoomNames(litRooms)) \(lvlText)")
            if !onUtilities.isEmpty {
                let uNames = orderedUnique(onUtilities.map { $0.1.name })
                parts.append("\(joinList(uNames)) on")
            }
            let offOnlyRooms = orderedUnique(
                offLights.map { appState.roomName(for: $0.1) }
                    .filter { !litRooms.contains($0) }
                    .sorted()
            )
            let fanCount = offUtilities.filter { $0.1.name.lowercased().contains("fan") }.count
            var offText = "turns off \(offOnlyRooms.count) rooms"
            if offOnlyRooms.count <= 4 {
                offText = "turns off \(compactRoomNames(offOnlyRooms))"
            }
            if fanCount > 0 {
                offText += fanCount == 1 ? " & fan" : " & \(fanCount) fans"
            }
            parts.append(offText)
            return parts.joined(separator: " · ") + "."
        }

        // 6. Multi-Room Lit Scene (Day, Dinner, Lounge, Low, Morning/Home)
        let dimmedLevels = litLights.compactMap { $0.0.kind == .dimmed ? $0.0.level : nil }
        let avgDimmed = dimmedLevels.isEmpty ? 100 : Int((Double(dimmedLevels.reduce(0, +)) / Double(dimmedLevels.count)).rounded())
        let mood: String
        if avgDimmed >= 75 {
            mood = "Full bright"
        } else if avgDimmed >= 35 {
            mood = "Warm medium (~\(avgDimmed)%)"
        } else if avgDimmed >= 23 {
            mood = "Low / ambient (~\(avgDimmed)%)"
        } else {
            mood = "Very low (~\(avgDimmed)%)"
        }

        let litRooms = orderedUnique(litLights.map { appState.roomName(for: $0.1) }.sorted())
        var clauses: [String] = ["\(mood) across \(compactRoomNames(litRooms))"]

        // Highlight switched accent lights kept ON during low/ambient scenes (e.g., under-cabinet)
        if avgDimmed <= 35 {
            let switchedOnAccents = litLights
                .filter { $0.0.kind == .switched && $0.1.name.lowercased().contains("cabinet") }
                .map { $0.1.name }
            if !switchedOnAccents.isEmpty {
                clauses.append("\(joinList(switchedOnAccents)) on")
            }
        }

        // Call out explicitly turned-off lights/closets
        if !offLights.isEmpty {
            let offClosets = offLights.filter { $0.1.name.lowercased().contains("closet") }
            let otherOffRooms = orderedUnique(
                offLights
                    .filter { !$0.1.name.lowercased().contains("closet") }
                    .map { appState.roomName(for: $0.1) }
                    .filter { !litRooms.contains($0) }
                    .sorted()
            )
            var offBits: [String] = []
            if !otherOffRooms.isEmpty { offBits.append(compactRoomNames(otherOffRooms)) }
            if !offClosets.isEmpty { offBits.append(offClosets.count == 1 ? offClosets[0].1.name : "closets") }
            if !offBits.isEmpty {
                clauses.append("\(joinList(offBits)) off")
            } else if offLights.count <= 2 {
                clauses.append("\(joinList(offLights.map { $0.1.name })) off")
            }
        }

        if !onUtilities.isEmpty {
            clauses.append("\(joinList(orderedUnique(onUtilities.map { $0.1.name }))) on")
        }
        return clauses.joined(separator: " · ") + "."
    }

    private static func singleRoomDescription(
        roomId: String,
        litLights: [(PresetAssignment, LutronZone)],
        offLights: [(PresetAssignment, LutronZone)],
        onUtilities: [(PresetAssignment, LutronZone)],
        offUtilities: [(PresetAssignment, LutronZone)],
        isToggle: Bool,
        appState: AppState
    ) -> String {
        let roomZones = appState.displayZonesByRoomId[roomId] ?? []
        let touchedHrefs = Set((litLights + offLights + onUtilities + offUtilities).map { $0.1.href })
        let untouchedFans = roomZones.filter { $0.name.lowercased().contains("fan") && !touchedHrefs.contains($0.href) }
        let untouchedSound = roomZones.filter { $0.name.lowercased().contains("sound") && !touchedHrefs.contains($0.href) }

        var parts: [String] = []

        if litLights.isEmpty {
            if !offUtilities.isEmpty && offLights.count >= 2 {
                let uNames = orderedUnique(offUtilities.map { $0.1.name })
                parts.append("Lights & \(joinList(uNames)) off")
            } else if !offLights.isEmpty {
                parts.append(offLights.count <= 2 ? "\(joinList(offLights.map { $0.1.name })) off" : "All room lights off")
                if !offUtilities.isEmpty {
                    parts.append("\(joinList(orderedUnique(offUtilities.map { $0.1.name }))) off")
                }
            }
        } else {
            let dimmedLevels = litLights.compactMap { $0.0.kind == .dimmed ? $0.0.level : nil }
            let allLevels = litLights.map { $0.0.kind == .dimmed ? ($0.0.level ?? 0) : 100 }
            let uniqueLevels = Set(allLevels)

            if uniqueLevels.count == 1, let only = uniqueLevels.first {
                if litLights.count <= 2 {
                    let names = joinList(litLights.map { $0.1.name })
                    parts.append(only == 100 ? "\(names) on (100%)" : "\(names) at \(only)%")
                } else {
                    parts.append(only == 100 ? "All lights bright (100%)" : "All lights at \(only)%")
                }
            } else if litLights.count <= 3 {
                let items = litLights.sorted { $0.1.name < $1.1.name }.map { a, z -> String in
                    if a.kind == .switched { return "\(z.name) on" }
                    return "\(z.name) \(a.level ?? 0)%"
                }
                parts.append(items.joined(separator: ", "))
            } else {
                let avg = dimmedLevels.isEmpty ? 100 : Int((Double(dimmedLevels.reduce(0, +)) / Double(dimmedLevels.count)).rounded())
                let label: String
                if avg >= 75 { label = "Bright" }
                else if avg >= 45 { label = "Warm medium" }
                else if avg >= 20 { label = "Cozy dim" }
                else { label = "Low glow" }
                let rangeText = dimmedLevels.isEmpty ? "" : " (\(uniformOrRangeLevel(dimmedLevels)))"
                parts.append("\(label)\(rangeText)")
            }

            if !offLights.isEmpty {
                let offClosets = offLights.filter { $0.1.name.lowercased().contains("closet") }
                if offClosets.count == offLights.count && offClosets.count >= 2 {
                    parts.append("closets off")
                } else if offLights.count <= 2 {
                    parts.append("\(joinList(offLights.map { $0.1.name })) off")
                }
            }
        }

        if !onUtilities.isEmpty {
            parts.append("\(joinList(orderedUnique(onUtilities.map { $0.1.name }))) on")
        }
        if !offUtilities.isEmpty && !litLights.isEmpty {
            parts.append("\(joinList(orderedUnique(offUtilities.map { $0.1.name }))) off")
        }
        if !litLights.isEmpty && !untouchedFans.isEmpty {
            parts.append("fan untouched")
        }
        if litLights.isEmpty && !offLights.isEmpty && !untouchedSound.isEmpty {
            parts.append("Sound Machine untouched")
        }

        let joined = parts.joined(separator: " · ")
        if isToggle && !litLights.isEmpty {
            return "Toggles: \(joined)."
        }
        return joined + "."
    }

    private static func sensorDescription(for sensor: LutronKeypadDevice, appState: AppState) -> String {
        let occ = sensor.occupiedPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
        let unocc = sensor.unoccupiedPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
        let occZones = occ.compactMap { appState.zoneByHref[$0.zoneHref] }
        let hasFan = occZones.contains { $0.name.lowercased().contains("fan") }
        let unoccTurnsOffFan = unocc.contains { a in
            guard let z = appState.zoneByHref[a.zoneHref] else { return false }
            return z.name.lowercased().contains("fan") && !isAssignmentOn(a)
        }
        if hasFan && unoccTurnsOffFan {
            return "Lights & Exhaust Fan turn on automatically on entry and off when empty."
        } else if hasFan {
            return "Lights & Exhaust Fan turn on automatically on entry; lights turn off when empty."
        }
        return "Lights turn on automatically on entry and off when empty."
    }

    // MARK: - Classification & Companion Folding

    private static func isBathroomRoom(_ roomName: String) -> Bool {
        let lower = roomName.lowercased()
        return lower.contains("bath") || lower.contains("powder") || lower.contains("restroom") || lower.contains("wc")
    }

    private static func isArrivalEntry(_ card: CardItem) -> Bool {
        let combined = "\(card.roomName) \(card.title)".lowercased()
        return combined.contains("entry") || combined.contains("foyer")
            || combined.contains("elevator") || combined.contains("mudroom")
            || combined.contains("front door")
    }

    private static func isEntryOrTransition(_ card: CardItem) -> Bool {
        if isArrivalEntry(card) { return true }
        let combined = "\(card.roomName) \(card.title)".lowercased()
        return combined.contains("vestibule") || combined.contains("landing")
    }

    private static func isMainLivingMultiRoom(_ card: CardItem) -> Bool {
        let lower = "\(card.roomName) \(card.title)".lowercased()
        if lower.contains("bedroom") || lower.contains("bedside") || lower.contains("nursery") {
            return false
        }
        return card.maxRoomsReached >= 3 && card.rows.count >= 4
    }

    private static func foldSameRoomCompanions(_ cards: [CardItem]) -> [CardItem] {
        var byRoom: [String: [CardItem]] = [:]
        var roomOrder: [String] = []
        for c in cards {
            if byRoom[c.roomId] == nil { roomOrder.append(c.roomId) }
            byRoom[c.roomId, default: []].append(c)
        }

        var result: [CardItem] = []
        for rId in roomOrder {
            let group = byRoom[rId] ?? []
            if group.count <= 1 {
                result.append(contentsOf: group)
                continue
            }

            // Identify compact companion Picos to fold:
            // - Any <=2-button Pico/Linked-Pico (like Sound Machine Picos)
            // - Any unmounted/tabletop Pico when the room already has a wall keypad
            var primaries: [CardItem] = []
            var companions: [CardItem] = []
            for c in group {
                let locLower = c.location.lowercased()
                let isSmallPico = c.rows.count <= 2 && (c.badge.lowercased().contains("pico") || c.title.lowercased().contains("pico") || c.title.lowercased().contains("sound"))
                let isTabletopPico = locLower.contains("tabletop") || locLower.contains("unmounted")
                if isSmallPico || isTabletopPico {
                    companions.append(c)
                } else {
                    primaries.append(c)
                }
            }

            if primaries.isEmpty {
                result.append(contentsOf: group)
                continue
            }

            // Attach companions onto the most relevant primary card in the room (preferring bedside/last card)
            let targetIdx = primaries.lastIndex(where: { $0.title.lowercased().contains("bedside") }) ?? (primaries.count - 1)
            for comp in companions {
                let shortTitle = comp.title
                    .replacingOccurrences(of: "\(comp.roomName) · ", with: "")
                let btnSummary = comp.rows.map { "\($0.name)" }.joined(separator: " / ")
                let detail: String
                if comp.rows.count == 2,
                   comp.rows[0].name.lowercased() == "on",
                   comp.rows[1].name.lowercased() == "off" {
                    let what = comp.rows[0].description
                        .replacingOccurrences(of: "Turns on ", with: "")
                        .replacingOccurrences(of: ".", with: "")
                    detail = "\(what) On / Off"
                } else {
                    detail = btnSummary
                }
                primaries[targetIdx].companions.append(CompanionNote(title: shortTitle, summary: detail))
            }

            result.append(contentsOf: primaries)
        }
        return result
    }

    private static func computeRoomWalkthroughOrder(_ cards: [CardItem]) -> [String: Int] {
        var roomCoords: [String: (name: String, x: Double, y: Double)] = [:]
        for c in cards {
            if roomCoords[c.roomId] == nil {
                roomCoords[c.roomId] = (c.roomName, c.spatialX, c.spatialY)
            }
        }
        let sorted = roomCoords.sorted { a, b in
            let aPrimary = a.value.name.lowercased().contains("primary") || a.value.name.lowercased().contains("master")
            let bPrimary = b.value.name.lowercased().contains("primary") || b.value.name.lowercased().contains("master")
            if aPrimary != bPrimary { return aPrimary }
            if abs(a.value.x - b.value.x) > 3.0 { return a.value.x < b.value.x }
            return a.value.y < b.value.y
        }
        var order: [String: Int] = [:]
        for (idx, item) in sorted.enumerated() {
            order[item.key] = idx
        }
        return order
    }

    // MARK: - Spatial & Formatting Helpers

    private static func spatialPoint(for keypad: LutronKeypadDevice, appState: AppState) -> (x: Double, y: Double) {
        let rId = appState.roomId(for: keypad)
        if let bounds = appState.floorPlanBounds(forRoom: rId, marginFeet: 0) {
            return (Double(bounds.midX), Double(bounds.midY))
        }
        if let pin = appState.userStore.keypadPins[keypad.href] {
            return (pin.x, pin.y)
        }
        return (50.0, 50.0)
    }

    private static func averageSpatialPoint(for members: [LutronKeypadDevice], appState: AppState) -> (x: Double, y: Double) {
        let pts = members.map { spatialPoint(for: $0, appState: appState) }
        guard !pts.isEmpty else { return (50.0, 50.0) }
        let x = pts.map(\.x).reduce(0, +) / Double(pts.count)
        let y = pts.map(\.y).reduce(0, +) / Double(pts.count)
        return (x, y)
    }

    private static func cleanMirrorGroupTitle(
        _ rawName: String,
        members: [LutronKeypadDevice],
        appState: AppState
    ) -> String {
        // Fix redundant "Room & Room Twins" auto-names cleanly
        let parts = rawName.components(separatedBy: " & ")
        if parts.count == 2,
           parts[1].lowercased().hasPrefix(parts[0].lowercased()),
           let first = members.first {
            let base = appState.displayName(for: first)
                .replacingOccurrences(of: #"\s*\((North|South|East|West|Left|Right|1|2)\)\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !base.isEmpty {
                return base.hasSuffix("s") ? base : "\(base)s"
            }
        }
        return rawName
    }

    private static func conciseLocation(_ rawNote: String, roomName: String) -> String {
        let trimmed = rawNote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        // Trim verbose wiring details after first sentence or parenthetical electrician note
        var clean = trimmed
        if let paren = clean.range(of: " (") {
            clean = String(clean[..<paren.lowerBound])
        }
        if let dot = clean.range(of: ". ") {
            clean = String(clean[..<dot.lowerBound])
        }
        clean = clean.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.caseInsensitiveCompare(roomName) == .orderedSame { return "" }
        return clean
    }

    private static func compactRoomNames(_ rooms: [String]) -> String {
        var list = rooms
        // Combine "Dining Hallway" + "Kitchen Hallway" -> "both Hallways" / "Hallways"
        let hallways = list.filter { $0.lowercased().contains("hallway") }
        if hallways.count >= 2 {
            list.removeAll { $0.lowercased().contains("hallway") }
            list.append("Hallways")
        }
        return joinList(list)
    }

    private static func summarizeRoomList(
        _ rooms: [String],
        lightPairs: [(PresetAssignment, LutronZone)],
        appState: AppState
    ) -> String {
        // If a room only has closets turned off (not its main lights), call them "closets" instead of the whole bedroom!
        var cleaned: [String] = []
        var hasClosets = false
        for r in rooms {
            let zonesInR = lightPairs.filter { appState.roomName(for: $0.1) == r }.map(\.1)
            if !zonesInR.isEmpty && zonesInR.allSatisfy({ $0.name.lowercased().contains("closet") }) {
                hasClosets = true
            } else {
                cleaned.append(r)
            }
        }
        var text = compactRoomNames(cleaned)
        if hasClosets {
            text = text.isEmpty ? "closets" : "\(text) & closets"
        }
        return text
    }

    private static func uniformOrRangeLevel(_ levels: [Int]) -> String {
        guard let lo = levels.min(), let hi = levels.max() else { return "" }
        return lo == hi ? "at \(lo)%" : "\(lo)–\(hi)%"
    }

    private static func joinList(_ items: [String]) -> String {
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        case 2: return "\(items[0]) & \(items[1])"
        default: return items.dropLast().joined(separator: ", ") + " & " + items.last!
        }
    }

    private static func orderedUnique(_ items: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for item in items where seen.insert(item).inserted {
            out.append(item)
        }
        return out
    }

    private static func escapeHTML(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

private extension LutronKeypadDevice {
    var hardwareShortLabel: String {
        let lower = deviceType.lowercased()
        if lower.contains("sunnata") { return "Sunnata" }
        if lower.contains("pico") { return "Pico" }
        if lower.contains("seetouch") { return "seeTouch" }
        return "Keypad"
    }
}
