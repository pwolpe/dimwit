import AppKit
import Foundation
import UniformTypeIdentifiers

/// High-speed local image store + RAM cache for real photos and simplified architectural illustrations.
/// Stores all user media inside ~/Library/Application Support/Dimwit/media/ (portable & open-source friendly).
@MainActor
final class MediaStore {
    let mediaDirectory: URL
    private let cache = NSCache<NSString, NSImage>()

    init(appSupportDir: URL) {
        self.mediaDirectory = appSupportDir.appendingPathComponent("media", isDirectory: true)
        try? FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        cache.countLimit = 200
    }

    func image(named filename: String?) -> NSImage? {
        guard let filename, !filename.isEmpty else { return nil }
        if let cached = cache.object(forKey: filename as NSString) {
            return cached
        }
        let url = mediaDirectory.appendingPathComponent(filename)
        guard let img = NSImage(contentsOf: url) else { return nil }
        cache.setObject(img, forKey: filename as NSString)
        return img
    }

    /// Save an uploaded image (auto-resized to max 1400px on longest edge for blazing-fast load & crisp retina detail).
    func saveImage(_ sourceImage: NSImage, prefix: String, preserveAlpha: Bool) -> String? {
        let resized = resizeIfNeeded(sourceImage, maxDimension: 1400)
        guard let tiff = resized.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }

        let safePrefix = prefix
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let stamp = UUID().uuidString.prefix(8)
        let ext = preserveAlpha ? "png" : "jpg"
        let filename = "\(safePrefix)_\(stamp).\(ext)"
        let dstURL = mediaDirectory.appendingPathComponent(filename)

        let data: Data?
        if preserveAlpha {
            data = rep.representation(using: .png, properties: [:])
        } else {
            data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.86])
        }
        guard let data else { return nil }
        do {
            try data.write(to: dstURL, options: .atomic)
            cache.setObject(resized, forKey: filename as NSString)
            return filename
        } catch {
            return nil
        }
    }

    func saveImage(from fileURL: URL, prefix: String, preserveAlpha: Bool) -> String? {
        let accessed = fileURL.startAccessingSecurityScopedResource()
        defer { if accessed { fileURL.stopAccessingSecurityScopedResource() } }
        guard let img = NSImage(contentsOf: fileURL) else { return nil }
        return saveImage(img, prefix: prefix, preserveAlpha: preserveAlpha)
    }

    func deleteImage(named filename: String?) {
        guard let filename, !filename.isEmpty else { return }
        cache.removeObject(forKey: filename as NSString)
        let url = mediaDirectory.appendingPathComponent(filename)
        try? FileManager.default.removeItem(at: url)
    }

    func pickImageFile(title: String) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .png, .jpeg, .heic, .webP]
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func resizeIfNeeded(_ image: NSImage, maxDimension: CGFloat) -> NSImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let target = NSSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())

        let out = NSImage(size: target)
        out.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: target), from: NSRect(origin: .zero, size: size), operation: .copy, fraction: 1.0)
        out.unlockFocus()
        return out
    }
}
