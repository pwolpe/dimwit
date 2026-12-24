import AppKit
import Foundation
import UniformTypeIdentifiers

/// Exports a clean, dealer-ready Lutron Engraving Order Sheet (Printable HTML or CSV)
/// using each keypad's exact Lutron model family, finish color, engraving text, alignment, and icons.
@MainActor
enum EngravingExporter {
    struct KeypadOrderRow {
        let roomName: String
        let keypadName: String
        let modelFamily: String
        let finish: FaceplateFinish
        let isLinkedTwin: Bool
        let twinGroupName: String?
        let buttons: [ButtonOrderRow]
    }

    struct ButtonOrderRow {
        let buttonNumber: Int
        let text: String
        let isBlank: Bool
        let alignment: EngravingAlignment
        let textCase: EngravingTextCase
        let icon: LutronEngravingIcon?
        let isValid: Bool
        let validationNote: String
    }

    static func collectRows(from appState: AppState, onlyCustomized: Bool = false) -> [KeypadOrderRow] {
        let sortedKeypads = appState.primaryKeypads
            .filter { !$0.isPhantom && !$0.isOccupancySensor }
            .sorted {
                let rA = appState.roomName(for: $0)
                let rB = appState.roomName(for: $1)
                if rA != rB { return rA.localizedCaseInsensitiveCompare(rB) == .orderedAscending }
                return appState.displayName(for: $0).localizedCaseInsensitiveCompare(appState.displayName(for: $1)) == .orderedAscending
            }

        var rows: [KeypadOrderRow] = []
        for kp in sortedKeypads {
            let spec = LutronEngravingSpec.forKeypad(kp)
            let finish = appState.finish(for: kp.href)
            let twin = appState.mirrorGroup(for: kp.href)
            let programmed = kp.programmedButtons.sorted { $0.buttonNumber < $1.buttonNumber }
            guard !programmed.isEmpty else { continue }

            var btnRows: [ButtonOrderRow] = []
            var hasCustomStyle = false
            for btn in programmed {
                let style = appState.engravingStyle(for: btn.href, keypad: kp)
                if appState.userStore.buttonEngravings[btn.href] != nil { hasCustomStyle = true }
                let formatted = style.textCase.apply(to: btn.engraving)
                let trimmed = formatted.trimmingCharacters(in: .whitespacesAndNewlines)
                let v = spec.validate(text: trimmed, textCase: style.textCase, hasIcon: style.icon != nil)
                let note: String
                if trimmed.isEmpty && style.icon == nil {
                    note = "Blank"
                } else if v.isValid {
                    note = "OK (\(v.longestLine)/\(v.maxPerLine))"
                } else {
                    note = "Too long (\(v.longestLine)/\(v.maxPerLine))"
                }
                btnRows.append(ButtonOrderRow(
                    buttonNumber: btn.buttonNumber,
                    text: trimmed,
                    isBlank: trimmed.isEmpty && style.icon == nil,
                    alignment: style.alignment,
                    textCase: style.textCase,
                    icon: style.icon,
                    isValid: v.isValid,
                    validationNote: note
                ))
            }

            if onlyCustomized && !hasCustomStyle && appState.userStore.deviceFinishes[kp.href] == nil {
                continue
            }

            rows.append(KeypadOrderRow(
                roomName: appState.roomName(for: kp),
                keypadName: appState.displayName(for: kp),
                modelFamily: spec.familyName,
                finish: finish,
                isLinkedTwin: twin != nil,
                twinGroupName: twin?.name,
                buttons: btnRows
            ))
        }
        return rows
    }

    static func exportHTMLWithSavePanel(appState: AppState) {
        let rows = collectRows(from: appState)
        let panel = NSSavePanel()
        panel.title = "Export Lutron Engraving Order Sheet"
        panel.message = "Creates a printable visual engraving specification sheet (open in Safari to print or save as PDF)."
        panel.nameFieldStringValue = "Lutron-Engraving-Order.html"
        panel.allowedContentTypes = [.html]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let html = renderHTML(rows: rows, projectTitle: appState.projectName)
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(url)
            appState.statusBanner = "Exported engraving order (\(rows.count) keypads)"
            appState.clearStatusBannerSoon()
        } catch {
            appState.lastError = "Export failed: \(error.localizedDescription)"
        }
    }

    static func exportCSVWithSavePanel(appState: AppState) {
        let rows = collectRows(from: appState)
        let panel = NSSavePanel()
        panel.title = "Export Lutron Engraving CSV"
        panel.message = "Creates a spreadsheet of every keypad, finish color, and button engraving for your Lutron dealer."
        panel.nameFieldStringValue = "Lutron-Engraving-Order.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let csv = renderCSV(rows: rows)
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            appState.statusBanner = "Exported engraving CSV (\(rows.count) keypads)"
            appState.clearStatusBannerSoon()
        } catch {
            appState.lastError = "Export failed: \(error.localizedDescription)"
        }
    }

    // MARK: - CSV Renderer

    static func renderCSV(rows: [KeypadOrderRow]) -> String {
        func esc(_ s: String) -> String {
            let singleLine = s.replacingOccurrences(of: "\n", with: " / ")
            if singleLine.contains(",") || singleLine.contains("\"") {
                return "\"\(singleLine.replacingOccurrences(of: "\"", with: "\"\""))\""
            }
            return singleLine
        }

        var lines: [String] = [
            "Room,Keypad,Model Family,Finish Color,Linked Group,Button #,Engraving Text,Alignment,Case,Lutron Icon,Validation"
        ]
        for row in rows {
            for b in row.buttons {
                let textCol = b.isBlank ? "(Blank)" : b.text
                lines.append([
                    esc(row.roomName),
                    esc(row.keypadName),
                    esc(row.modelFamily),
                    esc(row.finish.rawValue),
                    esc(row.twinGroupName ?? ""),
                    String(b.buttonNumber),
                    esc(textCol),
                    esc(b.alignment.rawValue),
                    esc(b.textCase.rawValue),
                    esc(b.icon?.rawValue ?? ""),
                    esc(b.validationNote)
                ].joined(separator: ","))
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Printable HTML Renderer

    static func renderHTML(rows: [KeypadOrderRow], projectTitle: String) -> String {
        func h(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "\n", with: "<br>")
        }

        func finishHex(_ finish: FaceplateFinish) -> (bg: String, fg: String, border: String) {
            switch finish {
            case .white, .whiteGray: return ("#f7f7f5", "#1c1c1e", "#d4d4d0")
            case .lightAlmond:       return ("#efe7d6", "#2a251d", "#cfc4ae")
            case .gray:              return ("#73777c", "#ffffff", "#5a5e63")
            case .black:             return ("#212225", "#f4f4f6", "#3b3d42")
            }
        }

        let dateStr = DateFormatter.localizedString(from: Date(), dateStyle: .medium, timeStyle: .none)
        let totalButtons = rows.reduce(0) { $0 + $1.buttons.count }

        var cardsHTML = ""
        for row in rows {
            let sw = finishHex(row.finish)
            let twinBadge = row.twinGroupName.map {
                "<span class=\"pill twin\">∞ Linked: \(h($0))</span>"
            } ?? ""

            var plateBtnsHTML = ""
            var tableRowsHTML = ""
            for b in row.buttons {
                let alignCSS: String = {
                    switch b.alignment {
                    case .left:   return "left"
                    case .center: return "center"
                    case .right:  return "right"
                    }
                }()
                let iconBadge = b.icon.map { " <span class=\"icon-tag\">[\(h($0.rawValue))]</span>" } ?? ""
                let faceText = b.isBlank
                    ? "<span class=\"blank-face\">(blank)</span>"
                    : "\(h(b.text))\(iconBadge)"

                plateBtnsHTML += """
                <div class="plate-btn" style="text-align:\(alignCSS);background:\(sw.bg);color:\(sw.fg);border-color:\(sw.border);">
                    <span class="btn-num">#\(b.buttonNumber)</span>
                    <span class="btn-txt">\(faceText)</span>
                </div>
                """

                let statusClass = b.isValid ? "ok" : "warn"
                tableRowsHTML += """
                <tr>
                    <td class="num">#\(b.buttonNumber)</td>
                    <td class="eng">\(b.isBlank ? "<span class=\"muted\">(Blank)</span>" : h(b.text))</td>
                    <td>\(h(b.icon?.rawValue ?? "—"))</td>
                    <td>\(h(b.alignment.rawValue)) · \(h(b.textCase.rawValue))</td>
                    <td class="\(statusClass)">\(h(b.validationNote))</td>
                </tr>
                """
            }

            cardsHTML += """
            <section class="card">
                <div class="card-head">
                    <div>
                        <div class="room">\(h(row.roomName))</div>
                        <h2>\(h(row.keypadName))</h2>
                    </div>
                    <div class="meta">
                        <span class="pill">\(h(row.modelFamily))</span>
                        <span class="pill finish"><span class="swatch" style="background:\(sw.bg);border-color:\(sw.border);"></span>\(h(row.finish.rawValue))</span>
                        \(twinBadge)
                    </div>
                </div>
                <div class="card-body">
                    <div class="plate" style="background:\(sw.bg);border-color:\(sw.border);">
                        \(plateBtnsHTML)
                        <div class="lutron-mark" style="color:\(sw.fg);">LUTRON</div>
                    </div>
                    <table>
                        <thead>
                            <tr><th>Btn</th><th>Engraving</th><th>Icon</th><th>Style</th><th>Check</th></tr>
                        </thead>
                        <tbody>
                            \(tableRowsHTML)
                        </tbody>
                    </table>
                </div>
            </section>
            """
        }

        return """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <title>Lutron Engraving Order — \(h(projectTitle))</title>
        <style>
            * { box-sizing: border-box; }
            body { font-family: -apple-system, BlinkMacSystemFont, "Helvetica Neue", Arial, sans-serif; color: #1a1c20; background: #f6f7f9; margin: 0; padding: 28px; }
            header { display: flex; justify-content: space-between; align-items: flex-end; margin-bottom: 22px; border-bottom: 2px solid #1a1c20; padding-bottom: 12px; }
            header h1 { margin: 0; font-size: 22px; letter-spacing: -0.02em; }
            header .sub { color: #5f6672; font-size: 13px; margin-top: 4px; }
            .print-btn { background: #1a1c20; color: #fff; border: 0; padding: 8px 14px; border-radius: 7px; font-size: 13px; font-weight: 600; cursor: pointer; }
            .card { background: #fff; border: 1px solid #e1e4ea; border-radius: 12px; padding: 16px 18px; margin-bottom: 16px; page-break-inside: avoid; }
            .card-head { display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; margin-bottom: 14px; }
            .room { font-size: 11px; text-transform: uppercase; letter-spacing: 0.08em; color: #6b7280; font-weight: 700; }
            h2 { margin: 2px 0 0; font-size: 17px; }
            .meta { display: flex; flex-wrap: wrap; gap: 6px; justify-content: flex-end; }
            .pill { font-size: 11px; font-weight: 600; padding: 4px 9px; border-radius: 999px; background: #eef1f5; color: #2b303a; display: inline-flex; align-items: center; gap: 5px; }
            .pill.twin { background: #e0f5fa; color: #0c6b82; }
            .swatch { width: 10px; height: 10px; border-radius: 50%; border: 1px solid #999; display: inline-block; }
            .card-body { display: grid; grid-template-columns: 150px 1fr; gap: 18px; align-items: start; }
            .plate { border: 1.5px solid #ccc; border-radius: 8px; padding: 14px 12px 10px; display: flex; flex-direction: column; gap: 4px; box-shadow: inset 0 1px 0 rgba(255,255,255,0.4); }
            .plate-btn { border: 1px solid #ccc; border-radius: 3px; padding: 5px 6px; font-size: 10.5px; font-weight: 600; line-height: 1.25; position: relative; min-height: 24px; }
            .plate-btn .btn-num { position: absolute; left: -10px; top: 50%; transform: translateY(-50%); font-size: 8px; color: #8c93a0; display: none; }
            .blank-face { opacity: 0.35; font-style: italic; font-weight: 400; }
            .icon-tag { font-size: 9px; opacity: 0.7; }
            .lutron-mark { text-align: center; font-size: 7px; letter-spacing: 0.22em; opacity: 0.35; margin-top: 8px; font-weight: 700; }
            table { width: 100%; border-collapse: collapse; font-size: 12.5px; }
            th { text-align: left; font-size: 10.5px; text-transform: uppercase; letter-spacing: 0.06em; color: #6b7280; border-bottom: 1px solid #e5e7eb; padding: 6px 8px; }
            td { padding: 7px 8px; border-bottom: 1px solid #f0f2f5; vertical-align: top; }
            td.num { font-family: ui-monospace, monospace; font-weight: 700; color: #5f6672; width: 42px; }
            td.eng { font-weight: 600; }
            .muted { color: #9ca3af; font-weight: 400; font-style: italic; }
            .ok { color: #15803d; font-weight: 600; font-size: 11.5px; }
            .warn { color: #c2410c; font-weight: 700; font-size: 11.5px; }
            @media print { body { background: #fff; padding: 0; } .print-btn { display: none; } .card { border-color: #d1d5db; } }
        </style>
        </head>
        <body>
            <header>
                <div>
                    <h1>Lutron RadioRA 3 Engraving Order</h1>
                    <div class="sub">\(h(projectTitle)) · \(rows.count) keypad\(rows.count == 1 ? "" : "s") · \(totalButtons) buttons · Generated \(h(dateStr))</div>
                </div>
                <button class="print-btn" onclick="window.print()">Print / Save PDF</button>
            </header>
            \(cardsHTML)
        </body>
        </html>
        """
    }
}
