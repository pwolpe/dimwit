import SwiftUI

/// Lutron-accurate engraving designer & character/icon picker enforcing per-keypad
/// character sets, character limits, line counts, text case, alignment rules, and blank buttons.
struct EngravingEditorView: View {
    @Environment(AppState.self) private var appState
    let keypad: LutronKeypadDevice
    let button: LutronButton
    let onDismiss: () -> Void

    @State private var line1: String = ""
    @State private var line2: String = ""
    @State private var style: ButtonEngravingStyle = ButtonEngravingStyle()
    @State private var rejectedHint: String? = nil
    @State private var activeLine: Int = 1

    private var spec: LutronEngravingSpec {
        LutronEngravingSpec.forKeypad(keypad)
    }

    private var finish: FaceplateFinish {
        appState.finish(for: keypad.href)
    }

    private var supportsLine2Now: Bool {
        spec.maxLines > 1 && style.icon == nil
    }

    private var combinedText: String {
        let l1 = line1
        let l2 = supportsLine2Now ? line2 : ""
        if l1.isEmpty && l2.isEmpty { return "" }
        if l2.isEmpty { return l1 }
        return "\(l1)\n\(l2)"
    }

    private var hasText: Bool {
        !combinedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasIcon: Bool {
        style.icon != nil
    }

    private var effectiveAlignments: [EngravingAlignment] {
        spec.effectiveAlignments(hasText: hasText, hasIcon: hasIcon)
    }

    private var resolvedAlignment: EngravingAlignment {
        if effectiveAlignments.contains(style.alignment) {
            return style.alignment
        }
        return effectiveAlignments.first ?? .left
    }

    var body: some View {
        let validation = spec.validate(text: combinedText, textCase: style.textCase, hasIcon: hasIcon)
        let charLimit = validation.maxPerLine
        let overLimit = !validation.isValid
        let isBlank = !hasText && !hasIcon

        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Button #\(button.buttonNumber) Engraving")
                        .font(.headline)
                    Text("\(spec.familyName) · \(spec.fontName) · max \(charLimit) chars\(supportsLine2Now ? " · up to 2 lines" : " · 1 line")")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Leave Blank") {
                    line1 = ""
                    line2 = ""
                    style.icon = nil
                    rejectedHint = nil
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(isBlank)
                .help("Clear text and icon so the button is completely blank")
            }

            // Live Physical Button Preview (exact finish color, font, alignment & icon!)
            livePreviewButton

            // Text Inputs (enforcing Lutron's exact character set!)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(supportsLine2Now ? "Line 1" : "Engraving Text")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    let l1Count = line1.count
                    Text(isBlank ? "Blank button" : "\(l1Count) / \(charLimit)")
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(l1Count > charLimit ? Color.red : (l1Count == charLimit ? Color.amberAccent : Color.secondary))
                }

                TextField("Leave empty for blank…", text: Binding(
                    get: { line1 },
                    set: { applySanitizedInput($0, toLine: 1) }
                ))
                .textFieldStyle(.roundedBorder)
                .onTapGesture { activeLine = 1 }

                if supportsLine2Now {
                    HStack {
                        Text("Line 2 (optional)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        let l2Count = line2.count
                        Text("\(l2Count) / \(charLimit)")
                            .font(.caption2.bold().monospacedDigit())
                            .foregroundStyle(l2Count > charLimit ? Color.red : Color.secondary)
                    }

                    TextField("Optional second line…", text: Binding(
                        get: { line2 },
                        set: { applySanitizedInput($0, toLine: 2) }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .onTapGesture { activeLine = 2 }
                }

                if let hint = rejectedHint {
                    Text(hint)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else if overLimit {
                    Text("Exceeds Lutron's \(charLimit)-character limit for \(spec.familyName)\(hasIcon ? " with an icon" : "").")
                        .font(.caption2)
                        .foregroundStyle(.red)
                }
            }

            // Alignment + Text Case Controls (respecting Lutron rules!)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Alignment")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 3) {
                        ForEach(spec.supportedTextAlignments) { align in
                            let allowed = effectiveAlignments.contains(align)
                            let selected = resolvedAlignment == align
                            let bgColor: Color = selected ? Color.cyan.opacity(0.28) : Color.white.opacity(0.06)
                            let strokeColor: Color = selected ? Color.cyan : Color.white.opacity(0.10)
                            let fgColor: Color = allowed ? (selected ? Color.cyan : Color.primary) : Color.secondary.opacity(0.35)
                            Button {
                                if allowed { style.alignment = align }
                            } label: {
                                Image(systemName: align.symbol)
                                    .font(.caption)
                                    .frame(width: 28, height: 22)
                                    .background(bgColor, in: RoundedRectangle(cornerRadius: 5))
                                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(strokeColor, lineWidth: 1).allowsHitTesting(false))
                                    .foregroundStyle(fgColor)
                            }
                            .buttonStyle(.plain)
                            .disabled(!allowed)
                            .help(allowed ? align.rawValue : "Locked by Lutron icon layout")
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Letter Case")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 3) {
                        ForEach(EngravingTextCase.allCases) { c in
                            let selected = style.textCase == c
                            let bgColor: Color = selected ? Color.cyan.opacity(0.28) : Color.white.opacity(0.06)
                            let strokeColor: Color = selected ? Color.cyan : Color.white.opacity(0.10)
                            let fgColor: Color = selected ? Color.cyan : Color.primary
                            let weight: Font.Weight = selected ? .bold : .medium
                            Button {
                                style.textCase = c
                                line1 = c.apply(to: line1)
                                line2 = c.apply(to: line2)
                            } label: {
                                Text(c.rawValue)
                                    .font(.system(size: 10, weight: weight))
                                    .padding(.horizontal, 7)
                                    .frame(height: 22)
                                    .background(bgColor, in: RoundedRectangle(cornerRadius: 5))
                                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(strokeColor, lineWidth: 1).allowsHitTesting(false))
                                    .foregroundStyle(fgColor)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if hasText && hasIcon {
                Text("Lutron rule: text is left-justified and the icon sits on the right (max \(spec.maxCharsCapsOrIcon) chars).")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else if !hasText && hasIcon {
                Text("Icon-only buttons are centered on the button face.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // Allowed Lutron Symbols Picker
            VStack(alignment: .leading, spacing: 5) {
                Text("Lutron Allowed Symbols (click to insert)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 4) {
                    ForEach(LutronEngravingSpec.allowedSymbols, id: \.self) { sym in
                        Button {
                            insertCharacter(sym)
                        } label: {
                            Text(sym)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .frame(width: 24, height: 22)
                                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
                                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.12), lineWidth: 0.8).allowsHitTesting(false))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Official Lutron Engraving Icons Grid
            if spec.supportsIcons {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Lutron Engraving Icon (optional)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let icon = style.icon {
                            Text(icon.rawValue)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.cyan)
                        } else {
                            Text("None")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }

                    let cols = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
                    LazyVGrid(columns: cols, spacing: 5) {
                        // "None" clear tile
                        let noneSelected = style.icon == nil
                        Button {
                            style.icon = nil
                        } label: {
                            Text("—")
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity)
                                .frame(height: 26)
                                .background(noneSelected ? Color.cyan.opacity(0.26) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(noneSelected ? Color.cyan : Color.white.opacity(0.10), lineWidth: 1).allowsHitTesting(false))
                        }
                        .buttonStyle(.plain)
                        .help("No icon")

                        ForEach(LutronEngravingIcon.allCases) { icon in
                            let selected = style.icon == icon
                            let bgColor: Color = selected ? Color.cyan.opacity(0.28) : Color.white.opacity(0.06)
                            let strokeColor: Color = selected ? Color.cyan : Color.white.opacity(0.10)
                            let fgColor: Color = selected ? Color.cyan : Color.primary
                            Button {
                                style.icon = (style.icon == icon) ? nil : icon
                                if style.icon != nil {
                                    // Lutron drops line 2 when an icon is present
                                    line2 = ""
                                }
                            } label: {
                                Image(systemName: icon.symbol)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 26)
                                    .background(bgColor, in: RoundedRectangle(cornerRadius: 6))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(strokeColor, lineWidth: 1).allowsHitTesting(false))
                                    .foregroundStyle(fgColor)
                            }
                            .buttonStyle(.plain)
                            .help(icon.rawValue)
                        }
                    }
                }
            }

            Divider()

            HStack {
                Menu {
                    Button("Printable Spec Sheet (HTML / PDF)…") {
                        onDismiss()
                        EngravingExporter.exportHTMLWithSavePanel(appState: appState)
                    }
                    Button("Spreadsheet (CSV)…") {
                        onDismiss()
                        EngravingExporter.exportCSVWithSavePanel(appState: appState)
                    }
                } label: {
                    Label("Order Sheet", systemImage: "doc.text")
                        .font(.caption)
                }
                .controlSize(.small)
                .help("Export Lutron engraving order sheet for all keypads")

                Spacer()
                Button("Cancel") {
                    onDismiss()
                }
                Button(isBlank ? "Save Blank to RA3" : "Save to RA3") {
                    var finalStyle = style
                    finalStyle.alignment = resolvedAlignment
                    let textToSave = combinedText
                    onDismiss()
                    Task {
                        await appState.updateButtonEngraving(button: button, newText: textToSave, style: finalStyle)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                .keyboardShortcut(.defaultAction)
                .disabled(overLimit)
            }
        }
        .padding(16)
        .frame(width: 370)
        .onAppear {
            loadInitial()
        }
    }

    private var livePreviewButton: some View {
        let displayLines = combinedText.isEmpty ? "" : combinedText
        return ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(finish.buttonFill)
                .frame(height: 46)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(finish.subtleDivider, lineWidth: 1).allowsHitTesting(false)
                )
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)

            HStack(spacing: 8) {
                // Status LED on left edge
                Circle()
                    .fill(Color.green.opacity(0.8))
                    .frame(width: 5, height: 5)

                if hasText && hasIcon, let icon = style.icon {
                    Text(displayLines)
                        .font(.custom(spec.fontName, size: 13))
                        .foregroundStyle(finish.textColor)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: icon.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(finish.textColor)
                } else if !hasText && hasIcon, let icon = style.icon {
                    Spacer()
                    Image(systemName: icon.symbol)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(finish.textColor)
                    Spacer()
                } else if hasText {
                    Text(displayLines)
                        .font(.custom(spec.fontName, size: supportsLine2Now && !line2.isEmpty ? 11.5 : 13))
                        .foregroundStyle(finish.textColor)
                        .multilineTextAlignment(resolvedAlignment.textAlignment)
                        .lineLimit(supportsLine2Now ? 2 : 1)
                        .frame(maxWidth: .infinity, alignment: resolvedAlignment.frameAlignment)
                } else {
                    Text("(blank)")
                        .font(.caption2.italic())
                        .foregroundStyle(finish.textColor.opacity(0.32))
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private func loadInitial() {
        style = appState.engravingStyle(for: button.href, keypad: keypad)
        let parts = button.engraving.components(separatedBy: "\n")
        line1 = parts.first ?? ""
        line2 = parts.count > 1 ? parts[1] : ""
        rejectedHint = nil
    }

    private func applySanitizedInput(_ raw: String, toLine lineNum: Int) {
        let singleLine = raw.replacingOccurrences(of: "\n", with: " ")
        let result = spec.sanitize(singleLine)
        let cased = style.textCase.apply(to: result.cleaned)
        if lineNum == 1 {
            line1 = cased
        } else {
            line2 = cased
        }
        if !result.rejected.isEmpty {
            let bad = result.rejected.map { "\"\($0)\"" }.joined(separator: ", ")
            rejectedHint = "Lutron doesn't engrave \(bad)"
        } else {
            rejectedHint = nil
        }
    }

    private func insertCharacter(_ sym: String) {
        if activeLine == 2 && supportsLine2Now {
            applySanitizedInput(line2 + sym, toLine: 2)
        } else {
            applySanitizedInput(line1 + sym, toLine: 1)
        }
    }
}
