import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Clean, single-purpose Photo & Location Note popover for any light, dimmer, keypad, or sensor.
struct EntityMediaCard: View {
    @Environment(AppState.self) private var appState
    let entityKey: String
    let entityTitle: String

    @State private var isDropTargeted = false
    @State private var noteDraft = ""
    @State private var isEditingNote = false

    var body: some View {
        let _ = appState.mediaVersion
        let media = appState.media(for: entityKey)
        let photoImg = appState.mediaStore.image(named: media.photoFilename)
            ?? appState.mediaStore.image(named: media.illustrationFilename)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Photo & Location Note", systemImage: "camera.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if photoImg != nil {
                    Button {
                        appState.lightboxRequest = LightboxRequest(
                            entityKey: entityKey,
                            title: entityTitle,
                            startWithPhoto: true
                        )
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Expand full size")
                }
            }

            // Photo preview / drag-and-drop zone
            ZStack {
                if let nsImg = photoImg {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 165)
                        .overlay {
                            Image(nsImage: nsImg)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .allowsHitTesting(false)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .contentShape(RoundedRectangle(cornerRadius: 9))
                        .overlay(alignment: .bottomTrailing) {
                            HStack(spacing: 5) {
                                Button {
                                    pickAndSavePhoto()
                                } label: {
                                    Label("Replace", systemImage: "photo.badge.arrow.down")
                                        .font(.caption2)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.black.opacity(0.75))
                                .controlSize(.mini)

                                Button(role: .destructive) {
                                    appState.removeMediaImage(for: entityKey, isIllustration: false)
                                    appState.removeMediaImage(for: entityKey, isIllustration: true)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption2)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                            .padding(6)
                        }
                        .onTapGesture {
                            appState.lightboxRequest = LightboxRequest(
                                entityKey: entityKey,
                                title: entityTitle,
                                startWithPhoto: true
                            )
                        }
                } else {
                    VStack(spacing: 7) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.title3)
                            .foregroundStyle(isDropTargeted ? Color.cyan : Color.secondary)
                        Text("Drop photo here")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Button("Choose Photo…") {
                            pickAndSavePhoto()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 120)
                    .background(
                        isDropTargeted ? Color.cyan.opacity(0.12) : Color.white.opacity(0.03),
                        in: RoundedRectangle(cornerRadius: 9)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(
                                isDropTargeted ? Color.cyan : Color.white.opacity(0.14),
                                style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                            ).allowsHitTesting(false)
                    )
                }
            }
            .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers: providers)
            }

            // Location Note (e.g., "East wall, 6' high" or "Hidden behind mirror")
            if isEditingNote {
                HStack(spacing: 5) {
                    TextField("e.g. Ceiling over island, East wall sconce…", text: $noteDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        .onSubmit {
                            appState.setLocationNote(for: entityKey, note: noteDraft)
                            isEditingNote = false
                        }
                    Button("Save") {
                        appState.setLocationNote(for: entityKey, note: noteDraft)
                        isEditingNote = false
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "scope")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if media.locationNote.isEmpty {
                        Text("Add location note (wall / ceiling / hidden)…")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    } else {
                        Text(media.locationNote)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "pencil")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
                .onTapGesture {
                    noteDraft = media.locationNote
                    isEditingNote = true
                }
            }
        }
    }

    private func pickAndSavePhoto() {
        guard let url = appState.mediaStore.pickImageFile(title: "Choose Photo") else { return }
        appState.uploadPhoto(for: entityKey, from: url)
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            var fileURL: URL?
            if let data = item as? Data {
                fileURL = URL(dataRepresentation: data, relativeTo: nil)
            } else if let url = item as? URL {
                fileURL = url
            }
            guard let url = fileURL else { return }
            Task { @MainActor in
                appState.uploadPhoto(for: entityKey, from: url)
            }
        }
        return true
    }
}

/// Full-screen Lightbox sheet to view an attached photo at full size.
struct MediaLightboxSheet: View {
    @Environment(AppState.self) private var appState
    let request: LightboxRequest

    var body: some View {
        let media = appState.media(for: request.entityKey)
        let activeImg = appState.mediaStore.image(named: media.photoFilename)
            ?? appState.mediaStore.image(named: media.illustrationFilename)

        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(request.title)
                        .font(.headline)
                    if !media.locationNote.isEmpty {
                        Text(media.locationNote)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Close") {
                    appState.lightboxRequest = nil
                }
                .keyboardShortcut(.escape, modifiers: [])
            }

            if let img = activeImg {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 780, maxHeight: 560)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(radius: 14)
            } else {
                Text("No photo attached.")
                    .foregroundStyle(.secondary)
                    .frame(width: 400, height: 240)
            }
        }
        .padding(20)
        .frame(minWidth: 560, minHeight: 420)
    }
}
