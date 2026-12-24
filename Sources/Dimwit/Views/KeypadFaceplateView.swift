import SwiftUI

enum FaceplateFinish: String, CaseIterable, Identifiable {
    case white = "White"
    case lightAlmond = "Light Almond"
    case gray = "Gray"
    case black = "Black"

    var id: String { rawValue }

    var swatchColor: Color {
        switch self {
        case .white:       return Color(white: 0.94)
        case .lightAlmond: return Color(red: 0.92, green: 0.88, blue: 0.80)
        case .gray:        return Color(white: 0.48)
        case .black:       return Color(white: 0.14)
        }
    }

    var plateBackground: LinearGradient {
        switch self {
        case .white:
            return LinearGradient(
                colors: [Color(white: 0.965), Color(white: 0.905)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .lightAlmond:
            return LinearGradient(
                colors: [Color(red: 0.94, green: 0.90, blue: 0.82), Color(red: 0.88, green: 0.83, blue: 0.74)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .gray:
            return LinearGradient(
                colors: [Color(white: 0.54), Color(white: 0.44)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .black:
            return LinearGradient(
                colors: [Color(white: 0.175), Color(white: 0.115)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    var insertBackground: Color {
        switch self {
        case .white:       return Color(white: 0.885)
        case .lightAlmond: return Color(red: 0.86, green: 0.81, blue: 0.72)
        case .gray:        return Color(white: 0.41)
        case .black:       return Color(white: 0.105)
        }
    }

    var bezelGroove: Color {
        switch self {
        case .white:       return Color.black.opacity(0.20)
        case .lightAlmond: return Color.black.opacity(0.22)
        case .gray:        return Color.black.opacity(0.38)
        case .black:       return Color.black.opacity(0.65)
        }
    }

    var buttonFill: LinearGradient {
        switch self {
        case .white:
            return LinearGradient(
                colors: [Color(white: 0.995), Color(white: 0.935)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .lightAlmond:
            return LinearGradient(
                colors: [Color(red: 0.97, green: 0.93, blue: 0.86), Color(red: 0.91, green: 0.86, blue: 0.77)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .gray:
            return LinearGradient(
                colors: [Color(white: 0.58), Color(white: 0.48)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .black:
            return LinearGradient(
                colors: [Color(white: 0.235), Color(white: 0.175)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    var buttonSelectedFill: LinearGradient {
        switch self {
        case .white, .lightAlmond:
            return LinearGradient(
                colors: [Color(red: 0.87, green: 0.96, blue: 1.0), Color(red: 0.78, green: 0.92, blue: 0.99)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .gray:
            return LinearGradient(
                colors: [Color(red: 0.30, green: 0.49, blue: 0.58), Color(red: 0.24, green: 0.42, blue: 0.51)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .black:
            return LinearGradient(
                colors: [Color(red: 0.10, green: 0.28, blue: 0.36), Color(red: 0.07, green: 0.21, blue: 0.28)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    var textColor: Color {
        switch self {
        case .white, .lightAlmond: return Color(white: 0.16)
        case .gray:                return Color(white: 0.96)
        case .black:               return Color(white: 0.92)
        }
    }

    var plateBorder: Color {
        switch self {
        case .white, .lightAlmond: return Color.white.opacity(0.90)
        case .gray:                return Color.white.opacity(0.28)
        case .black:               return Color.white.opacity(0.14)
        }
    }

    var subtleDivider: Color {
        switch self {
        case .white, .lightAlmond: return Color.black.opacity(0.15)
        case .gray:                return Color.black.opacity(0.25)
        case .black:               return Color.white.opacity(0.12)
        }
    }

    var isLightSurface: Bool {
        self == .white || self == .lightAlmond
    }
}

/// Renders just the true-to-scale interactive physical Lutron wallplate mockup
/// (`2.94" × 4.69"` Claro plate, `1.31" × 2.63"` Decora opening, `1.28" × 2.60"` Pico).
struct KeypadFaceplateView: View {
    @Environment(AppState.self) private var appState
    let keypad: LutronKeypadDevice
    @State private var lastTapButtonHref: String?
    @State private var lastTapAt: Date = .distantPast

    // Exact Lutron true-to-scale proportions: 46 pt per physical inch
    private let ptPerInch: CGFloat = 46.0
    private var plateWidth: CGFloat { 2.94 * ptPerInch }       // 135.2 pt
    private var plateHeight: CGFloat { 4.69 * ptPerInch }      // 215.7 pt
    private var openingWidth: CGFloat { 1.31 * ptPerInch }     // 60.3 pt
    private var openingHeight: CGFloat { 2.63 * ptPerInch }    // 121.0 pt
    private var picoWidth: CGFloat { 1.28 * ptPerInch }        // 58.9 pt
    private var picoHeight: CGFloat { 2.60 * ptPerInch }       // 119.6 pt

    private var finish: FaceplateFinish {
        appState.finish(for: keypad.href)
    }

    private var hardwareFamily: HardwareFamily {
        let dtype = keypad.deviceType.lowercased()
        let model = (keypad.modelNumber ?? "").uppercased()
        if keypad.isWallDimmer && !keypad.isPrimaryKeypad {
            return dtype.contains("switch") ? .maestroSwitch : .maestroDimmer
        }
        if dtype.contains("sunnata") || model.hasPrefix("RRST") {
            return .sunnata3RL
        }
        if dtype.contains("pico3buttonraiselower") || model.contains("3BRL") {
            return .pico3BRL
        }
        if dtype.contains("pico4button") || model.contains("4B") {
            return .pico4B
        }
        if dtype.contains("pico2button") || model.contains("2B") {
            return .pico2B
        }
        if dtype.contains("seetouch") {
            if model.contains("6B") || keypad.programmedButtons.count > 3 {
                return .seeTouch6BRL
            }
            return .seeTouch3BSRL
        }
        return .generic
    }

    enum HardwareFamily {
        case sunnata3RL
        case seeTouch3BSRL
        case seeTouch6BRL
        case pico3BRL
        case pico4B
        case pico2B
        case maestroDimmer
        case maestroSwitch
        case generic

        var friendlyName: String {
            switch self {
            case .sunnata3RL:    return "Sunnata 3-Btn"
            case .seeTouch3BSRL: return "seeTouch 3-Btn"
            case .seeTouch6BRL:  return "seeTouch 6-Btn"
            case .pico3BRL:      return "Pico 3-Btn + R/L"
            case .pico4B:        return "Pico 4-Btn"
            case .pico2B:        return "Pico 2-Btn"
            case .maestroDimmer: return "Maestro Dimmer"
            case .maestroSwitch: return "Maestro Switch"
            case .generic:       return "Lutron Keypad"
            }
        }

        var isPico: Bool {
            switch self {
            case .pico3BRL, .pico4B, .pico2B: return true
            default: return false
            }
        }
    }

    private func button(number: Int) -> LutronButton? {
        keypad.buttons.first { $0.buttonNumber == number }
    }

    var hardwareFriendlyName: String {
        let isHybrid = keypad.deviceType.lowercased().contains("hybrid") || !keypad.localZoneHrefs.isEmpty
        switch hardwareFamily {
        case .sunnata3RL:    return isHybrid ? "Sunnata Hybrid Keypad" : "Sunnata 3-Btn Keypad"
        case .seeTouch3BSRL: return isHybrid ? "seeTouch Hybrid Keypad" : "seeTouch 3-Btn Keypad"
        case .seeTouch6BRL:  return isHybrid ? "seeTouch 6-Btn Hybrid" : "seeTouch 6-Btn Keypad"
        case .pico3BRL:      return "Pico 3-Btn + R/L"
        case .pico4B:        return "Pico 4-Btn Remote"
        case .pico2B:        return "Pico 2-Btn Remote"
        case .maestroDimmer: return "Maestro Wall Dimmer"
        case .maestroSwitch: return "Maestro Wall Switch"
        case .generic:       return "Lutron Keypad"
        }
    }

    var body: some View {
        let innerW = hardwareFamily.isPico ? picoWidth : openingWidth
        let innerH = hardwareFamily.isPico ? picoHeight : openingHeight

        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(finish.plateBackground)
                .frame(width: plateWidth, height: plateHeight)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(finish.plateBorder, lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.42), radius: 10, y: 4)

            // Exact Decora/Claro inner cutout (1.31" × 2.63")
            ZStack {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(finish.insertBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .stroke(finish.bezelGroove, lineWidth: 1.0)
                    )

                hardwareInnerLayout(width: innerW - 3, height: innerH - 3)
                    .padding(1.5)
            }
            .frame(width: innerW, height: innerH)

            // Subtle Lutron embossed wordmark
            VStack {
                Spacer()
                Text("LUTRON")
                    .font(.system(size: 5, weight: .semibold))
                    .tracking(1.6)
                    .foregroundStyle(finish.isLightSurface ? Color.black.opacity(0.20) : Color.white.opacity(0.22))
                    .padding(.bottom, 12)
            }
            .frame(width: plateWidth, height: plateHeight)
            .allowsHitTesting(false)
        }
        .help("True-to-scale 2.94\" × 4.69\" · Click any button to edit · Double-click to press")
    }

    // MARK: - Model-Specific True-Scale Layouts

    @ViewBuilder
    private func hardwareInnerLayout(width: CGFloat, height: CGFloat) -> some View {
        switch hardwareFamily {
        case .sunnata3RL:
            sunnata3RLLayout(height: height)
        case .seeTouch3BSRL:
            seeTouch3BSRLLayout(height: height)
        case .seeTouch6BRL:
            seeTouch6BRLLayout(height: height)
        case .pico3BRL:
            pico3BRLLayout(height: height)
        case .pico4B:
            pico4BLayout(height: height)
        case .pico2B:
            pico2BLayout(height: height)
        case .maestroDimmer:
            maestroDimmerLayout(height: height, isSwitchOnly: false)
        case .maestroSwitch:
            maestroDimmerLayout(height: height, isSwitchOnly: true)
        case .generic:
            genericLayout(height: height)
        }
    }

    /// Lutron Maestro PRO wall dimmer / switch (1.31" × 2.63" Decora opening):
    /// Left vertical LED level indicator + main tap paddle + right slim ▲/▼ rocker (for dimmers).
    private func maestroDimmerLayout(height: CGFloat, isSwitchOnly: Bool) -> some View {
        let primaryLoad = keypad.localZoneHrefs.first
        let level = primaryLoad.flatMap { appState.zoneLevels[$0] } ?? 0
        let litDots = isSwitchOnly ? (level > 0 ? 1 : 0) : Int(round(Double(level) / 100.0 * 7.0))

        return VStack(spacing: 2) {
            HStack(spacing: 2) {
                // Main Maestro tap paddle with vertical LED strip on left edge
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2.0, style: .continuous)
                        .fill(finish.buttonFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: 2.0, style: .continuous)
                                .stroke(finish.subtleDivider, lineWidth: 0.65)
                        )

                    if isSwitchOnly {
                        Circle()
                            .fill(level > 0 ? Color.green : Color.secondary.opacity(0.35))
                            .frame(width: 3.5, height: 3.5)
                            .padding(.leading, 4)
                    } else {
                        VStack(spacing: 3) {
                            ForEach((1...7).reversed(), id: \.self) { step in
                                Circle()
                                    .fill(step <= litDots ? Color.green : finish.subtleDivider)
                                    .frame(width: 2.4, height: 2.4)
                            }
                        }
                        .padding(.leading, 3.5)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {
                    if let zh = primaryLoad {
                        appState.toggleZone(zh)
                    }
                }
                .help("Tap to toggle light")

                // Slim vertical ▲/▼ rocker on the right (dimmers only)
                if !isSwitchOnly {
                    VStack(spacing: 1.5) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(finish.buttonFill)
                                .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(finish.subtleDivider, lineWidth: 0.55))
                            Image(systemName: "chevron.up")
                                .font(.system(size: 6, weight: .bold))
                                .foregroundStyle(finish.textColor.opacity(0.65))
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let zh = primaryLoad {
                                let cur = appState.zoneLevels[zh] ?? 0
                                appState.setLiveZoneLevel(zh, level: min(100, cur + 15), immediate: true)
                            }
                        }

                        ZStack {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(finish.buttonFill)
                                .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(finish.subtleDivider, lineWidth: 0.55))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 6, weight: .bold))
                                .foregroundStyle(finish.textColor.opacity(0.65))
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let zh = primaryLoad {
                                let cur = appState.zoneLevels[zh] ?? 0
                                appState.setLiveZoneLevel(zh, level: max(0, cur - 15), immediate: true)
                            }
                        }
                    }
                    .frame(width: 11)
                }
            }
            .frame(height: height - 6)

            // FASS service switch tab
            Capsule()
                .fill(finish.subtleDivider)
                .frame(width: 16, height: 1.8)
        }
        .padding(.horizontal, 1.5)
    }

    private func sunnata3RLLayout(height: CGFloat) -> some View {
        let gap: CGFloat = 1.2
        let fassH: CGFloat = 3
        let rlH = (height - fassH - gap * 4) * 0.21
        let btnH = (height - fassH - rlH - gap * 4) / 3.0

        return VStack(spacing: gap) {
            ForEach([1, 2, 3], id: \.self) { num in
                if let btn = button(number: num) {
                    faceplateButton(btn: btn, height: btnH, style: .sunnata)
                }
            }
            raiseLowerSplitBar(lowerBtn: button(number: 18), raiseBtn: button(number: 19), height: rlH)
            Capsule()
                .fill(finish.subtleDivider)
                .frame(width: 18, height: 1.5)
                .padding(.top, 0.5)
        }
    }

    private func seeTouch3BSRLLayout(height: CGFloat) -> some View {
        let btnH = height * 0.155
        let spacerH = height * 0.095
        let rlH = height * 0.145

        return VStack(spacing: 0) {
            Spacer(minLength: 2)
            if let b1 = button(number: 1) {
                faceplateButton(btn: b1, height: btnH, style: .seeTouch)
            }
            Spacer().frame(height: spacerH)
            if let b3 = button(number: 3) {
                faceplateButton(btn: b3, height: btnH, style: .seeTouch)
            }
            Spacer().frame(height: spacerH)
            if let b5 = button(number: 5) {
                faceplateButton(btn: b5, height: btnH, style: .seeTouch)
            }
            Spacer(minLength: spacerH * 0.75)
            raiseLowerSplitBar(lowerBtn: button(number: 18), raiseBtn: button(number: 19), height: rlH)
            Spacer(minLength: 1.5)
        }
        .padding(.horizontal, 1.5)
    }

    private func seeTouch6BRLLayout(height: CGFloat) -> some View {
        let gap: CGFloat = 1.5
        let rlH = height * 0.145
        let btnH = (height - rlH - gap * 7 - 3) / 6.0

        return VStack(spacing: gap) {
            ForEach([1, 2, 3, 4, 5, 6], id: \.self) { num in
                if let btn = button(number: num) {
                    faceplateButton(btn: btn, height: btnH, style: .seeTouchCompact)
                }
            }
            Spacer(minLength: 1)
            raiseLowerSplitBar(lowerBtn: button(number: 18), raiseBtn: button(number: 19), height: rlH)
        }
        .padding(.horizontal, 1.5)
        .padding(.vertical, 1)
    }

    private func pico3BRLLayout(height: CGFloat) -> some View {
        let gap: CGFloat = 1.5
        let usable = height - gap * 4
        let endH = usable * 0.245
        let arrowH = usable * 0.165
        let favH = usable * 0.18

        return VStack(spacing: gap) {
            if let onBtn = button(number: 0) {
                faceplateButton(btn: onBtn, height: endH, style: .picoIcon("sun.max.fill"))
            }
            if let raiseBtn = button(number: 3) {
                faceplateButton(btn: raiseBtn, height: arrowH, style: .picoArrow("chevron.up"))
            }
            if let favBtn = button(number: 1) {
                picoFavoriteCircle(btn: favBtn, height: favH)
            }
            if let lowerBtn = button(number: 4) {
                faceplateButton(btn: lowerBtn, height: arrowH, style: .picoArrow("chevron.down"))
            }
            if let offBtn = button(number: 2) {
                faceplateButton(btn: offBtn, height: endH, style: .picoIcon("lightbulb"))
            }
        }
    }

    private func pico4BLayout(height: CGFloat) -> some View {
        let gap: CGFloat = 1.5
        let btnH = (height - gap * 3) / 4.0
        return VStack(spacing: gap) {
            ForEach([1, 2, 3, 4], id: \.self) { num in
                if let btn = button(number: num) {
                    faceplateButton(btn: btn, height: btnH, style: .picoText)
                }
            }
        }
    }

    private func pico2BLayout(height: CGFloat) -> some View {
        let gap: CGFloat = 2.0
        let btnH = (height - gap) / 2.0
        return VStack(spacing: gap) {
            if let onBtn = button(number: 0) {
                faceplateButton(btn: onBtn, height: btnH, style: .picoIcon("sun.max.fill"))
            }
            if let offBtn = button(number: 2) {
                faceplateButton(btn: offBtn, height: btnH, style: .picoIcon("lightbulb"))
            }
        }
    }

    private func genericLayout(height: CGFloat) -> some View {
        let btns = Array(keypad.programmedButtons.prefix(6))
        let gap: CGFloat = 2.0
        let h = max(14, (height - gap * CGFloat(max(0, btns.count - 1))) / CGFloat(max(1, btns.count)))
        return VStack(spacing: gap) {
            ForEach(btns) { btn in
                faceplateButton(btn: btn, height: h, style: .seeTouch)
            }
        }
    }

    // MARK: - Individual Physical Button Rendering

    private enum ButtonVisualStyle {
        case sunnata
        case seeTouch
        case seeTouchCompact
        case picoText
        case picoIcon(String)
        case picoArrow(String)
    }

    private func faceplateButton(btn: LutronButton, height: CGFloat, style: ButtonVisualStyle) -> some View {
        let isSelected = appState.selectedButtonHref == btn.href
        let isPressedLive = appState.lastPressedButtonHref == btn.href
        let syncState = appState.syncState(for: btn.href, slot: .primary)
        let ledColor = buttonLEDColor(syncState: syncState, isSelected: isSelected, isPressed: isPressedLive)
        let engStyle = appState.engravingStyle(for: btn.href, keypad: keypad)
        let spec = LutronEngravingSpec.forKeypad(keypad)
        let engText = btn.engraving.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasText = !engText.isEmpty
        let effectiveAlign = spec.effectiveAlignments(hasText: hasText, hasIcon: engStyle.icon != nil)
        let align = effectiveAlign.contains(engStyle.alignment) ? engStyle.alignment : (effectiveAlign.first ?? .left)

        return ZStack {
            RoundedRectangle(cornerRadius: 1.8, style: .continuous)
                .fill(isSelected ? finish.buttonSelectedFill : finish.buttonFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 1.8, style: .continuous)
                        .stroke(
                            isPressedLive ? Color.cyan : (isSelected ? Color.cyan : finish.subtleDivider),
                            lineWidth: (isSelected || isPressedLive) ? 1.4 : 0.55
                        )
                )

            switch style {
            case .sunnata:
                HStack(spacing: 3.0) {
                    Capsule()
                        .fill(ledColor)
                        .frame(width: 1.8, height: min(14, height * 0.50))
                        .shadow(color: ledColor.opacity(0.8), radius: 2)
                    engravingLabelContent(
                        text: engText,
                        icon: engStyle.icon,
                        fontName: spec.fontName,
                        fontSize: engText.contains("\n") ? 5.6 : 6.5,
                        maxLines: 2,
                        alignment: align
                    )
                }
                .padding(.horizontal, 3.5)

            case .seeTouch:
                HStack(spacing: 3.0) {
                    Circle()
                        .fill(ledColor)
                        .frame(width: 2.8, height: 2.8)
                        .shadow(color: ledColor.opacity(0.85), radius: 1.5)
                    engravingLabelContent(
                        text: engText,
                        icon: engStyle.icon,
                        fontName: spec.fontName,
                        fontSize: 6.5,
                        maxLines: 1,
                        alignment: align
                    )
                }
                .padding(.horizontal, 3.5)

            case .seeTouchCompact:
                HStack(spacing: 2.5) {
                    Circle()
                        .fill(ledColor)
                        .frame(width: 2.4, height: 2.4)
                    engravingLabelContent(
                        text: engText,
                        icon: engStyle.icon,
                        fontName: spec.fontName,
                        fontSize: 5.8,
                        maxLines: 1,
                        alignment: align
                    )
                }
                .padding(.horizontal, 3.0)

            case .picoText:
                HStack(spacing: 2.0) {
                    if syncState.behaviorId != nil {
                        Circle()
                            .fill(ledColor)
                            .frame(width: 3.0, height: 3.0)
                    }
                    engravingLabelContent(
                        text: engText,
                        icon: engStyle.icon,
                        fontName: spec.fontName,
                        fontSize: engText.contains("\n") ? 5.6 : 6.5,
                        maxLines: 2,
                        alignment: align
                    )
                }
                .padding(.horizontal, 3.5)

            case .picoIcon(let symbol):
                if hasText || engStyle.icon != nil {
                    engravingLabelContent(
                        text: engText,
                        icon: engStyle.icon,
                        fontName: spec.fontName,
                        fontSize: 6.5,
                        maxLines: 2,
                        alignment: align
                    )
                    .padding(.horizontal, 3.5)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: height > 40 ? 11 : 8, weight: .medium))
                        .foregroundStyle(finish.textColor.opacity(0.85))
                }

            case .picoArrow(let symbol):
                Image(systemName: symbol)
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(finish.textColor.opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .contentShape(Rectangle())
        .onHover { isOver in
            guard btn.primaryPresetHref != nil else { return }
            if isOver {
                appState.previewButtonHref = btn.href
                appState.previewSlot = .primary
            } else if appState.previewButtonHref == btn.href {
                appState.previewButtonHref = nil
            }
        }
        .onTapGesture {
            let now = Date()
            let isDoubleClick = (lastTapButtonHref == btn.href) && (now.timeIntervalSince(lastTapAt) < 0.45)
            lastTapButtonHref = btn.href
            lastTapAt = now

            if isDoubleClick {
                appState.pressButtonLive(btn.href)
                lastTapButtonHref = nil
            } else if btn.primaryPresetHref != nil {
                appState.selectedButtonHref = btn.href
                appState.selectedSlot = .primary
            } else {
                appState.pressButtonLive(btn.href)
            }
        }
    }

    /// Renders true-to-spec Lutron text/icon layout (and renders genuinely blank when text & icon are empty!).
    @ViewBuilder
    private func engravingLabelContent(
        text: String,
        icon: LutronEngravingIcon?,
        fontName: String,
        fontSize: CGFloat,
        maxLines: Int,
        alignment: EngravingAlignment
    ) -> some View {
        let hasText = !text.isEmpty
        if hasText, let icon {
            // Lutron rule: text left-justified, icon right-justified
            HStack(spacing: 2) {
                Text(text)
                    .font(.custom(fontName, size: fontSize))
                    .foregroundStyle(finish.textColor)
                    .lineLimit(1)
                Spacer(minLength: 1)
                Image(systemName: icon.symbol)
                    .font(.system(size: fontSize + 0.8, weight: .medium))
                    .foregroundStyle(finish.textColor)
            }
            .frame(maxWidth: .infinity)
        } else if let icon {
            Image(systemName: icon.symbol)
                .font(.system(size: fontSize + 1.6, weight: .medium))
                .foregroundStyle(finish.textColor)
                .frame(maxWidth: .infinity, alignment: .center)
        } else if hasText {
            Text(text)
                .font(.custom(fontName, size: fontSize))
                .foregroundStyle(finish.textColor)
                .multilineTextAlignment(alignment.textAlignment)
                .lineLimit(maxLines)
                .frame(maxWidth: .infinity, alignment: alignment.frameAlignment)
        } else {
            // Genuinely blank button face!
            Spacer(minLength: 0)
        }
    }

    private func picoFavoriteCircle(btn: LutronButton, height: CGFloat) -> some View {
        let isSelected = appState.selectedButtonHref == btn.href
        let isPressedLive = appState.lastPressedButtonHref == btn.href
        let syncState = appState.syncState(for: btn.href, slot: .primary)
        let dotColor = buttonLEDColor(syncState: syncState, isSelected: isSelected, isPressed: isPressedLive)
        let dia = min(17, height - 2)

        return ZStack {
            Circle()
                .fill(isSelected ? finish.buttonSelectedFill : finish.buttonFill)
                .frame(width: dia, height: dia)
                .overlay(
                    Circle().stroke(
                        (isSelected || isPressedLive) ? Color.cyan : finish.subtleDivider,
                        lineWidth: (isSelected || isPressedLive) ? 1.4 : 0.7
                    )
                )
            Circle()
                .fill(syncState.behaviorId != nil ? dotColor : finish.textColor.opacity(0.45))
                .frame(width: 4.5, height: 4.5)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .contentShape(Circle())
        .onHover { isOver in
            guard btn.primaryPresetHref != nil else { return }
            if isOver {
                appState.previewButtonHref = btn.href
                appState.previewSlot = .primary
            } else if appState.previewButtonHref == btn.href {
                appState.previewButtonHref = nil
            }
        }
        .onTapGesture {
            let now = Date()
            let isDoubleClick = (lastTapButtonHref == btn.href) && (now.timeIntervalSince(lastTapAt) < 0.45)
            lastTapButtonHref = btn.href
            lastTapAt = now
            if isDoubleClick {
                appState.pressButtonLive(btn.href)
                lastTapButtonHref = nil
            } else {
                appState.selectedButtonHref = btn.href
                appState.selectedSlot = .primary
            }
        }
        .help("\(btn.displayLabel) (Favorite button)")
    }

    private func raiseLowerSplitBar(lowerBtn: LutronButton?, raiseBtn: LutronButton?, height: CGFloat) -> some View {
        HStack(spacing: 1.2) {
            ZStack {
                RoundedRectangle(cornerRadius: 1.8, style: .continuous)
                    .fill(finish.buttonFill)
                    .overlay(RoundedRectangle(cornerRadius: 1.8).stroke(finish.subtleDivider, lineWidth: 0.55))
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(finish.textColor.opacity(0.75))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                if let b = lowerBtn { appState.pressButtonLive(b.href) }
            }
            .help("Lower")

            ZStack {
                RoundedRectangle(cornerRadius: 1.8, style: .continuous)
                    .fill(finish.buttonFill)
                    .overlay(RoundedRectangle(cornerRadius: 1.8).stroke(finish.subtleDivider, lineWidth: 0.55))
                Image(systemName: "chevron.up")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(finish.textColor.opacity(0.75))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                if let b = raiseBtn { appState.pressButtonLive(b.href) }
            }
            .help("Raise")
        }
        .frame(height: height)
    }

    private func buttonLEDColor(syncState: ButtonSyncState, isSelected: Bool, isPressed: Bool) -> Color {
        if isPressed { return .cyan }
        switch syncState {
        case .drifted:
            return .orange
        case .inSync(let behId):
            return appState.behaviorById[behId]?.swiftColor ?? .purple
        case .unlinked:
            return isSelected ? .cyan : Color.green.opacity(0.55)
        }
    }
}
