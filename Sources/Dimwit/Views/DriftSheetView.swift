import SwiftUI

struct DriftSheetView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let sceneDrifts = appState.driftedPointers
        let mirrorDrifts = appState.driftedMirrorGroups

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Changes Made Outside Dimwit")
                        .font(.headline)
                    Text("A button or linked keypad was edited in the Lutron app or Designer. Choose which version to keep:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            if sceneDrifts.isEmpty && mirrorDrifts.isEmpty {
                HStack {
                    Spacer()
                    Label("Everything is in sync!", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Spacer()
                }
                .padding(.vertical, 24)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        // 1. Mirrored Keypad Drifts
                        ForEach(mirrorDrifts) { report in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Label(report.group.name, systemImage: "infinity")
                                        .font(.callout.bold())
                                        .foregroundStyle(.cyan)
                                    Spacer()
                                    Text("\(report.diffs.count) button\(report.diffs.count == 1 ? "" : "s") out of sync")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.orange)
                                }

                                Text("\(appState.displayName(for: report.referenceKeypad)) vs \(appState.displayName(for: report.driftedKeypad))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                ForEach(report.diffs.prefix(4)) { d in
                                    Text("• Button #\(d.buttonNumber): \"\(d.labelA)\" vs \"\(d.labelB)\" (\(d.zoneDiffs.count) light diff\(d.zoneDiffs.count == 1 ? "" : "s"))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                HStack(spacing: 8) {
                                    Button("Use \(appState.displayName(for: report.referenceKeypad))") {
                                        Task {
                                            let others = report.group.keypadHrefs
                                                .filter { $0 != report.referenceKeypad.href }
                                                .compactMap { appState.keypadByHref[$0] }
                                            await appState.syncKeypadTwinHardware(
                                                from: report.referenceKeypad,
                                                to: others,
                                                groupId: report.group.id
                                            )
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.cyan)
                                    .controlSize(.small)

                                    Button("Use \(appState.displayName(for: report.driftedKeypad))") {
                                        Task {
                                            let others = report.group.keypadHrefs
                                                .filter { $0 != report.driftedKeypad.href }
                                                .compactMap { appState.keypadByHref[$0] }
                                            await appState.syncKeypadTwinHardware(
                                                from: report.driftedKeypad,
                                                to: others,
                                                groupId: report.group.id
                                            )
                                        }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button("Unlink") {
                                        appState.unmirrorKeypad(report.driftedKeypad.href)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                            .padding(12)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.cyan.opacity(0.4), lineWidth: 1).allowsHitTesting(false))
                        }

                        // 2. Shared Scene Drifts
                        ForEach(sceneDrifts, id: \.pointer.id) { item in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("\(appState.roomName(for: item.keypad)) · \(appState.displayName(for: item.keypad)) — **\(item.button.displayLabel)**")
                                        .font(.callout)
                                    Spacer()
                                    Text(item.behavior.name)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(item.behavior.swiftColor.opacity(0.22), in: Capsule())
                                        .foregroundStyle(item.behavior.swiftColor)
                                }

                                ForEach(item.diffs, id: \.self) { diff in
                                    let zName = appState.zoneByHref[diff.zoneHref]?.displayName ?? diff.zoneHref
                                    HStack {
                                        Text(zName)
                                            .font(.caption)
                                        Spacer()
                                        Text("Linked: \(diff.expected ?? "—")")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                        Text("→")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                        Text("Wall: \(diff.actual ?? "—")")
                                            .font(.caption.bold().monospacedDigit())
                                            .foregroundStyle(.orange)
                                    }
                                }

                                HStack(spacing: 8) {
                                    Button("Restore Link on Button") {
                                        Task { await appState.resolveDriftPushClass(pointer: item.pointer) }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.orange)
                                    .controlSize(.small)

                                    Button("Update All Linked Buttons") {
                                        Task { await appState.resolveDriftPullToClass(pointer: item.pointer, syncSiblings: true) }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button("Unlink") {
                                        appState.breakLink(buttonHref: item.button.href, slot: item.pointer.slot)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                            .padding(12)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.orange.opacity(0.35), lineWidth: 1).allowsHitTesting(false))
                        }
                    }
                }
                .frame(maxHeight: 380)
            }

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 580)
    }
}
