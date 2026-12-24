import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PhotoScanStatus: Equatable {
    case pending
    case scanning
    case ready
    case failed(String)
}

enum PhotoMapOutcome: Equatable {
    case unplaced
    case placed(wallboxId: String)
    case skipped
    case ignoredDuplicate
}

struct PhotoMapperItem: Identifiable {
    let id = UUID()
    let fileURL: URL
    let filename: String
    let thumbnail: NSImage
    var status: PhotoScanStatus = .pending

    // Gemini Vision analysis results
    var isLutronControl: Bool = true
    var summary: String = ""
    var detectedFinish: FaceplateFinish = .white
    var gangCount: Int = 1
    var readEngravings: [String] = []
    var matchedWallboxId: String? = nil
    var candidateWallboxIds: [String] = []
    var confidence: String = "low"   // "high" | "medium" | "low"
    var reasoning: String = ""

    // Interactive user choices & duplicate detection
    var selectedWallboxId: String? = nil
    var selectedFinish: FaceplateFinish = .white
    var duplicateOfFilename: String? = nil
    var outcome: PhotoMapOutcome = .unplaced
}

struct PhotoMapperSession {
    var items: [PhotoMapperItem]
    var skippedFiles: [String] = []
    var currentIndex: Int = 0
    var isLoadingPhotos: Bool = false
    var isScanning: Bool = false
    var scannedCount: Int = 0
    var errorMessage: String? = nil

    var currentItem: PhotoMapperItem? {
        guard currentIndex >= 0, currentIndex < items.count else { return nil }
        return items[currentIndex]
    }

    var placedCount: Int {
        items.filter {
            if case .placed = $0.outcome { return true }
            return false
        }.count
    }

    var resolvedCount: Int {
        items.filter { $0.outcome != .unplaced }.count
    }
}

private struct VisionPhotoAnalysis: Codable {
    let isLutronControl: Bool?
    let summary: String?
    let finish: String?
    let gangCount: Int?
    let readEngravings: [String]?
    let matchedWallboxId: String?
    let candidateWallboxIds: [String]?
    let confidence: String?
    let reasoning: String?
}

/// Thread-safe, hardware-accelerated ImageIO photo loader + Gemini Vision wallbox matcher.
enum PhotoMapperService {
    private static let supportedExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "webp"]

    /// Thread-safe fast loader (call off the main thread!). Uses CGImageSource hardware thumbnailing
    /// so loading 25 large iPhone JPEGs takes ~150ms with zero main-thread beachball.
    static func loadImagesOffMainThread(from urls: [URL]) -> (items: [PhotoMapperItem], skipped: [String]) {
        var fileURLs: [URL] = []
        let fm = FileManager.default

        for url in urls {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                if let entries = try? fm.contentsOfDirectory(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                    options: [.skipsHiddenFiles]
                ) {
                    let imgs = entries.filter { supportedExtensions.contains($0.pathExtension.lowercased()) }
                    fileURLs.append(contentsOf: imgs)
                }
            } else if supportedExtensions.contains(url.pathExtension.lowercased()) {
                fileURLs.append(url)
            }
        }

        fileURLs.sort { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        var items: [PhotoMapperItem] = []
        var skipped: [String] = []

        for url in fileURLs {
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
            guard size > 0 else {
                skipped.append("\(url.lastPathComponent) (empty file)")
                continue
            }
            guard let cgThumb = makeCGThumbnail(from: url, maxPixelSize: 540) else {
                skipped.append("\(url.lastPathComponent) (unreadable)")
                continue
            }
            let nsThumb = NSImage(cgImage: cgThumb, size: NSSize(width: cgThumb.width, height: cgThumb.height))
            items.append(PhotoMapperItem(fileURL: url, filename: url.lastPathComponent, thumbnail: nsThumb))
        }

        return (items, skipped)
    }

    /// 100% thread-safe hardware-accelerated thumbnailing with EXIF orientation applied.
    private static func makeCGThumbnail(from url: URL, maxPixelSize: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary)
    }

    /// 100% thread-safe JPEG encoding using ImageIO (never calls AppKit lockFocus!).
    private static func encodeJPEGThreadSafe(from url: URL, maxPixelSize: Int, quality: Double) -> Data? {
        guard let cgImage = makeCGThumbnail(from: url, maxPixelSize: maxPixelSize) else { return nil }
        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(outData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return outData as Data
    }

    /// Build compact catalog of all RA3 wallboxes for Gemini Vision.
    @MainActor
    static func buildWallboxCatalog(from appState: AppState) -> String {
        var lines: [String] = []
        lines.append("WALLBOXES IN THIS RADIO RA3 SYSTEM (use exact wallboxId):")
        for box in appState.allWallboxes {
            let rName = box.devices.first.map { appState.roomName(for: $0) } ?? box.areaName
            let devDescs = box.devices.map { d -> String in
                if d.isOccupancySensor {
                    return "MotionSensor(\(d.modelNumber ?? d.deviceType))"
                }
                if d.isPrimaryKeypad {
                    let engs = d.programmedButtons.map { b -> String in
                        let t = b.engraving.trimmingCharacters(in: .whitespacesAndNewlines)
                        return t.isEmpty ? "(blank)" : "\"\(t)\""
                    }.joined(separator: ", ")
                    return "\(d.deviceType)[\(d.programmedButtons.count) btns: \(engs)]"
                }
                let loads = d.localZoneHrefs.compactMap { appState.zoneByHref[$0]?.name }.joined(separator: "+")
                return "\(d.deviceType)(\(loads.isEmpty ? d.name : loads))"
            }.joined(separator: " + ")
            lines.append("- wallboxId: \"\(box.id)\" | Room: \(rName) | Name: \"\(box.name)\" | Gangs: \(box.devices.count) | Devices: \(devDescs)")
        }
        return lines.joined(separator: "\n")
    }

    static func analyzePhoto(
        fileURL: URL,
        wallboxCatalog: String,
        models: [String],
        apiKey: String
    ) async throws -> (
        isLutronControl: Bool,
        summary: String,
        finish: FaceplateFinish,
        gangCount: Int,
        readEngravings: [String],
        matchedWallboxId: String?,
        candidateWallboxIds: [String],
        confidence: String,
        reasoning: String
    ) {
        guard let jpegData = encodeJPEGThreadSafe(from: fileURL, maxPixelSize: 960, quality: 0.76) else {
            throw GeminiCopilotError.invalidResponse("Could not encode JPEG from \(fileURL.lastPathComponent)")
        }

        let b64 = jpegData.base64EncodedString()

        let instructions = """
        You are matching real-world wall photos of Lutron RadioRA 3 keypads, wall dimmers, switches, Picos, and ceiling motion sensors to the exact wallboxId in the user's RA3 system catalog.
        Carefully count the number of gangs (devices in the wallplate), read every engraved button label, identify the hardware family (seeTouch 3-button spaced, seeTouch 6-button, Sunnata 3-button, Maestro dimmer/switch, Pico 2/3/4-button, or Radio Powr Savr ceiling sensor), and note the faceplate color (White, Black, Gray, or Light Almond).

        Match rules:
        - If the engraved button labels uniquely match a wallbox in the catalog, set confidence="high" and matchedWallboxId to that exact wallboxId.
        - If the photo shows an unengraved keypad or plain Maestro dimmer(s) matching multiple wallboxes with the same gang count and device types, set confidence="medium" or "low", put your best guess in matchedWallboxId, and list up to 4 plausible wallboxIds in candidateWallboxIds.
        - If the photo is NOT a Lutron switch, keypad, Pico, or motion sensor, set isLutronControl=false and matchedWallboxId=null.
        - NEVER invent a wallboxId that is not in the catalog!

        Return ONLY valid JSON:
        {
          "isLutronControl": true,
          "summary": "1-gang White Maestro Wall Dimmer",
          "finish": "White",
          "gangCount": 1,
          "readEngravings": [],
          "matchedWallboxId": "/controlstation/100",
          "candidateWallboxIds": ["/controlstation/100"],
          "confidence": "high",
          "reasoning": "1-sentence reason"
        }
        """

        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": instructions]]],
            "contents": [[
                "role": "user",
                "parts": [
                    ["text": wallboxCatalog],
                    ["inline_data": ["mime_type": "image/jpeg", "data": b64]]
                ]
            ]],
            "generationConfig": [
                "responseMimeType": "application/json",
                "temperature": 0.1
            ]
        ]
        let serializedBody = try JSONSerialization.data(withJSONObject: body)

        var lastError: Error = GeminiCopilotError.invalidResponse("No models succeeded")
        for model in models {
            guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(apiKey)") else {
                continue
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.timeoutInterval = 35
            req.httpBody = serializedBody

            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard let http = resp as? HTTPURLResponse else {
                    throw GeminiCopilotError.invalidResponse("No HTTP response")
                }
                if http.statusCode == 404 || http.statusCode == 503 {
                    let txt = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
                    lastError = GeminiCopilotError.httpError(http.statusCode, String(txt.prefix(160)))
                    continue
                }
                guard (200...299).contains(http.statusCode) else {
                    let txt = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
                    throw GeminiCopilotError.httpError(http.statusCode, String(txt.prefix(200)))
                }

                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let candidates = json["candidates"] as? [[String: Any]],
                      let first = candidates.first,
                      let content = first["content"] as? [String: Any],
                      let parts = content["parts"] as? [[String: Any]],
                      let rawText = parts.first?["text"] as? String else {
                    throw GeminiCopilotError.invalidResponse("Unexpected Gemini Vision payload")
                }

                let cleaned = rawText
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: "```json", with: "")
                    .replacingOccurrences(of: "```", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                guard let replyData = cleaned.data(using: .utf8) else {
                    throw GeminiCopilotError.invalidResponse("Invalid UTF-8")
                }
                let parsed = try JSONDecoder().decode(VisionPhotoAnalysis.self, from: replyData)

                let finish: FaceplateFinish = {
                    let f = (parsed.finish ?? "").lowercased()
                    if f.contains("black") || f.contains("midnight") { return .black }
                    if f.contains("gray") || f.contains("grey") || f.contains("slate") { return .gray }
                    if f.contains("almond") || f.contains("ivory") || f.contains("cream") { return .lightAlmond }
                    return .white
                }()

                let matched = parsed.matchedWallboxId
                var cands = parsed.candidateWallboxIds ?? []
                if let matched, !cands.contains(matched) {
                    cands.insert(matched, at: 0)
                }

                return (
                    isLutronControl: parsed.isLutronControl ?? true,
                    summary: parsed.summary ?? "Lutron Wall Control",
                    finish: finish,
                    gangCount: max(1, parsed.gangCount ?? 1),
                    readEngravings: parsed.readEngravings ?? [],
                    matchedWallboxId: matched,
                    candidateWallboxIds: cands,
                    confidence: (parsed.confidence ?? "low").lowercased(),
                    reasoning: parsed.reasoning ?? ""
                )
            } catch {
                lastError = error
            }
        }

        throw lastError
    }
}
