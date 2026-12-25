import AppKit
import Foundation

/// Generates a clean, print-ready US Letter HTML lighting cheat sheet dynamically
/// from live RadioRA 3 keypads, Linked Keypads, Linked Buttons, and cached scene summaries.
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

    static func renderHTML(from appState: AppState) -> String {
        struct CardEntry {
            let title: String
            let badge: String
            let isLinked: Bool
            let location: String
            let buttons: [(num: Int, name: String, desc: String, syncTag: String?)]
            let isWide: Bool
        }

        var cards: [CardEntry] = []
        var consumedHrefs = Set<String>()

        // 1. Linked Keypads (combined into a single card!)
        for mg in appState.userStore.mirrorGroups {
            let members = mg.keypadHrefs.compactMap { appState.keypadByHref[$0] }
            guard let lead = members.first else { continue }
            for m in members { consumedHrefs.insert(m.href) }

            let locs = members.map { "\(appState.roomName(for: $0)) (\(appState.displayName(for: $0)))" }
                .joined(separator: " & ")
            let rows = lead.programmedButtons.map { btn -> (Int, String, String, String?) in
                let assigns = btn.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
                let desc = appState.sceneSummary(for: assigns)
                let syncTag = appState.pointer(for: btn.href, slot: .primary).flatMap { ptr -> String? in
                    guard let beh = appState.behaviorById[ptr.behaviorId] else { return nil }
                    let suffix = ptr.hasOverrides ? " +\(ptr.overrideCount)" : ""
                    return "∞ \(beh.name)\(suffix)"
                }
                return (btn.buttonNumber, btn.displayLabel, desc, syncTag)
            }
            cards.append(CardEntry(
                title: mg.name,
                badge: "∞ Linked Twins (\(members.count) Keypads)",
                isLinked: true,
                location: locs,
                buttons: rows,
                isWide: rows.count >= 5
            ))
        }

        // 2. Standalone primary keypads
        let standalones = appState.primaryKeypads
            .filter { !consumedHrefs.contains($0.href) && !$0.programmedButtons.isEmpty }
            .sorted { a, b in
                let ra = appState.roomName(for: a)
                let rb = appState.roomName(for: b)
                if ra != rb { return ra.localizedCaseInsensitiveCompare(rb) == .orderedAscending }
                return appState.displayName(for: a).localizedCaseInsensitiveCompare(appState.displayName(for: b)) == .orderedAscending
            }

        for kp in standalones {
            let rows = kp.programmedButtons.map { btn -> (Int, String, String, String?) in
                let assigns = btn.primaryPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
                let desc = appState.sceneSummary(for: assigns)
                let syncTag = appState.pointer(for: btn.href, slot: .primary).flatMap { ptr -> String? in
                    guard let beh = appState.behaviorById[ptr.behaviorId] else { return nil }
                    let suffix = ptr.hasOverrides ? " +\(ptr.overrideCount)" : ""
                    return "∞ \(beh.name)\(suffix)"
                }
                return (btn.buttonNumber, btn.displayLabel, desc, syncTag)
            }
            let room = appState.roomName(for: kp)
            let note = appState.media(for: kp.href).locationNote
            let loc = note.isEmpty ? room : "\(room) — \(note)"
            cards.append(CardEntry(
                title: "\(room) · \(appState.displayName(for: kp))",
                badge: kp.hardwareShortLabel,
                isLinked: false,
                location: loc,
                buttons: rows,
                isWide: false
            ))
        }

        // 3. Motion sensors summary if any
        let sensors = appState.keypads.filter(\.isOccupancySensor)
        let sensorHTML: String
        if !sensors.isEmpty {
            let items = sensors.map { s -> String in
                let occ = s.occupiedPresetHref.flatMap { appState.assignmentsByPreset[$0] } ?? []
                let summary = appState.sceneSummary(for: occ)
                return "<li><b>\(escapeHTML(appState.roomName(for: s)))</b>: Automatic motion sensor — \(escapeHTML(summary))</li>"
            }.joined(separator: "\n")
            sensorHTML = """
            <div class="card wide">
              <div class="card-head">
                <div class="card-title">Automatic Motion Sensors</div>
                <span class="badge badge-local">Hands-Free</span>
              </div>
              <ul class="sensor-list">\(items)</ul>
            </div>
            """
        } else {
            sensorHTML = ""
        }

        let cardsHTML = cards.map { card -> String in
            let rowsHTML = card.buttons.map { row -> String in
                let tag = row.syncTag.map { "<span class=\"sync-tag\">\(escapeHTML($0))</span>" } ?? ""
                return """
                <tr>
                  <td class="btn-num">\(row.num)</td>
                  <td class="btn-name">\(escapeHTML(row.name))</td>
                  <td class="btn-desc">\(escapeHTML(row.desc)) \(tag)</td>
                </tr>
                """
            }.joined(separator: "\n")

            return """
            <div class="card\(card.isWide ? " wide" : "")">
              <div class="card-head">
                <div class="card-title">\(escapeHTML(card.title))</div>
                <span class="badge \(card.isLinked ? "badge-link" : "badge-local")">\(escapeHTML(card.badge))</span>
              </div>
              <div class="location">\(escapeHTML(card.location))</div>
              <table class="buttons">\(rowsHTML)</table>
            </div>
            """
        }.joined(separator: "\n")

        let title = escapeHTML(appState.projectName.isEmpty ? "Home" : appState.projectName)
        let dateStr = DateFormatter.localizedString(from: Date(), dateStyle: .medium, timeStyle: .none)

        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="UTF-8">
        <title>\(title) &mdash; Lighting Cheat Sheet</title>
        <style>
          @page { size: letter portrait; margin: 0.45in 0.5in; }
          * { box-sizing: border-box; margin: 0; padding: 0; }
          body {
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", Arial, sans-serif;
            color: #18181b; background: #f4f4f5; line-height: 1.42;
            -webkit-print-color-adjust: exact; print-color-adjust: exact;
          }
          .sheet {
            max-width: 8.5in; margin: 24px auto; background: #fff;
            padding: 0.48in 0.52in; border-radius: 12px;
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
            border-bottom: 2px solid #18181b; padding-bottom: 10px; margin-bottom: 14px;
          }
          .header h1 { font-size: 20px; font-weight: 700; letter-spacing: -0.4px; }
          .header .subtitle { font-size: 11px; color: #52525b; margin-top: 2px; }
          .print-btn {
            background: #18181b; color: #fff; border: none; border-radius: 7px;
            padding: 8px 14px; font-size: 12px; font-weight: 600; cursor: pointer;
          }
          .grid { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
          .card { border: 1px solid #e4e4e7; border-radius: 9px; padding: 11px 13px; background: #fff; }
          .card.wide { grid-column: span 2; }
          .card-head { display: flex; justify-content: space-between; align-items: baseline; gap: 8px; margin-bottom: 3px; }
          .card-title { font-size: 13px; font-weight: 700; color: #09090b; }
          .badge { font-size: 9.5px; font-weight: 600; padding: 2px 7px; border-radius: 999px; white-space: nowrap; }
          .badge-link { background: #ecfeff; color: #0e7490; border: 1px solid #a5f3fc; }
          .badge-local { background: #f4f4f5; color: #52525b; border: 1px solid #d4d4d8; }
          .location { font-size: 10.2px; color: #71717a; margin-bottom: 7px; }
          table.buttons { width: 100%; border-collapse: collapse; }
          table.buttons tr { border-top: 1px solid #f4f4f5; }
          table.buttons tr:first-child { border-top: none; }
          table.buttons td { padding: 4px 0; vertical-align: top; font-size: 10.8px; }
          .btn-num { width: 20px; font-size: 9.5px; font-weight: 700; color: #a1a1aa; }
          .btn-name { width: 96px; font-weight: 700; color: #18181b; padding-right: 8px !important; }
          .btn-desc { color: #3f3f46; }
          .sync-tag {
            display: inline-block; font-size: 9px; font-weight: 600; color: #4f46e5;
            background: #eef2ff; border-radius: 4px; padding: 0.5px 4.5px; margin-left: 4px;
          }
          .sensor-list { margin-left: 16px; font-size: 10.8px; color: #3f3f46; }
          .sensor-list li { margin: 3px 0; }
          .footer {
            margin-top: 14px; padding-top: 8px; border-top: 1px solid #e4e4e7;
            display: flex; justify-content: space-between; font-size: 9.5px; color: #a1a1aa;
          }
        </style>
        </head>
        <body>
        <div class="sheet">
          <div class="header">
            <div>
              <h1>\(title) &mdash; Lighting Cheat Sheet</h1>
              <div class="subtitle">Generated live from RadioRA 3 via Dimwit &middot; \(dateStr)</div>
            </div>
            <button class="print-btn no-print" onclick="window.print()">Print / Save PDF</button>
          </div>
          <div class="grid">
            \(cardsHTML)
            \(sensorHTML)
          </div>
          <div class="footer">
            <span>RadioRA 3 &middot; Dimwit</span>
            <span>\(appState.primaryKeypads.count) keypads &middot; \(appState.displayZones.count) lights</span>
          </div>
        </div>
        </body>
        </html>
        """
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
