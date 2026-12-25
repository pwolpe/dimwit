import SwiftUI

/// Docked right-panel Photo Setup Wizard so the Floor Plan stays wide open in the center
/// while Gemini Vision identifies each messy photo (wallbox, finish color, duplicates)
/// and 1 click on the blueprint places the wallbox, saves the photo & finish, and auto-advances!
struct PhotoMapperInspectorView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        guard let session = appState.photoMapperSession else {
            return AnyView(EmptyView())
        }

        let currentItem = session.currentItem
        let selectedBox = currentItem?.selectedWallboxId.flatMap { appState.wallbox(byId: $0) }
        let leadIdentifiable = selectedBox?.devices.first { appState.canIdentifyDevice($0) }
        let isAlreadyPinned = selectedBox?.devices.contains { appState.userStore.keypadPins[$0.href] != nil } ?? false

        return AnyView(
            VStack(spacing: 0) {
                // Header
                HStack(spacing: 8) {
                    Image(systemName: "photo.stack.fill")
                        .foregroundStyle(.cyan)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Photo Setup")
                            .font(.headline)
                        Text("\(session.placedCount) placed · \(session.resolvedCount)/\(session.items.count) done")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Done") {
                        appState.cancelPhotoMapper()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.03))

                // Live Scan Progress Bar
                if session.isScanning {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            ProgressView().controlSize(.mini)
                            Text("Gemini Vision scanning \(session.scannedCount)/\(session.items.count)…")
                                .font(.caption2)
                                .foregroundStyle(.cyan)
                            Spacer()
                        }
                        ProgressView(value: Double(session.scannedCount), total: Double(max(1, session.items.count)))
                            .tint(.cyan)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.cyan.opacity(0.08))
                }

                Divider()

                if session.isLoadingPhotos {
                    VStack(spacing: 12) {
                        Spacer()
                        ProgressView()
                        Text("Loading photos…")
                            .font(.callout.weight(.medium))
                        Text("Generating fast thumbnails off the main thread")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else if let item = currentItem {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 11) {
                            // Unreadable / skipped note
                            if !session.skippedFiles.isEmpty {
                                Text("Skipped \(session.skippedFiles.count) unreadable file\(session.skippedFiles.count == 1 ? "" : "s"): \(session.skippedFiles.joined(separator: ", "))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .padding(7)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
                            }

                            if let err = session.errorMessage {
                                Text(err)
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                                    .padding(8)
                                    .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                            }

                            // Photo Counter + Filename + Outcome Badge
                            HStack {
                                Text("Photo \(session.currentIndex + 1) of \(session.items.count)")
                                    .font(.caption.bold())
                                Text("· \(item.filename)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Spacer()
                                outcomeBadge(item.outcome)
                            }

                            // Large Crisp Photo Preview
                            Image(nsImage: item.thumbnail)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: .infinity)
                                .frame(maxHeight: 225)
                                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.12), lineWidth: 1).allowsHitTesting(false))

                            // Duplicate Warning Banner
                            if let dupOf = item.duplicateOfFilename {
                                HStack(spacing: 8) {
                                    Image(systemName: "doc.on.doc.fill")
                                        .foregroundStyle(.orange)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("Possible duplicate of \(dupOf)")
                                            .font(.caption.bold())
                                            .foregroundStyle(.orange)
                                        Text("Looks like the same wallbox you already have.")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Skip") {
                                        appState.skipCurrentPhotoMapperItem(asDuplicate: true)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.orange)
                                    .controlSize(.mini)
                                }
                                .padding(9)
                                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.40), lineWidth: 1).allowsHitTesting(false))
                            }

                            // Non-Lutron Photo Warning
                            if item.status == .ready && !item.isLutronControl {
                                HStack(spacing: 8) {
                                    Image(systemName: "eye.slash")
                                        .foregroundStyle(.secondary)
                                    Text("Doesn't look like a Lutron switch or keypad.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button("Skip") {
                                        appState.skipCurrentPhotoMapperItem(asDuplicate: false)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                .padding(9)
                                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                            }

                            // Gemini Vision Match & Controls Card
                            matchCard(item: item, index: session.currentIndex, selectedBox: selectedBox, leadIdentifiable: leadIdentifiable)

                            // Clear Placement Call-to-Action!
                            if let box = selectedBox {
                                VStack(spacing: 7) {
                                    HStack(spacing: 8) {
                                        Image(systemName: "hand.point.up.left.fill")
                                            .foregroundStyle(.cyan)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("Click where **\(box.name)** lives on the Floor Plan")
                                                .font(.caption.weight(.semibold))
                                            Text("Pins \(box.devices.count == 1 ? "this control" : "all \(box.devices.count) ganged switches"), saves this photo & \(item.selectedFinish.rawValue) finish, and advances.")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.cyan.opacity(0.50), lineWidth: 1).allowsHitTesting(false))

                                    if isAlreadyPinned {
                                        Button("Already on Plan — Save Photo & Color Only") {
                                            appState.placeCurrentPhotoMapperItem(at: .zero, updatePin: false)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                        .frame(maxWidth: .infinity)
                                    }
                                }
                            }
                        }
                        .padding(13)
                    }
                }

                Divider()

                // Compact Filmstrip + Prev / Skip / Next Navigation
                VStack(spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(session.items.indices, id: \.self) { i in
                                filmstripTile(item: session.items[i], index: i, isCurrent: i == session.currentIndex)
                            }
                        }
                        .padding(.horizontal, 12)
                    }

                    HStack(spacing: 8) {
                        Button {
                            if var s = appState.photoMapperSession, s.currentIndex > 0 {
                                appState.stopLocate()
                                s.currentIndex -= 1
                                appState.photoMapperSession = s
                            }
                        } label: {
                            Label("Prev", systemImage: "chevron.left")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(session.currentIndex <= 0)

                        Spacer()

                        Button("Skip") {
                            appState.skipCurrentPhotoMapperItem(asDuplicate: false)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            if var s = appState.photoMapperSession, s.currentIndex + 1 < s.items.count {
                                appState.stopLocate()
                                s.currentIndex += 1
                                appState.photoMapperSession = s
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Text("Next")
                                Image(systemName: "chevron.right")
                            }
                            .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(session.currentIndex + 1 >= session.items.count)
                    }
                    .padding(.horizontal, 12)
                }
                .padding(.vertical, 9)
                .background(Color.white.opacity(0.03))
            }
            .background(Color(nsColor: .windowBackgroundColor))
        )
    }

    @ViewBuilder
    private func matchCard(
        item: PhotoMapperItem,
        index: Int,
        selectedBox: LutronWallbox?,
        leadIdentifiable: LutronKeypadDevice?
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                switch item.status {
                case .pending, .scanning:
                    ProgressView().controlSize(.mini)
                    Text("Analyzing photo…")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                case .failed(let msg):
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("Scan error — pick manually")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                        Text(msg)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                case .ready:
                    let badgeColor: Color = item.confidence == "high" ? .green : (item.confidence == "medium" ? .amberAccent : .secondary)
                    let badgeText = item.confidence == "high" ? "High Match" : (item.confidence == "medium" ? "Verify Match" : "Pick Wallbox")
                    Text(badgeText)
                        .font(.caption2.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.20), in: Capsule())
                        .foregroundStyle(badgeColor)
                    if item.gangCount > 1 {
                        Text("\(item.gangCount)-Gang")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            if !item.summary.isEmpty {
                Text(item.summary)
                    .font(.caption.weight(.medium))
            }
            if !item.reasoning.isEmpty {
                Text(item.reasoning)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            // Wallbox Selector + Flash Wall LEDs verification button!
            HStack(spacing: 6) {
                Menu {
                    if !item.candidateWallboxIds.isEmpty {
                        Section("Suggested Matches") {
                            ForEach(item.candidateWallboxIds, id: \.self) { wbId in
                                if let box = appState.wallbox(byId: wbId) {
                                    let rName = box.devices.first.map { appState.roomName(for: $0) } ?? box.areaName
                                    Button("\(rName) · \(box.name) (\(box.devices.count)g)") {
                                        setSelectedWallbox(wbId, at: index)
                                    }
                                }
                            }
                        }
                    }

                    let byRoom = Dictionary(grouping: appState.allWallboxes) { box in
                        box.devices.first.map { appState.roomName(for: $0) } ?? box.areaName
                    }
                    Section("All Wallboxes") {
                        ForEach(byRoom.keys.sorted(), id: \.self) { rName in
                            Menu(rName) {
                                ForEach(byRoom[rName] ?? []) { box in
                                    Button("\(box.name) (\(box.devices.count)g)") {
                                        setSelectedWallbox(box.id, at: index)
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    HStack {
                        if let box = selectedBox {
                            let rName = box.devices.first.map { appState.roomName(for: $0) } ?? box.areaName
                            Text("\(rName) · \(box.name)")
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        } else {
                            Text("Choose Wallbox…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                }
                .menuStyle(.borderlessButton)

                if let dev = leadIdentifiable {
                    let isFlashing = appState.isLocatingDevice(dev.href)
                    Button {
                        appState.toggleLocateDevice(dev)
                    } label: {
                        Image(systemName: isFlashing ? "stop.circle.fill" : "dot.radiowaves.left.and.right")
                            .font(.caption)
                            .foregroundStyle(isFlashing ? Color.cyan : Color.primary)
                    }
                    .buttonStyle(.bordered)
                    .tint(isFlashing ? .cyan : .secondary)
                    .controlSize(.small)
                    .help(isFlashing ? "Stop flashing wall LEDs" : "Flash this wallbox's physical LEDs to verify!")
                }
            }

            // Wallplate Finish Color Swatches
            HStack(spacing: 8) {
                Text("Finish:")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(FaceplateFinish.allCases) { f in
                    let isSelected = item.selectedFinish == f
                    let strokeCol: Color = isSelected ? .cyan : Color.white.opacity(0.28)
                    Button {
                        if var s = appState.photoMapperSession, index < s.items.count {
                            s.items[index].selectedFinish = f
                            appState.photoMapperSession = s
                        }
                    } label: {
                        Circle()
                            .fill(f.swatchColor)
                            .frame(width: 15, height: 15)
                            .overlay(Circle().stroke(strokeCol, lineWidth: isSelected ? 2.2 : 0.9).allowsHitTesting(false))
                    }
                    .buttonStyle(.plain)
                    .help(f.rawValue)
                }
                Text(item.selectedFinish.rawValue)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.09), lineWidth: 1).allowsHitTesting(false))
    }

    private func setSelectedWallbox(_ wbId: String, at index: Int) {
        appState.stopLocate()
        if var s = appState.photoMapperSession, index < s.items.count {
            s.items[index].selectedWallboxId = wbId
            appState.photoMapperSession = s
        }
    }

    @ViewBuilder
    private func outcomeBadge(_ outcome: PhotoMapOutcome) -> some View {
        switch outcome {
        case .unplaced:
            EmptyView()
        case .placed:
            Label("Placed", systemImage: "checkmark.circle.fill")
                .font(.caption2.bold())
                .foregroundStyle(.green)
        case .skipped:
            Text("Skipped")
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .ignoredDuplicate:
            Text("Duplicate")
                .font(.caption2)
                .foregroundStyle(.orange)
        }
    }

    private func filmstripTile(item: PhotoMapperItem, index: Int, isCurrent: Bool) -> some View {
        let borderColor: Color = {
            if isCurrent { return .cyan }
            if case .placed = item.outcome { return .green.opacity(0.8) }
            if item.duplicateOfFilename != nil { return .orange.opacity(0.75) }
            return Color.white.opacity(0.15)
        }()

        return ZStack(alignment: .topTrailing) {
            Color.clear
                .frame(width: 34, height: 34)
                .overlay {
                    Image(nsImage: item.thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .allowsHitTesting(false)
                }
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .contentShape(RoundedRectangle(cornerRadius: 5))
                .opacity(item.outcome == .skipped || item.outcome == .ignoredDuplicate ? 0.45 : 1.0)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(borderColor, lineWidth: isCurrent ? 2 : 1).allowsHitTesting(false))

            if case .placed = item.outcome {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.green)
                    .background(Color.black, in: Circle())
                    .offset(x: 3, y: -3)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if var s = appState.photoMapperSession {
                appState.stopLocate()
                s.currentIndex = index
                appState.photoMapperSession = s
            }
        }
    }
}
