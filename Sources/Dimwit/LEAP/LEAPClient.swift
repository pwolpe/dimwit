import Foundation
import Network
import Security

enum LEAPConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected(leapVersion: Double?)
    case error(String)

    var label: String {
        switch self {
        case .disconnected: return "Offline"
        case .connecting: return "Connecting…"
        case .connected(let v):
            if let v { return String(format: "Live · LEAP %.3f", v) }
            return "Live"
        case .error(let msg): return "Error: \(msg)"
        }
    }

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

struct LEAPResponse: @unchecked Sendable {
    let communiqueType: String
    let statusCode: String
    let statusCodeInt: Int
    let messageBodyType: String?
    let url: String?
    let clientTag: String?
    let body: [String: Any]?

    var isSuccess: Bool {
        statusCodeInt >= 200 && statusCodeInt < 300
    }
}

enum LEAPError: LocalizedError {
    case missingCerts(String)
    case invalidIdentity(String)
    case notConnected
    case timeout(String)
    case connectionClosed
    case serverError(String, String)

    var errorDescription: String? {
        switch self {
        case .missingCerts(let path): return "Missing TLS certificates at \(path)"
        case .invalidIdentity(let msg): return "TLS identity error: \(msg)"
        case .notConnected: return "Not connected to RadioRA 3 processor"
        case .timeout(let url): return "LEAP request timed out: \(url)"
        case .connectionClosed: return "LEAP connection closed"
        case .serverError(let code, let msg): return "LEAP \(code): \(msg)"
        }
    }
}

/// High-performance native Swift LEAP JSON-over-mTLS client using Network.framework.
actor LEAPClient {
    let host: String
    let port: UInt16
    let certsDirectory: URL

    private var connection: NWConnection?
    private let networkQueue = DispatchQueue(label: "com.dimwit.leap.network", qos: .userInteractive)
    private var receiveBuffer = Data()
    private var nextTag: Int = 1
    private var inFlight: [String: CheckedContinuation<LEAPResponse, Error>] = [:]
    private var pingTask: Task<Void, Never>?
    private var isReceiving = false

    private var onZoneLevelsHandler: (@Sendable ([String: Int]) -> Void)?
    private var onAreaOccupancyHandler: (@Sendable ([String: String]) -> Void)?
    private var onButtonEventHandler: (@Sendable (String, String) -> Void)?
    private var onStateChangeHandler: (@Sendable (LEAPConnectionState) -> Void)?

    init(host: String, port: UInt16 = 8081, certsDirectory: URL) {
        self.host = host
        self.port = port
        self.certsDirectory = certsDirectory
    }

    func setHandlers(
        onZoneLevels: @escaping @Sendable ([String: Int]) -> Void,
        onAreaOccupancy: @escaping @Sendable ([String: String]) -> Void,
        onButtonEvent: @escaping @Sendable (String, String) -> Void,
        onStateChange: @escaping @Sendable (LEAPConnectionState) -> Void
    ) {
        self.onZoneLevelsHandler = onZoneLevels
        self.onAreaOccupancyHandler = onAreaOccupancy
        self.onButtonEventHandler = onButtonEvent
        self.onStateChangeHandler = onStateChange
    }

    func connect() async throws -> Double? {
        disconnect()
        onStateChangeHandler?(.connecting)

        let (identity, rootCA) = try loadCredentials()

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.noDelay = true
        tcpOptions.connectionTimeout = 6

        let tlsOptions = NWProtocolTLS.Options()
        if let secId = sec_identity_create(identity) {
            sec_protocol_options_set_local_identity(tlsOptions.securityProtocolOptions, secId)
        } else {
            throw LEAPError.invalidIdentity("Could not wrap SecIdentity")
        }

        // Verify processor certificate strictly against pinned Lutron Root CA (no SNI hostname check for IP).
        let verifyQueue = DispatchQueue(label: "com.dimwit.leap.tlsverify", qos: .userInteractive)
        sec_protocol_options_set_verify_block(
            tlsOptions.securityProtocolOptions,
            { _, secTrust, completion in
                let trust = sec_trust_copy_ref(secTrust).takeRetainedValue()
                let policy = SecPolicyCreateBasicX509()
                SecTrustSetPolicies(trust, policy)
                SecTrustSetAnchorCertificates(trust, [rootCA] as CFArray)
                SecTrustSetAnchorCertificatesOnly(trust, true)
                var cfError: CFError?
                let ok = SecTrustEvaluateWithError(trust, &cfError)
                completion(ok)
            },
            verifyQueue
        )

        let params = NWParameters(tls: tlsOptions, tcp: tcpOptions)
        let endpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(host),
            port: NWEndpoint.Port(rawValue: port)!
        )
        let conn = NWConnection(to: endpoint, using: params)
        self.connection = conn

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let resumed = LockedFlag()

            // Timeout guard (30s so user has time to click "Allow" on macOS Local Network prompt)
            networkQueue.asyncAfter(deadline: .now() + 30) { [weak conn] in
                if resumed.setOnce() {
                    conn?.cancel()
                    cont.resume(throwing: LEAPError.timeout("Local network connection to \(self.host):\(self.port) — check System Settings → Privacy & Security → Local Network → Dimwit"))
                }
            }

            conn.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    if resumed.setOnce() {
                        cont.resume()
                    }
                case .failed(let err):
                    if resumed.setOnce() {
                        cont.resume(throwing: err)
                    } else {
                        Task { await self?.handleDisconnect(error: err.localizedDescription) }
                    }
                case .waiting(let err):
                    // On macOS 15+, NWConnection enters .waiting(ENETDOWN / 50) while waiting
                    // for Local Network privacy authorization. Keep the connection open so the
                    // system prompt can appear and auto-transition to .ready when allowed!
                    let msg = err.localizedDescription
                    Task {
                        await self?.notifyWaiting(
                            "Allow Local Network access for Dimwit (\(msg))"
                        )
                    }
                case .cancelled:
                    if resumed.setOnce() {
                        cont.resume(throwing: LEAPError.connectionClosed)
                    }
                default:
                    break
                }
            }
            conn.start(queue: networkQueue)
        }

        receiveBuffer.removeAll(keepingCapacity: true)
        startReceiveLoop()

        // Verify connection with LEAP ping
        let ping = try await request("ReadRequest", url: "/server/1/status/ping")
        let version = (ping.body?["PingResponse"] as? [String: Any])?["LEAPVersion"] as? Double
        onStateChangeHandler?(.connected(leapVersion: version))

        startPingLoop()
        return version
    }

    func disconnect() {
        pingTask?.cancel()
        pingTask = nil
        isReceiving = false
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        for (_, cont) in inFlight {
            cont.resume(throwing: LEAPError.connectionClosed)
        }
        inFlight.removeAll()
        receiveBuffer.removeAll(keepingCapacity: false)
    }

    private func handleDisconnect(error: String) {
        disconnect()
        onStateChangeHandler?(.error(error))
    }

    private func notifyWaiting(_ message: String) {
        onStateChangeHandler?(.error(message))
    }

    private func startPingLoop() {
        pingTask?.cancel()
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(45))
                guard !Task.isCancelled, let self else { break }
                do {
                    _ = try await self.request("ReadRequest", url: "/server/1/status/ping", timeout: 6)
                } catch {
                    await self.handleDisconnect(error: "Ping failed")
                    break
                }
            }
        }
    }

    // MARK: - Request / Response Multiplexing

    func read(_ url: String, timeout: TimeInterval = 6.0) async throws -> LEAPResponse {
        try await request("ReadRequest", url: url, body: nil, timeout: timeout)
    }

    func create(_ url: String, body: [String: Any], timeout: TimeInterval = 6.0) async throws -> LEAPResponse {
        try await request("CreateRequest", url: url, body: body, timeout: timeout)
    }

    func update(_ url: String, body: [String: Any], timeout: TimeInterval = 6.0) async throws -> LEAPResponse {
        try await request("UpdateRequest", url: url, body: body, timeout: timeout)
    }

    func delete(_ url: String, timeout: TimeInterval = 6.0) async throws -> LEAPResponse {
        try await request("DeleteRequest", url: url, body: nil, timeout: timeout)
    }

    func subscribe(_ url: String, timeout: TimeInterval = 6.0) async throws -> LEAPResponse {
        try await request("SubscribeRequest", url: url, body: nil, timeout: timeout)
    }

    func request(
        _ communiqueType: String,
        url: String,
        body: [String: Any]? = nil,
        timeout: TimeInterval = 6.0
    ) async throws -> LEAPResponse {
        guard let conn = connection else {
            throw LEAPError.notConnected
        }

        let tag = String(nextTag)
        nextTag += 1

        var payload: [String: Any] = [
            "CommuniqueType": communiqueType,
            "Header": [
                "ClientTag": tag,
                "Url": url
            ]
        ]
        if let body {
            payload["Body"] = body
        }

        var wireData = try JSONSerialization.data(withJSONObject: payload, options: [])
        wireData.append(contentsOf: [0x0D, 0x0A]) // \r\n

        return try await withCheckedThrowingContinuation { cont in
            inFlight[tag] = cont

            // Timeout watchdog
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                await self?.expireRequest(tag: tag, url: url)
            }

            conn.send(content: wireData, completion: .contentProcessed { [weak self] err in
                if let err {
                    Task { await self?.failRequest(tag: tag, error: err) }
                }
            })
        }
    }

    private func expireRequest(tag: String, url: String) {
        if let cont = inFlight.removeValue(forKey: tag) {
            cont.resume(throwing: LEAPError.timeout(url))
        }
    }

    private func failRequest(tag: String, error: Error) {
        if let cont = inFlight.removeValue(forKey: tag) {
            cont.resume(throwing: error)
        }
    }

    // MARK: - Live Lighting Commands

    func setZoneLevel(zoneHref: String, level: Int, isDimmed: Bool, fadeSeconds: Double? = nil) async throws {
        let clamped = max(0, min(100, level))
        let cmdUrl = "\(zoneHref)/commandprocessor"
        let body: [String: Any]
        if isDimmed, let fade = fadeSeconds, fade > 0 {
            let totalSec = Int(fade.rounded())
            let h = totalSec / 3600
            let m = (totalSec % 3600) / 60
            let s = totalSec % 60
            let fadeStr = String(format: "%02d:%02d:%02d", h, m, s)
            body = [
                "Command": [
                    "CommandType": "GoToDimmedLevel",
                    "DimmedLevelParameters": [
                        "Level": clamped,
                        "FadeTime": fadeStr
                    ]
                ]
            ]
        } else {
            body = [
                "Command": [
                    "CommandType": "GoToLevel",
                    "Parameter": [
                        ["Type": "Level", "Value": clamped]
                    ]
                ]
            ]
        }
        _ = try await create(cmdUrl, body: body)
    }

    func pressButton(buttonHref: String) async throws {
        let body: [String: Any] = [
            "Command": [
                "CommandType": "PressAndRelease"
            ]
        ]
        _ = try await create("\(buttonHref)/commandprocessor", body: body)
    }

    /// Native Lutron RadioRA 3 hardware identify: flashes the physical keypad or wall dimmer LEDs on the wall.
    func startIdentify(deviceHref: String) async throws {
        let body: [String: Any] = [
            "Command": [
                "CommandType": "StartIdentify"
            ]
        ]
        _ = try await create("\(deviceHref)/commandprocessor", body: body, timeout: 4.0)
    }

    /// Stops native Lutron hardware identify flashing.
    func stopIdentify(deviceHref: String) async throws {
        let body: [String: Any] = [
            "Command": [
                "CommandType": "StopIdentify"
            ]
        ]
        _ = try await create("\(deviceHref)/commandprocessor", body: body, timeout: 4.0)
    }

    func setLEDState(ledHref: String, on: Bool) async throws {
        let body: [String: Any] = [
            "LEDStatus": [
                "State": on ? "On" : "Off"
            ]
        ]
        _ = try await update("\(ledHref)/status", body: body, timeout: 4.0)
    }

    func readDeviceStatus(deviceHref: String) async throws -> (availability: String?, batteryState: String?) {
        let resp = try await read("\(deviceHref)/status", timeout: 4.0)
        guard let st = resp.body?["DeviceStatus"] as? [String: Any] else {
            return (nil, nil)
        }
        let avail = st["Availability"] as? String
        let battery = (st["BatteryStatus"] as? [String: Any])?["LevelState"] as? String
        return (avail, battery)
    }

    // MARK: - Receive Loop

    private func startReceiveLoop() {
        guard !isReceiving else { return }
        isReceiving = true
        scheduleNextReceive()
    }

    private func scheduleNextReceive() {
        guard isReceiving, let conn = connection else { return }
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] content, _, isComplete, error in
            Task {
                await self?.processReceived(data: content, isComplete: isComplete, error: error)
            }
        }
    }

    private func processReceived(data: Data?, isComplete: Bool, error: NWError?) {
        if let data, !data.isEmpty {
            receiveBuffer.append(data)
            drainCompleteLines()
        }

        if let error {
            handleDisconnect(error: error.localizedDescription)
            return
        }
        if isComplete {
            handleDisconnect(error: "Processor closed connection")
            return
        }
        scheduleNextReceive()
    }

    private func drainCompleteLines() {
        let newline: UInt8 = 0x0A
        while let idx = receiveBuffer.firstIndex(of: newline) {
            let lineData = receiveBuffer.subdata(in: receiveBuffer.startIndex..<idx)
            receiveBuffer.removeSubrange(receiveBuffer.startIndex...idx)
            if !lineData.isEmpty {
                handleMessageData(lineData)
            }
        }
    }

    private func handleMessageData(_ data: Data) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        let header = obj["Header"] as? [String: Any] ?? [:]
        let ctype = obj["CommuniqueType"] as? String ?? ""
        let statusStr = header["StatusCode"] as? String ?? ""
        let statusInt = Int(statusStr.split(separator: " ").first ?? "") ?? 0
        let msgBodyType = header["MessageBodyType"] as? String
        let url = header["Url"] as? String
        let tag = header["ClientTag"] as? String
        let body = obj["Body"] as? [String: Any]

        let resp = LEAPResponse(
            communiqueType: ctype,
            statusCode: statusStr,
            statusCodeInt: statusInt,
            messageBodyType: msgBodyType,
            url: url,
            clientTag: tag,
            body: body
        )

        if let tag, let cont = inFlight.removeValue(forKey: tag) {
            cont.resume(returning: resp)
        }

        // Also dispatch real-time push notifications (tagged subscriptions & unsolicited events)
        dispatchRealtimeEvent(resp)
    }

    private func dispatchRealtimeEvent(_ resp: LEAPResponse) {
        guard let body = resp.body else { return }

        if let oneZone = body["ZoneStatus"] as? [String: Any],
           let zoneRef = oneZone["Zone"] as? [String: Any],
           let href = zoneRef["href"] as? String,
           let level = oneZone["Level"] as? Int {
            onZoneLevelsHandler?([href: level])
            return
        }

        if let multiZones = body["ZoneStatuses"] as? [[String: Any]] {
            var map: [String: Int] = [:]
            map.reserveCapacity(multiZones.count)
            for zs in multiZones {
                if let zoneRef = zs["Zone"] as? [String: Any],
                   let href = zoneRef["href"] as? String,
                   let level = zs["Level"] as? Int {
                    map[href] = level
                }
            }
            if !map.isEmpty {
                onZoneLevelsHandler?(map)
            }
            return
        }

        if let btnStatus = body["ButtonStatus"] as? [String: Any],
           let btnRef = btnStatus["Button"] as? [String: Any],
           let href = btnRef["href"] as? String,
           let evt = btnStatus["ButtonEvent"] as? [String: Any],
           let eventType = evt["EventType"] as? String {
            onButtonEventHandler?(href, eventType)
            return
        }

        if let areaStatus = body["AreaStatus"] as? [String: Any],
           let statusHref = areaStatus["href"] as? String,
           let occ = areaStatus["OccupancyStatus"] as? String {
            let areaHref = statusHref.replacingOccurrences(of: "/status", with: "")
            onAreaOccupancyHandler?([areaHref: occ])
            return
        }

        if let areaStatuses = body["AreaStatuses"] as? [[String: Any]] {
            var map: [String: String] = [:]
            for st in areaStatuses {
                if let statusHref = st["href"] as? String,
                   let occ = st["OccupancyStatus"] as? String {
                    let areaHref = statusHref.replacingOccurrences(of: "/status", with: "")
                    map[areaHref] = occ
                }
            }
            if !map.isEmpty {
                onAreaOccupancyHandler?(map)
            }
        }
    }

    // MARK: - TLS Credential Loading

    private func loadCredentials() throws -> (SecIdentity, SecCertificate) {
        let p12URL = certsDirectory.appendingPathComponent("\(host).p12")
        let caURL = certsDirectory.appendingPathComponent("\(host)-bridge.crt")

        guard FileManager.default.fileExists(atPath: p12URL.path) else {
            throw LEAPError.missingCerts(p12URL.path)
        }
        guard FileManager.default.fileExists(atPath: caURL.path) else {
            throw LEAPError.missingCerts(caURL.path)
        }

        // Load PKCS#12 client identity strictly in process memory (macOS 15+: zero Keychain access / zero prompts!)
        let p12Data = try Data(contentsOf: p12URL)
        var identity: SecIdentity? = nil
        var lastStatus: OSStatus = errSecAuthFailed
        for passphrase in ["dimwit", "dimmerly", ""] {
            var items: CFArray?
            var opts: [String: Any] = [
                kSecImportExportPassphrase as String: passphrase
            ]
            if #available(macOS 15.0, *) {
                opts[kSecImportToMemoryOnly as String] = true
            }
            let status = SecPKCS12Import(p12Data as CFData, opts as NSDictionary, &items)
            lastStatus = status
            if status == errSecSuccess,
               let list = items as? [[String: Any]],
               let first = list.first,
               let identityObj = first[kSecImportItemIdentity as String] {
                identity = (identityObj as! SecIdentity)
                break
            }
        }
        guard let identity else {
            throw LEAPError.invalidIdentity("SecPKCS12Import failed with OSStatus \(lastStatus)")
        }

        // Load pinned Lutron Root CA certificate from PEM
        let caPEM = try String(contentsOf: caURL, encoding: .utf8)
        let derData = try Self.pemToDER(caPEM)
        guard let rootCA = SecCertificateCreateWithData(nil, derData as CFData) else {
            throw LEAPError.invalidIdentity("Could not decode bridge CA certificate")
        }

        return (identity, rootCA)
    }

    private static func pemToDER(_ pem: String) throws -> Data {
        let lines = pem
            .components(separatedBy: .newlines)
            .filter { !$0.hasPrefix("-----") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let b64 = lines.joined()
        guard let data = Data(base64Encoded: b64) else {
            throw LEAPError.invalidIdentity("Invalid base64 in PEM certificate")
        }
        return data
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false

    func setOnce() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if flag { return false }
        flag = true
        return true
    }
}
