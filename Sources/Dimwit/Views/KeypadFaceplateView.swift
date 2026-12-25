import SwiftUI

enum FaceplateFinish: String, CaseIterable, Identifiable {
    case white = "White"
    case whiteGray = "White / Gray"
    case lightAlmond = "Light Almond"
    case gray = "Gray"
    case black = "Black"

    var id: String { rawValue }

    var swatchColor: LinearGradient {
        switch self {
        case .white:
            return LinearGradient(colors: [Color(white: 0.94), Color(white: 0.94)], startPoint: .top, endPoint: .bottom)
        case .whiteGray:
            return LinearGradient(
                stops: [
                    .init(color: Color(white: 0.96), location: 0.0),
                    .init(color: Color(white: 0.96), location: 0.5),
                    .init(color: Color(white: 0.48), location: 0.5),
                    .init(color: Color(white: 0.48), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .lightAlmond:
            return LinearGradient(colors: [Color(red: 0.92, green: 0.88, blue: 0.80), Color(red: 0.92, green: 0.88, blue: 0.80)], startPoint: .top, endPoint: .bottom)
        case .gray:
            return LinearGradient(colors: [Color(white: 0.48), Color(white: 0.48)], startPoint: .top, endPoint: .bottom)
        case .black:
            return LinearGradient(colors: [Color(white: 0.14), Color(white: 0.14)], startPoint: .top, endPoint: .bottom)
        }
    }

    var plateBackground: LinearGradient {
        switch self {
        case .white, .whiteGray:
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
        case .white, .whiteGray: return Color(white: 0.885)
        case .lightAlmond:       return Color(red: 0.86, green: 0.81, blue: 0.72)
        case .gray:              return Color(white: 0.41)
        case .black:             return Color(white: 0.105)
        }
    }

    var bezelGroove: Color {
        switch self {
        case .white, .whiteGray: return Color.black.opacity(0.20)
        case .lightAlmond:       return Color.black.opacity(0.22)
        case .gray:              return Color.black.opacity(0.38)
        case .black:             return Color.black.opacity(0.65)
        }
    }

    var buttonFill: LinearGradient {
        switch self {
        case .white, .whiteGray:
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

    /// Lutron GWG accent gray fill for the Favorite & Off buttons on White/Gray Pico remotes.
    var picoAccentGrayFill: LinearGradient {
        LinearGradient(
            colors: [Color(white: 0.54), Color(white: 0.46)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var buttonSelectedFill: LinearGradient {
        switch self {
        case .white, .whiteGray, .lightAlmond:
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
        case .white, .whiteGray, .lightAlmond: return Color(white: 0.16)
        case .gray:                            return Color(white: 0.96)
        case .black:                           return Color(white: 0.92)
        }
    }

    var plateBorder: Color {
        switch self {
        case .white, .whiteGray, .lightAlmond: return Color.white.opacity(0.90)
        case .gray:                            return Color.white.opacity(0.28)
        case .black:                           return Color.white.opacity(0.14)
        }
    }

    var subtleDivider: Color {
        switch self {
        case .white, .whiteGray, .lightAlmond: return Color.black.opacity(0.15)
        case .gray:                            return Color.black.opacity(0.25)
        case .black:                           return Color.white.opacity(0.12)
        }
    }

    var isLightSurface: Bool {
        self == .white || self == .whiteGray || self == .lightAlmond
    }
}

/// Renders just the true-to-scale interactive physical Lutron wallplate mockup
/// (`2.94" × 4.69"` Claro plate, `1.31" × 2.63"` Decora opening, `1.28" × 2.60"` Pico).
struct KeypadFaceplateView: View {
    @Environment(AppState.self) private var appState
    let keypad: LutronKeypadDevice
    var embeddedInMultiGang: Bool = false
    var ptPerInch: CGFloat = 53.0
    var sharedFinishOverride: FaceplateFinish? = nil
    @State private var lastTapButtonHref: String?
    @State private var lastTapAt: Date = .distantPast

    // Exact Lutron true-to-scale proportions (default 46 pt per physical inch)
    private var plateWidth: CGFloat { 2.94 * ptPerInch }       // 135.2 pt at 46
    private var plateHeight: CGFloat { 4.69 * ptPerInch }      // 215.7 pt at 46
    private var openingWidth: CGFloat { 1.31 * ptPerInch }     // 60.3 pt at 46
    private var openingHeight: CGFloat { 2.63 * ptPerInch }    // 121.0 pt at 46
    private var picoWidth: CGFloat { 1.28 * ptPerInch }        // 58.9 pt at 46
    private var picoHeight: CGFloat { 2.60 * ptPerInch }       // 119.6 pt at 46

    private var finish: FaceplateFinish {
        sharedFinishOverride ?? appState.finish(for: keypad.href)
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

        if embeddedInMultiGang {
            // Just the Decora/Claro cutout insert, ready to sit inside MultiGangWallplateView!
            if hardwareFamily.isPico {
                // Real Pico sits in its own crisp outer white/colored shell inside the wallplate opening!
                ZStack {
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(finish.plateBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .stroke(Color.black.opacity(0.26), lineWidth: 0.9).allowsHitTesting(false)
                        )
                    picoShellContent(width: innerW, height: innerH)
                }
                .frame(width: innerW, height: innerH)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(finish.insertBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .stroke(finish.bezelGroove, lineWidth: 1.0).allowsHitTesting(false)
                        )

                    hardwareInnerLayout(width: innerW - 3, height: innerH - 3)
                        .padding(1.5)
                }
                .frame(width: innerW, height: innerH)
            }
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(finish.plateBackground)
                    .frame(width: plateWidth, height: plateHeight)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(finish.plateBorder, lineWidth: 1).allowsHitTesting(false)
                    )
                    .shadow(color: .black.opacity(0.42), radius: 10, y: 4)

                // Exact Decora/Claro inner cutout (1.31" × 2.63")
                if hardwareFamily.isPico {
                    ZStack {
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .fill(finish.plateBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                    .stroke(finish.bezelGroove, lineWidth: 1.0).allowsHitTesting(false)
                            )
                        picoShellContent(width: innerW, height: innerH)
                    }
                    .frame(width: innerW, height: innerH)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(finish.insertBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .stroke(finish.bezelGroove, lineWidth: 1.0).allowsHitTesting(false)
                            )

                        hardwareInnerLayout(width: innerW - 3, height: innerH - 3)
                            .padding(1.5)
                    }
                    .frame(width: innerW, height: innerH)
                }

                // Subtle Lutron embossed wordmark (non-Pico Claro plates)
                if !hardwareFamily.isPico {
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
            }
            .help("True-to-scale 2.94\" × 4.69\" · Click any button to edit · Double-click to press")
        }
    }

    /// Authentic Lutron Pico inner shell with left-margin status LED pinhole and inset buttons!
    private func picoShellContent(width: CGFloat, height: CGFloat) -> some View {
        let isPressedAny = appState.lastPressedKeypadHref == keypad.href
        let leftMargin = max(5.5, width * 0.14)
        let rightMargin = max(3.5, width * 0.08)
        let vertMargin = max(4.0, height * 0.045)
        let btnW = max(16, width - leftMargin - rightMargin)
        let btnH = max(24, height - vertMargin * 2)

        return ZStack(alignment: .topLeading) {
            // Tiny dark LED pinhole in upper-left white Pico bezel (lights green on press)
            Circle()
                .fill(isPressedAny ? Color.green : Color(white: 0.22))
                .frame(width: 2.6, height: 2.6)
                .shadow(color: isPressedAny ? Color.green : .clear, radius: 2)
                .padding(.top, vertMargin + 4)
                .padding(.leading, (leftMargin - 2.6) / 2.0)
                .allowsHitTesting(false)

            hardwareInnerLayout(width: btnW, height: btnH)
                .frame(width: btnW, height: btnH)
                .padding(.leading, leftMargin)
                .padding(.top, vertMargin)
        }
        .frame(width: width, height: height, alignment: .topLeading)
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
                                .stroke(finish.subtleDivider, lineWidth: 0.65).allowsHitTesting(false)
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
                    if embeddedInMultiGang && appState.selection != .keypad(keypad.href) {
                        appState.selection = .keypad(keypad.href)
                        appState.selectedButtonHref = nil
                    } else if let zh = primaryLoad {
                        appState.toggleZone(zh)
                    }
                }
                .help(embeddedInMultiGang ? "Click to select dimmer · Click again to toggle light" : "Tap to toggle light")

                // Slim vertical ▲/▼ rocker on the right (dimmers only)
                if !isSwitchOnly {
                    VStack(spacing: 1.5) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(finish.buttonFill)
                                .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(finish.subtleDivider, lineWidth: 0.55).allowsHitTesting(false))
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
                                .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(finish.subtleDivider, lineWidth: 0.55).allowsHitTesting(false))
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

    /// Authentic Lutron Lighting Pico 3-Button with Raise/Lower (PJ2-3BRL-GWG-L01 / GWH-L01):
    /// Top-left radiant lightbulb (On), bottom-left -> top-right diagonal Raise (△) / Lower (▽)
    /// hugging the centered circular Favorite button, and top-left plain lightbulb + LUTRON (Off).
    private func pico3BRLLayout(height: CGFloat) -> some View {
        let gap: CGFloat = 2.4
        let endH = height * 0.255
        let middleH = height - endH * 2 - gap * 2
        let favDia = min(middleH * 0.44, picoWidth * 0.42)
        let notchRadius = favDia / 2.0 + 1.6
        let isTwoToneGray = (finish == .whiteGray)

        return VStack(spacing: gap) {
            // 1. Top Button (On — radiant lightbulb top-left, White on GWG)
            if let onBtn = button(number: 0) {
                picoLightEndButton(
                    btn: onBtn,
                    height: endH,
                    symbol: "lightbulb.max",
                    useAccentGray: false,
                    showLutronMark: false
                )
            }

            // 2-4. Center Diagonal Cluster: Upper-Left Raise △ (White) + Round Favorite (Gray) + Lower-Right Lower ▽ (Gray)
            ZStack {
                if let raiseBtn = button(number: 3) {
                    picoDiagonalArrowButton(
                        btn: raiseBtn,
                        isUpperLeft: true,
                        notchRadius: notchRadius,
                        useAccentGray: false
                    )
                }
                if let lowerBtn = button(number: 4) {
                    picoDiagonalArrowButton(
                        btn: lowerBtn,
                        isUpperLeft: false,
                        notchRadius: notchRadius,
                        useAccentGray: isTwoToneGray
                    )
                }
                if let favBtn = button(number: 1) {
                    picoFavoriteCircle(btn: favBtn, diameter: favDia, useAccentGray: isTwoToneGray)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: middleH)

            // 5. Bottom Button (Off — plain lightbulb top-left + LUTRON bottom-left, Gray on GWG)
            if let offBtn = button(number: 2) {
                picoLightEndButton(
                    btn: offBtn,
                    height: endH,
                    symbol: "lightbulb",
                    useAccentGray: isTwoToneGray,
                    showLutronMark: true
                )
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
        let gap: CGFloat = 2.4
        let btnH = (height - gap) / 2.0
        let isTwoToneGray = (finish == .whiteGray)
        return VStack(spacing: gap) {
            if let onBtn = button(number: 0) {
                picoLightEndButton(btn: onBtn, height: btnH, symbol: "lightbulb.max", useAccentGray: false, showLutronMark: false)
            }
            if let offBtn = button(number: 2) {
                picoLightEndButton(btn: offBtn, height: btnH, symbol: "lightbulb", useAccentGray: isTwoToneGray, showLutronMark: true)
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
                        ).allowsHitTesting(false)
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
                appState.selection = .keypad(keypad.href)
                appState.selectedButtonHref = btn.href
                appState.selectedSlot = .primary
                appState.pressButtonLive(btn.href)
                lastTapButtonHref = nil
            } else if btn.primaryPresetHref != nil {
                appState.selection = .keypad(keypad.href)
                appState.selectedButtonHref = btn.href
                appState.selectedSlot = .primary
            } else {
                appState.selection = .keypad(keypad.href)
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

    /// Top/Bottom Lutron L01 Lighting Pico button: top-left radiant bulb (On) or plain bulb + LUTRON (Off).
    private func picoLightEndButton(
        btn: LutronButton,
        height: CGFloat,
        symbol: String,
        useAccentGray: Bool,
        showLutronMark: Bool
    ) -> some View {
        let isSelected = appState.selectedButtonHref == btn.href
        let isPressedLive = appState.lastPressedButtonHref == btn.href
        let fillGradient: LinearGradient = isSelected
            ? finish.buttonSelectedFill
            : (useAccentGray ? finish.picoAccentGrayFill : finish.buttonFill)
        let iconColor: Color = isSelected
            ? finish.textColor.opacity(0.78)
            : (useAccentGray ? Color.white.opacity(0.80) : Color(white: 0.54))
        let strokeColor: Color = (isSelected || isPressedLive) ? Color.cyan : finish.subtleDivider
        let iconFontSize = max(8.5, min(11.5, height * 0.30))

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(fillGradient)
                .overlay(
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .stroke(strokeColor, lineWidth: (isSelected || isPressedLive) ? 1.5 : 0.65).allowsHitTesting(false)
                )

            Image(systemName: symbol)
                .font(.system(size: iconFontSize, weight: .light))
                .foregroundStyle(iconColor)
                .padding(.top, max(3.5, height * 0.12))
                .padding(.leading, 4.5)

            if showLutronMark {
                VStack {
                    Spacer()
                    HStack {
                        Text("LUTRON")
                            .font(.system(size: max(4.0, ptPerInch * 0.088), weight: .bold))
                            .tracking(0.5)
                            .foregroundStyle(useAccentGray && !isSelected ? Color.white.opacity(0.68) : finish.textColor.opacity(0.38))
                            .padding(.leading, 4.5)
                            .padding(.bottom, 3)
                        Spacer()
                    }
                }
                .allowsHitTesting(false)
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
            handleButtonTap(btn)
        }
    }

    /// Iconic diagonal Raise (△ upper-left) or Lower (▽ lower-right) Pico button hugging the round Favorite button.
    private func picoDiagonalArrowButton(
        btn: LutronButton,
        isUpperLeft: Bool,
        notchRadius: CGFloat,
        useAccentGray: Bool
    ) -> some View {
        let isSelected = appState.selectedButtonHref == btn.href
        let isPressedLive = appState.lastPressedButtonHref == btn.href
        let shape = PicoDiagonalButtonShape(isUpperLeft: isUpperLeft, notchRadius: notchRadius)
        let fillGrad: LinearGradient = isSelected
            ? finish.buttonSelectedFill
            : (useAccentGray ? finish.picoAccentGrayFill : finish.buttonFill)
        let iconColor: Color = isSelected
            ? finish.textColor.opacity(0.78)
            : (useAccentGray ? Color.white.opacity(0.82) : Color(white: 0.56))
        let strokeColor: Color = (isSelected || isPressedLive) ? Color.cyan : finish.subtleDivider

        return ZStack(alignment: isUpperLeft ? .topLeading : .bottomTrailing) {
            shape
                .fill(fillGrad)
                .overlay(shape.stroke(strokeColor, lineWidth: (isSelected || isPressedLive) ? 1.4 : 0.65).allowsHitTesting(false))

            PicoOutlineTriangle(pointingUp: isUpperLeft)
                .stroke(iconColor, style: StrokeStyle(lineWidth: 1.0, lineJoin: .round))
                .frame(width: 7.5, height: 6.5)
                .padding(.top, isUpperLeft ? 6 : 0)
                .padding(.leading, isUpperLeft ? 6.5 : 0)
                .padding(.bottom, isUpperLeft ? 0 : 6)
                .padding(.trailing, isUpperLeft ? 0 : 6.5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(shape)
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
            handleButtonTap(btn)
        }
        .help(isUpperLeft ? "Raise (Brighten)" : "Lower (Dim)")
    }

    private func handleButtonTap(_ btn: LutronButton) {
        let now = Date()
        let isDoubleClick = (lastTapButtonHref == btn.href) && (now.timeIntervalSince(lastTapAt) < 0.45)
        lastTapButtonHref = btn.href
        lastTapAt = now
        if isDoubleClick {
            appState.selection = .keypad(keypad.href)
            appState.selectedButtonHref = btn.href
            appState.selectedSlot = .primary
            appState.pressButtonLive(btn.href)
            lastTapButtonHref = nil
        } else if btn.primaryPresetHref != nil {
            appState.selection = .keypad(keypad.href)
            appState.selectedButtonHref = btn.href
            appState.selectedSlot = .primary
        } else {
            appState.selection = .keypad(keypad.href)
            appState.pressButtonLive(btn.href)
        }
    }

    private func picoFavoriteCircle(btn: LutronButton, diameter: CGFloat, useAccentGray: Bool) -> some View {
        let isSelected = appState.selectedButtonHref == btn.href
        let isPressedLive = appState.lastPressedButtonHref == btn.href
        let syncState = appState.syncState(for: btn.href, slot: .primary)
        let dotColor = buttonLEDColor(syncState: syncState, isSelected: isSelected, isPressed: isPressedLive)
        let fillGrad = isSelected
            ? finish.buttonSelectedFill
            : (useAccentGray ? finish.picoAccentGrayFill : finish.buttonFill)

        return ZStack {
            Circle()
                .fill(fillGrad)
                .frame(width: diameter, height: diameter)
                .overlay(
                    Circle().stroke(
                        (isSelected || isPressedLive) ? Color.cyan : finish.subtleDivider,
                        lineWidth: (isSelected || isPressedLive) ? 1.6 : 0.75
                    ).allowsHitTesting(false)
                )
                .shadow(color: Color.black.opacity(0.18), radius: 1.5, y: 0.7)
            if syncState.behaviorId != nil {
                Circle()
                    .fill(dotColor)
                    .frame(width: 4.5, height: 4.5)
            }
        }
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
            handleButtonTap(btn)
        }
        .help("\(btn.displayLabel) (Favorite preset button)")
    }

    private func raiseLowerSplitBar(lowerBtn: LutronButton?, raiseBtn: LutronButton?, height: CGFloat) -> some View {
        HStack(spacing: 1.2) {
            ZStack {
                RoundedRectangle(cornerRadius: 1.8, style: .continuous)
                    .fill(finish.buttonFill)
                    .overlay(RoundedRectangle(cornerRadius: 1.8).stroke(finish.subtleDivider, lineWidth: 0.55).allowsHitTesting(false))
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
                    .overlay(RoundedRectangle(cornerRadius: 1.8).stroke(finish.subtleDivider, lineWidth: 0.55).allowsHitTesting(false))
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

// MARK: - True-to-Scale Visual Multi-Gang Claro Wallplate (Drag & Drop to Reorder!)

struct MultiGangWallplateView: View {
    @Environment(AppState.self) private var appState
    let devices: [LutronKeypadDevice]
    let selectedHref: String

    @State private var dropTargetHref: String?
    @State private var selectedPassiveId: UUID?

    private var slots: [AppState.WallboxDisplaySlot] {
        appState.orderedWallboxSlots(for: devices)
    }

    /// Shared outer Claro wallplate finish (uses the first hardwired/non-Pico device's finish so a
    /// Gray wallplate can hold Gray Maestros AND a White/Gray Pico cleanly, just like real life!).
    private var finish: FaceplateFinish {
        if let primary = devices.first(where: { !$0.deviceType.lowercased().contains("pico") }) {
            return appState.finish(for: primary.href)
        }
        if let first = devices.first { return appState.finish(for: first.href) }
        return .white
    }

    /// Auto-scales exact Lutron Claro multi-gang physical inches to fit cleanly in the Inspector width (~352 pt).
    private var ptPerInch: CGFloat {
        let n = max(1, slots.count)
        let totalInches = 1.63 + 1.31 * CGFloat(n) + 0.50 * CGFloat(max(0, n - 1))
        let maxW: CGFloat = 352
        return min(50.0, maxW / totalInches)
    }

    private var plateHeight: CGFloat { 4.69 * ptPerInch }
    private var gangGap: CGFloat { 0.50 * ptPerInch }
    private var sidePad: CGFloat { 0.815 * ptPerInch }

    var body: some View {
        let count = max(1, slots.count)
        let plateW = sidePad * 2 + (1.31 * ptPerInch) * CGFloat(count) + gangGap * CGFloat(max(0, count - 1))
        let selectedPassive = appState.passiveSlots(for: devices).first { $0.id == selectedPassiveId }

        VStack(spacing: 8) {
            // Physical Claro Multi-Gang Wallplate (RF devices + wired 3-way companions + blank plates!)
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(finish.plateBackground)
                    .frame(width: plateW, height: plateHeight)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(finish.plateBorder, lineWidth: 1).allowsHitTesting(false)
                    )
                    .shadow(color: .black.opacity(0.42), radius: 10, y: 4)

                HStack(spacing: gangGap) {
                    ForEach(slots) { slot in
                        switch slot {
                        case .rf(let dev):
                            gangSlotView(dev)
                        case .passive(let pSlot):
                            passiveSlotView(pSlot)
                        }
                    }
                }

                // Embossed Lutron mark centered along bottom edge
                VStack {
                    Spacer()
                    Text("LUTRON")
                        .font(.system(size: max(4.5, ptPerInch * 0.115), weight: .semibold))
                        .tracking(1.6)
                        .foregroundStyle(finish.isLightSurface ? Color.black.opacity(0.20) : Color.white.opacity(0.22))
                        .padding(.bottom, max(7, ptPerInch * 0.24))
                }
                .frame(width: plateW, height: plateHeight)
                .allowsHitTesting(false)
            }

            // Compact slot captions right underneath (aligned with each gang!)
            HStack(spacing: 5) {
                ForEach(Array(slots.enumerated()), id: \.element.id) { idx, slot in
                    switch slot {
                    case .rf(let dev):
                        slotCaptionChip(dev, index: idx)
                    case .passive(let pSlot):
                        passiveCaptionChip(pSlot, index: idx)
                    }
                }
            }
            .frame(maxWidth: max(plateW, 280))

            // Inline editor when a passive slot (3-way companion or blank plate) is clicked!
            if let p = selectedPassive {
                passiveSlotEditorCard(p)
            } else {
                Text("Click any switch or slot to inspect · Drag RF slots to match your wall")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func passiveSlotView(_ slot: PassiveWallboxSlot) -> some View {
        let w = 1.31 * ptPerInch
        let h = 2.63 * ptPerInch
        let isSelected = selectedPassiveId == slot.id
        let isCompanion = slot.kind == .wiredCompanion
        let ringColor: Color = isSelected ? (isCompanion ? .green : .amberAccent) : .clear

        ZStack {
            if isCompanion {
                // Authentic Lutron Maestro RD-RD Wired Companion Dimmer (paddle + rocker, NO LED dots!)
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(finish.insertBackground)
                    .frame(width: w, height: h)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .stroke(finish.bezelGroove, lineWidth: 0.9).allowsHitTesting(false)
                    )

                // Recessed paddle + slim right-side raise/lower rocker (no LED holes on left!)
                HStack(spacing: max(1.5, w * 0.04)) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(finish.buttonFill)
                        .frame(width: w * 0.64, height: h * 0.80)
                        .overlay(
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .stroke(finish.bezelGroove, lineWidth: 0.7).allowsHitTesting(false)
                        )
                        .overlay(alignment: .bottom) {
                            Text("3-WAY")
                                .font(.system(size: max(5.5, ptPerInch * 0.13), weight: .bold, design: .rounded))
                                .foregroundStyle(finish.isLightSurface ? Color.black.opacity(0.32) : Color.white.opacity(0.38))
                                .padding(.bottom, max(3, h * 0.05))
                        }

                    // Slim Maestro raise/lower rocker bar on right
                    VStack(spacing: 1) {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(finish.buttonFill)
                            .overlay(RoundedRectangle(cornerRadius: 1).stroke(finish.bezelGroove, lineWidth: 0.6).allowsHitTesting(false))
                        RoundedRectangle(cornerRadius: 1)
                            .fill(finish.buttonFill)
                            .overlay(RoundedRectangle(cornerRadius: 1).stroke(finish.bezelGroove, lineWidth: 0.6).allowsHitTesting(false))
                    }
                    .frame(width: max(3.5, w * 0.13), height: h * 0.42)
                }
            } else {
                // Authentic Lutron Claro Blank Plate Insert
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(finish.buttonFill)
                    .frame(width: w, height: h)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .stroke(finish.bezelGroove, lineWidth: 1.0).allowsHitTesting(false)
                    )
                    .shadow(color: .black.opacity(0.14), radius: 1, y: 0.5)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .stroke(ringColor, lineWidth: isSelected ? 2.0 : 0)
                .padding(-2.5)
                .allowsHitTesting(false)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedPassiveId = (selectedPassiveId == slot.id) ? nil : slot.id
        }
        .help(isCompanion ? "Wired 3-Way Maestro Companion (RD-RD) · Click to edit wired load or position" : "Blank Claro Filler Plate · Click to edit label or position")
    }

    @ViewBuilder
    private func passiveCaptionChip(_ slot: PassiveWallboxSlot, index: Int) -> some View {
        let isSelected = selectedPassiveId == slot.id
        let isCompanion = slot.kind == .wiredCompanion
        let accent: Color = isCompanion ? .green : .secondary
        let caption: String = {
            if isCompanion, let tz = slot.targetZoneHref, let z = appState.zoneByHref[tz] {
                return slot.label.isEmpty ? z.name : slot.label
            }
            return slot.label.isEmpty ? (isCompanion ? "3-Way" : "Blank") : slot.label
        }()
        let bgColor: Color = isSelected ? (isCompanion ? Color.green.opacity(0.22) : Color.white.opacity(0.14)) : Color.white.opacity(0.035)
        let strokeColor: Color = isSelected ? accent : Color.white.opacity(0.08)

        HStack(spacing: 3) {
            Image(systemName: isCompanion ? "bolt.horizontal.fill" : "rectangle.dashed")
                .font(.system(size: 7.5))
                .foregroundStyle(isCompanion ? Color.green.opacity(0.85) : Color.secondary)
            Text(caption)
                .font(.system(size: 9.5, weight: isSelected ? .bold : .medium))
                .foregroundStyle(isCompanion ? Color.primary : Color.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 5)
        .padding(.vertical, 4)
        .background(bgColor, in: RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(strokeColor, style: isCompanion ? StrokeStyle(lineWidth: 1, dash: [3, 2]) : StrokeStyle(lineWidth: 1)).allowsHitTesting(false)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedPassiveId = (selectedPassiveId == slot.id) ? nil : slot.id
        }
        .help("Slot \(index + 1): \(slot.kind.rawValue) (\(caption)) · Click to edit")
    }

    @ViewBuilder
    private func passiveSlotEditorCard(_ slot: PassiveWallboxSlot) -> some View {
        let isCompanion = slot.kind == .wiredCompanion
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: isCompanion ? "bolt.horizontal.fill" : "rectangle.dashed")
                    .font(.caption)
                    .foregroundStyle(isCompanion ? .green : .secondary)
                Text(slot.kind.rawValue)
                    .font(.caption.bold())
                Spacer()
                Button {
                    appState.movePassiveSlot(slot.id, delta: -1, in: devices)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption2.bold())
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(slot.slotIndex <= 0)
                .help("Move slot left")

                Button {
                    appState.movePassiveSlot(slot.id, delta: 1, in: devices)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption2.bold())
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(slot.slotIndex >= slots.count - 1)
                .help("Move slot right")

                Button(role: .destructive) {
                    selectedPassiveId = nil
                    appState.removePassiveSlot(slot.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Remove passive slot")
            }

            HStack(spacing: 6) {
                Text("Label:")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                TextField("e.g. Entry or Blank", text: Binding(
                    get: { slot.label },
                    set: { newVal in
                        var copy = slot
                        copy.label = newVal
                        appState.updatePassiveSlot(copy)
                    }
                ))
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .font(.caption)
            }

            if isCompanion {
                HStack(spacing: 6) {
                    Text("Wired to:")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Picker("", selection: Binding(
                        get: { slot.targetZoneHref ?? "" },
                        set: { newHref in
                            var copy = slot
                            copy.targetZoneHref = newHref.isEmpty ? nil : newHref
                            appState.updatePassiveSlot(copy)
                        }
                    )) {
                        Text("Unassigned").tag("")
                        ForEach(appState.zones) { z in
                            Text("\(appState.roomName(for: z)) · \(z.name)").tag(z.href)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)

                    if let tz = slot.targetZoneHref, appState.zoneByHref[tz] != nil {
                        Button {
                            appState.selection = .zone(appState.primaryZoneHref(for: tz))
                        } label: {
                            Image(systemName: "arrow.up.right.square")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .help("Open wired load in Inspector")
                    }
                }
            }
        }
        .padding(8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(isCompanion ? Color.green.opacity(0.35) : Color.white.opacity(0.12), lineWidth: 1).allowsHitTesting(false))
    }

    @ViewBuilder
    private func gangSlotView(_ dev: LutronKeypadDevice) -> some View {
        let isSelected = dev.href == selectedHref
        let isDropTarget = dropTargetHref == dev.href
        let isKp = dev.isPrimaryKeypad && !dev.isOccupancySensor
        let ringColor: Color = isDropTarget ? .amberAccent : (isSelected ? (isKp ? .cyan : .green) : .clear)

        KeypadFaceplateView(
            keypad: dev,
            embeddedInMultiGang: true,
            ptPerInch: ptPerInch,
            sharedFinishOverride: nil
        )
        .overlay(
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .stroke(ringColor, lineWidth: isDropTarget ? 2.5 : (isSelected ? 2.0 : 0))
                .padding(-2.5)
                .allowsHitTesting(false)
        )
        .draggable(dev.href)
        .dropDestination(for: String.self) { items, _ in
            guard let sourceHref = items.first, sourceHref != dev.href else { return false }
            withAnimation(.snappy(duration: 0.2)) {
                appState.reorderWallbox(sourceHref: sourceHref, onto: dev.href)
            }
            dropTargetHref = nil
            return true
        } isTargeted: { targeted in
            dropTargetHref = targeted ? dev.href : (dropTargetHref == dev.href ? nil : dropTargetHref)
        }
    }

    @ViewBuilder
    private func slotCaptionChip(_ dev: LutronKeypadDevice, index: Int) -> some View {
        let isSelected = dev.href == selectedHref
        let isDropTarget = dropTargetHref == dev.href
        let isKp = dev.isPrimaryKeypad && !dev.isOccupancySensor
        let accent: Color = isKp ? .cyan : .green
        let shortCaption: String = {
            if !isKp, let firstLoad = dev.localZoneHrefs.first, let z = appState.zoneByHref[firstLoad] {
                return z.name
            }
            return appState.displayName(for: dev)
        }()
        let bgColor: Color = isDropTarget ? Color.amberAccent.opacity(0.24) : (isSelected ? accent.opacity(0.22) : Color.white.opacity(0.05))
        let strokeColor: Color = isDropTarget ? Color.amberAccent : (isSelected ? accent : Color.white.opacity(0.09))

        HStack(spacing: 3) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 7.5))
                .foregroundStyle(.tertiary)
            Circle()
                .fill(accent)
                .frame(width: 5, height: 5)
            Text(shortCaption)
                .font(.system(size: 9.5, weight: isSelected ? .bold : .medium))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 5)
        .padding(.vertical, 4)
        .background(bgColor, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(strokeColor, lineWidth: 1).allowsHitTesting(false))
        .contentShape(Rectangle())
        .onTapGesture {
            selectedPassiveId = nil
            appState.selection = .keypad(dev.href)
            appState.selectedButtonHref = dev.programmedButtons.first?.href
        }
        .draggable(dev.href)
        .dropDestination(for: String.self) { items, _ in
            guard let sourceHref = items.first, sourceHref != dev.href else { return false }
            withAnimation(.snappy(duration: 0.2)) {
                appState.reorderWallbox(sourceHref: sourceHref, onto: dev.href)
            }
            dropTargetHref = nil
            return true
        } isTargeted: { targeted in
            dropTargetHref = targeted ? dev.href : (dropTargetHref == dev.href ? nil : dropTargetHref)
        }
        .help("Slot \(index + 1): \(shortCaption) · Click to select · Drag onto another slot to reorder")
    }
}

/// Exact diagonal Raise (upper-left) / Lower (lower-right) button silhouette for Lutron PJ2-3BRL-GWG Pico,
/// split cleanly along the bottom-left -> top-right diagonal and hugging the centered round Favorite button.
private struct PicoDiagonalButtonShape: Shape {
    let isUpperLeft: Bool
    let notchRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let seam: CGFloat = 1.1
        let cx = rect.midX
        let cy = rect.midY
        let r = min(notchRadius, min(rect.width, rect.height) * 0.44)
        let angleTR = atan2(rect.minY - cy, rect.maxX - cx)   // ~ -45 deg (top-right)
        let angleBL = atan2(rect.maxY - cy, rect.minX - cx)   // ~ +135 deg (bottom-left)

        let pTR = CGPoint(x: cx + r * cos(angleTR), y: cy + r * sin(angleTR))
        let pBL = CGPoint(x: cx + r * cos(angleBL), y: cy + r * sin(angleBL))

        var p = Path()
        if isUpperLeft {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX - seam, y: rect.minY))
            p.addLine(to: pTR)
            p.addArc(
                center: CGPoint(x: cx, y: cy),
                radius: r,
                startAngle: .radians(angleTR),
                endAngle: .radians(angleBL),
                clockwise: true
            )
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - seam))
            p.closeSubpath()
        } else {
            p.move(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX + seam, y: rect.maxY))
            p.addLine(to: pBL)
            p.addArc(
                center: CGPoint(x: cx, y: cy),
                radius: r,
                startAngle: .radians(angleBL),
                endAngle: .radians(angleTR),
                clockwise: true
            )
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + seam))
            p.closeSubpath()
        }
        return p
    }
}

/// Crisp Lutron outlined triangle (△ for Raise, ▽ for Lower).
private struct PicoOutlineTriangle: Shape {
    let pointingUp: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if pointingUp {
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}
