import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Reusable visual guide card supporting both a clean Simplified Illustration AND the Real Photo,
/// with drag-and-drop upload, instant toggle, location notes, and a full-size Lightbox viewer.
struct EntityMediaCard: View {
    @Environment(AppState.self) private var appState
    let entityKey: String
    let entityTitle: String
    let defaultTab: MediaDisplayTab

    enum MediaDisplayTab: String, CaseIterable {
        case illustration = "Illustration"
        case photo = "Real Photo"
    }

    @State private var activeTab: MediaDisplayTab
    @State private var isDropTargeted = false
    @State private var noteDraft = ""
    @State private var isEditingNote = false

    init(entityKey: String, entityTitle: String, defaultTab: MediaDisplayTab = .illustration) {
        self.entityKey = entityKey
        self.entityTitle = entityTitle
        self.defaultTab = defaultTab
        self._activeTab = State(initialValue: defaultTab)
    }

    var body: some View {
        let _ = appState.mediaVersion
        let media = appState.media(for: entityKey)
        let illustrationImg = appState.mediaStore.image(named: media.illustrationFilename)
        let photoImg = appState.mediaStore.image(named: media.photoFilename)

        // Automatically pick whichever image exists if current tab is empty and the other is populated
        let displayImg: NSImage? = (activeTab == .illustration) ? illustrationImg : photoImg
        let isIllustrationTab = activeTab == .illustration

        VStack(alignment: .leading, spacing: 8) {
            // Header switcher: Illustration | Real Photo
            HStack(spacing: 6) {
                ForEach(MediaDisplayTab.allCases, id: \.self) { t in
                    let hasAsset = (t == .illustration) ? (illustrationImg != nil) : (photoImg != nil)
                    Button {
                        activeTab = t
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: t == .illustration ? "scribble.variable" : "camera.fill")
                                .font(.system(size: 10))
                            Text(t.rawValue)
                                .font(.caption2.weight(activeTab == t ? .semibold : .regular))
                            if hasAsset {
                                Circle()
                                    .fill(t == .illustration ? Color.cyan : Color.amberAccent)
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            activeTab == t ? Color.white.opacity(0.14) : Color.white.opacity(0.04),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                if displayImg != nil {
                    Button {
                        appState.lightboxRequest = LightboxRequest(
                            entityKey: entityKey,
                            title: entityTitle,
                            startWithPhoto: !isIllustrationTab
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

            // Visual preview / dropzone
            ZStack {
                if let nsImg = displayImg {
                    Image(nsImage: nsImg)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: 155)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .overlay(alignment: .bottomTrailing) {
                            HStack(spacing: 5) {
                                Button {
                                    pickAndSave(isIllustration: isIllustrationTab)
                                } label: {
                                    Label("Replace", systemImage: "photo.badge.arrow.down")
                                        .font(.caption2)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.black.opacity(0.75))
                                .controlSize(.mini)

                                Button(role: .destructive) {
                                    appState.removeMediaImage(for: entityKey, isIllustration: isIllustrationTab)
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
                                startWithPhoto: !isIllustrationTab
                            )
                        }
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: isIllustrationTab ? "wand.and.stars" : "camera.viewfinder")
                            .font(.title3)
                            .foregroundStyle(isDropTargeted ? Color.cyan : Color.secondary)
                        Text(isIllustrationTab
                             ? "Drop simplified illustration here"
                             : "Drop real photo here")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            Button(isIllustrationTab ? "Upload Illustration…" : "Upload Photo…") {
                                pickAndSave(isIllustration: isIllustrationTab)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)

                            if isIllustrationTab && photoImg != nil {
                                Button("View Real Photo") {
                                    activeTab = .photo
                                }
                                .buttonStyle(.borderless)
                                .font(.caption2)
                                .foregroundStyle(.amberAccent)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 102)
                    .background(
                        isDropTargeted ? Color.cyan.opacity(0.12) : Color.white.opacity(0.03),
                        in: RoundedRectangle(cornerRadius: 9)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(
                                isDropTargeted ? Color.cyan : Color.white.opacity(0.10),
                                style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                            )
                    )
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers: providers, isIllustration: isIllustrationTab)
            }

            // Location / Wall-Ceiling Note (e.g., "East wall, 6' high" or "Hidden behind mirror")
            HStack(spacing: 6) {
                Image(systemName: "location.north.line")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if isEditingNote {
                    TextField("e.g. Ceiling over island, East wall sconce, Behind mirror…", text: $noteDraft)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.mini)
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
                } else {
                    Text(media.locationNote.isEmpty ? "Add location note (wall / ceiling / hidden)…" : media.locationNote)
                        .font(.caption2)
                        .foregroundStyle(media.locationNote.isEmpty ? Color.secondary.opacity(0.65) : Color.secondary)
                        .lineLimit(2)
                    Spacer()
                    Image(systemName: "pencil")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
            .onTapGesture {
                if !isEditingNote {
                    noteDraft = media.locationNote
                    isEditingNote = true
                }
            }
        }
        .onAppear {
            if illustrationImg == nil && photoImg != nil {
                activeTab = .photo
            }
        }
    }

    private func pickAndSave(isIllustration: Bool) {
        let title = isIllustration ? "Choose Simplified Illustration" : "Choose Real Photo"
        guard let url = appState.mediaStore.pickImageFile(title: title) else { return }
        if isIllustration {
            appState.uploadIllustration(for: entityKey, from: url)
        } else {
            appState.uploadPhoto(for: entityKey, from: url)
        }
    }

    private func handleDrop(providers: [NSItemProvider], isIllustration: Bool) -> Bool {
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
                if isIllustration {
                    appState.uploadIllustration(for: entityKey, from: url)
                } else {
                    appState.uploadPhoto(for: entityKey, from: url)
                }
            }
        }
        return true
    }
}

/// Full-screen Lightbox sheet to inspect the Real Photo and Simplified Illustration side-by-side or full size.
struct MediaLightboxSheet: View {
    @Environment(AppState.self) private var appState
    let request: LightboxRequest

    @State private var showPhoto: Bool

    init(request: LightboxRequest) {
        self.request = request
        self._showPhoto = State(initialValue: request.startWithPhoto)
    }

    var body: some View {
        let media = appState.media(for: request.entityKey)
        let photoImg = appState.mediaStore.image(named: media.photoFilename)
        let illImg = appState.mediaStore.image(named: media.illustrationFilename)
        let activeImg = showPhoto ? (photoImg ?? illImg) : (illImg ?? photoImg)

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

                if photoImg != nil && illImg != nil {
                    Picker("", selection: $showPhoto) {
                        Text("Illustration").tag(false)
                        Text("Real Photo").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                }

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
                Text("No image attached.")
                    .foregroundStyle(.secondary)
                    .frame(width: 400, height: 240)
            }
        }
        .padding(20)
        .frame(minWidth: 560, minHeight: 420)
    }
}
