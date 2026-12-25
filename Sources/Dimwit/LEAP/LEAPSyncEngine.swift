import Foundation

/// High-speed topology loader, assignment synchronizer, and OOP hardware diff writer for RA3.
enum LEAPSyncEngine {

    struct TopologyResult: Sendable {
        let projectName: String
        let projectModifiedTimestamp: LutronTimestamp?
        let areas: [LutronArea]
        let zones: [LutronZone]
        let keypads: [LutronKeypadDevice]
        let zoneLevels: [String: Int]
    }

    /// Fetch the entire RadioRA 3 topology concurrently (~1.5s on LAN).
    static func fetchTopology(client: LEAPClient) async throws -> TopologyResult {
        async let projResp = client.read("/project")
        async let areasResp = client.read("/area")
        async let zoneStatusResp = client.subscribe("/zone/status")

        let (projR, areasR, statusR) = try await (projResp, areasResp, zoneStatusResp)

        let projDict = projR.body?["Project"] as? [String: Any] ?? [:]
        let projectName = projDict["Name"] as? String ?? "RadioRA 3"
        let projectTimestamp = parseTimestamp(projDict["ProjectModifiedTimestamp"] as? [String: Any])

        // Parse live zone levels
        var zoneLevels: [String: Int] = [:]
        if let statuses = statusR.body?["ZoneStatuses"] as? [[String: Any]] {
            for zs in statuses {
                if let zref = zs["Zone"] as? [String: Any],
                   let href = zref["href"] as? String,
                   let level = zs["Level"] as? Int {
                    zoneLevels[href] = level
                }
            }
        }

        // Parse areas
        var areas: [LutronArea] = []
        if let areaDicts = areasR.body?["Areas"] as? [[String: Any]] {
            for a in areaDicts {
                guard let href = a["href"] as? String,
                      let name = a["Name"] as? String else { continue }
                let parentHref = (a["Parent"] as? [String: Any])?["href"] as? String
                let isLeaf = a["IsLeaf"] as? Bool ?? true
                let sortOrder = a["SortOrder"] as? Int ?? 0
                areas.append(LutronArea(href: href, name: name, parentHref: parentHref, isLeaf: isLeaf, sortOrder: sortOrder))
            }
        }
        areas.sort { $0.sortOrder < $1.sortOrder }

        // Fetch zones and control stations across all areas concurrently
        var allZones: [LutronZone] = []
        var stationDevices: [(areaHref: String, areaName: String, stationHref: String?, stationName: String, deviceHref: String, fallbackType: String)] = []

        try await withThrowingTaskGroup(of: ([LutronZone], [(String, String, String?, String, String, String)]).self) { group in
            for area in areas {
                group.addTask {
                    async let zResp = client.read("\(area.href)/associatedzone")
                    async let stResp = client.read("\(area.href)/associatedcontrolstation")
                    let (zr, sr) = try await (zResp, stResp)

                    var areaZones: [LutronZone] = []
                    if let zList = zr.body?["Zones"] as? [[String: Any]] {
                        for z in zList {
                            guard let zhref = z["href"] as? String,
                                  let zname = z["Name"] as? String else { continue }
                            let ctype = z["ControlType"] as? String ?? "Dimmed"
                            let sort = z["SortOrder"] as? Int ?? 0
                            areaZones.append(LutronZone(
                                href: zhref,
                                name: zname,
                                areaHref: area.href,
                                areaName: area.name,
                                controlType: ctype,
                                sortOrder: sort
                            ))
                        }
                    }

                    var devs: [(String, String, String?, String, String, String)] = []
                    if let stations = sr.body?["ControlStations"] as? [[String: Any]] {
                        for st in stations {
                            let stHref = st["href"] as? String
                            let stName = st["Name"] as? String ?? area.name
                            if let ganged = st["AssociatedGangedDevices"] as? [[String: Any]] {
                                for g in ganged {
                                    if let dref = g["Device"] as? [String: Any],
                                       let dhref = dref["href"] as? String {
                                        let dtype = dref["DeviceType"] as? String ?? "Unknown"
                                        devs.append((area.href, area.name, stHref, stName, dhref, dtype))
                                    }
                                }
                            }
                        }
                    }
                    return (areaZones, devs)
                }
            }

            for try await (az, devs) in group {
                allZones.append(contentsOf: az)
                stationDevices.append(contentsOf: devs)
            }
        }

        // Deduplicate station devices
        var seenDevs = Set<String>()
        let uniqueDevs = stationDevices.filter { seenDevs.insert($0.deviceHref).inserted }

        // Fetch device details + expanded button groups in polite chunks so we never flood the RA3 processor
        var keypads: [LutronKeypadDevice] = []
        var pmHrefs = Set<String>()
        var rawButtonsByDevice: [String: [(href: String, num: Int, name: String, eng: String, pmHref: String?, pmType: String?, ledHref: String?)]] = [:]

        let devChunkSize = 15
        for start in stride(from: 0, to: uniqueDevs.count, by: devChunkSize) {
            let chunk = Array(uniqueDevs[start..<min(start + devChunkSize, uniqueDevs.count)])
            try await withThrowingTaskGroup(of: (LutronKeypadDevice, [(String, Int, String, String, String?, String?, String?)], [String]).self) { group in
                for item in chunk {
                    group.addTask {
                        let firstResp = try? await client.read(item.deviceHref, timeout: 10.0)
                        let dr = if let firstResp { firstResp } else { try await client.read(item.deviceHref, timeout: 12.0) }
                        let bgr = try? await client.read("\(item.deviceHref)/buttongroup/expanded", timeout: 10.0)

                        let dev = dr.body?["Device"] as? [String: Any] ?? [:]
                        let dname = dev["Name"] as? String ?? item.deviceHref
                        let dtype = dev["DeviceType"] as? String ?? item.fallbackType
                        let model = dev["ModelNumber"] as? String
                        let serial = dev["SerialNumber"] as? Int
                        let localZones = (dev["LocalZones"] as? [[String: Any]] ?? []).compactMap { $0["href"] as? String }

                        var rawBtns: [(String, Int, String, String, String?, String?, String?)] = []
                        var pms: [String] = []
                        if let bgs = bgr?.body?["ButtonGroupsExpanded"] as? [[String: Any]] {
                            for bg in bgs {
                                if let btns = bg["Buttons"] as? [[String: Any]] {
                                    for b in btns {
                                        guard let bhref = b["href"] as? String else { continue }
                                        let bnum = b["ButtonNumber"] as? Int ?? 0
                                        let bname = b["Name"] as? String ?? "Button \(bnum)"
                                        let eng = (b["Engraving"] as? [String: Any])?["Text"] as? String ?? ""
                                        let pm = b["ProgrammingModel"] as? [String: Any]
                                        let pmHref = pm?["href"] as? String
                                        let pmType = pm?["ProgrammingModelType"] as? String
                                        let ledHref = (b["AssociatedLED"] as? [String: Any])?["href"] as? String
                                        if let pmHref { pms.append(pmHref) }
                                        rawBtns.append((bhref, bnum, bname, eng, pmHref, pmType, ledHref))
                                    }
                                }
                            }
                        }

                        let devStationHref = (dev["AssociatedControlStation"] as? [String: Any])?["href"] as? String ?? item.stationHref
                        let kp = LutronKeypadDevice(
                            href: item.deviceHref,
                            name: dname,
                            controlStationHref: devStationHref,
                            stationName: item.stationName,
                            areaHref: item.areaHref,
                            areaName: item.areaName,
                            deviceType: dtype,
                            modelNumber: model,
                            serialNumber: serial,
                            localZoneHrefs: localZones,
                            buttons: []
                        )
                        return (kp, rawBtns, pms)
                    }
                }

                for try await (kp, btns, pms) in group {
                    keypads.append(kp)
                    rawButtonsByDevice[kp.href] = btns
                    for p in pms { pmHrefs.insert(p) }
                }
            }
        }

        // Fetch all ProgrammingModels concurrently to resolve Primary & Secondary Preset hrefs
        var pmPresets: [String: (type: String?, primary: String?, secondary: String?)] = [:]
        try await withThrowingTaskGroup(of: (String, String?, String?, String?).self) { group in
            for pmHref in pmHrefs {
                group.addTask {
                    let r = try await client.read(pmHref)
                    let pm = r.body?["ProgrammingModel"] as? [String: Any] ?? [:]
                    let ptype = pm["ProgrammingModelType"] as? String
                    var primary = (pm["Preset"] as? [String: Any])?["href"] as? String
                    var secondary: String? = nil
                    if let atp = pm["AdvancedToggleProperties"] as? [String: Any] {
                        primary = (atp["PrimaryPreset"] as? [String: Any])?["href"] as? String ?? primary
                        secondary = (atp["SecondaryPreset"] as? [String: Any])?["href"] as? String
                    }
                    return (pmHref, ptype, primary, secondary)
                }
            }
            for try await (pmHref, ptype, primary, secondary) in group {
                pmPresets[pmHref] = (ptype, primary, secondary)
            }
        }

        // Assemble final buttons onto each keypad
        for idx in keypads.indices {
            let devHref = keypads[idx].href
            let rawBtns = rawButtonsByDevice[devHref] ?? []
            keypads[idx].buttons = rawBtns.map { rb in
                let info = rb.pmHref.flatMap { pmPresets[$0] }
                return LutronButton(
                    href: rb.href,
                    deviceHref: devHref,
                    buttonNumber: rb.num,
                    name: rb.name,
                    engraving: rb.eng,
                    programmingModelHref: rb.pmHref,
                    programmingModelType: info?.type ?? rb.pmType,
                    primaryPresetHref: info?.primary,
                    secondaryPresetHref: info?.secondary,
                    ledHref: rb.ledHref
                )
            }.sorted { $0.buttonNumber < $1.buttonNumber }
        }

        // Discover Occupied / Unoccupied presets for any Occupancy Sensors (via Area -> OccupancyGroup -> ProgrammingModel)
        for idx in keypads.indices where keypads[idx].isOccupancySensor {
            let areaHref = keypads[idx].areaHref
            guard let areaId = Int(areaHref.split(separator: "/").last ?? "") else { continue }
            var foundPmHref: String? = nil
            for delta in 0...6 {
                let ogHref = "/occupancygroup/\(areaId + delta)"
                guard let r = try? await client.read(ogHref, timeout: 2.0),
                      r.isSuccess,
                      let og = r.body?["OccupancyGroup"] as? [String: Any],
                      let assocAreas = og["AssociatedAreas"] as? [[String: Any]] else {
                    continue
                }
                let matchesArea = assocAreas.contains { entry in
                    (entry["Area"] as? [String: Any])?["href"] as? String == areaHref
                }
                if matchesArea,
                   let pmHref = (og["ProgrammingModel"] as? [String: Any])?["href"] as? String,
                   pmHref != "/programmingmodel/0" {
                    foundPmHref = pmHref
                    break
                }
            }

            if let pmHref = foundPmHref, let pmId = Int(pmHref.split(separator: "/").last ?? "") {
                let pOcc = "/preset/\(pmId + 1)"
                let pUnocc = "/preset/\(pmId + 2)"
                if let r1 = try? await client.read(pOcc, timeout: 2.0),
                   r1.isSuccess,
                   let pr1 = r1.body?["Preset"] as? [String: Any],
                   (pr1["Parent"] as? [String: Any])?["href"] as? String == pmHref {
                    keypads[idx].occupiedPresetHref = pOcc
                }
                if let r2 = try? await client.read(pUnocc, timeout: 2.0),
                   r2.isSuccess,
                   let pr2 = r2.body?["Preset"] as? [String: Any],
                   (pr2["Parent"] as? [String: Any])?["href"] as? String == pmHref {
                    keypads[idx].unoccupiedPresetHref = pUnocc
                }
            }
        }

        allZones.sort { ($0.areaName, $0.sortOrder, $0.name) < ($1.areaName, $1.sortOrder, $1.name) }
        keypads.sort { ($0.areaName, $0.stationName, $0.name) < ($1.areaName, $1.stationName, $1.name) }

        return TopologyResult(
            projectName: projectName,
            projectModifiedTimestamp: projectTimestamp,
            areas: areas,
            zones: allZones,
            keypads: keypads,
            zoneLevels: zoneLevels
        )
    }

    /// Re-read known assignment hrefs concurrently to verify live hardware state & detect drift.
    static func refreshKnownAssignments(
        client: LEAPClient,
        knownByPreset: [String: [PresetAssignment]]
    ) async -> [String: [PresetAssignment]] {
        let allKnown = knownByPreset.values.flatMap { $0 }
        guard !allKnown.isEmpty else { return knownByPreset }

        var refreshed: [String: [PresetAssignment]] = [:]
        // Batch in chunks of 25 to keep the RA3 processor responsive
        let chunkSize = 25
        for start in stride(from: 0, to: allKnown.count, by: chunkSize) {
            let chunk = Array(allKnown[start..<min(start + chunkSize, allKnown.count)])
            await withTaskGroup(of: PresetAssignment?.self) { group in
                for item in chunk {
                    group.addTask {
                        do {
                            let resp = try await client.read(item.href, timeout: 6.0)
                            if resp.isSuccess, let body = resp.body {
                                return parseAssignment(from: body)
                            }
                            if resp.statusCodeInt == 404 {
                                return nil // Deleted on processor
                            }
                            return item // Transient error — preserve cached entry
                        } catch {
                            return item // Timeout/transport blip — preserve cached entry
                        }
                    }
                }
                for await updated in group {
                    if let updated {
                        refreshed[updated.presetHref, default: []].append(updated)
                    }
                }
            }
        }
        return refreshed
    }

    /// Scan runtime-created assignment IDs (2147483647 downwards) to catch assignments added externally
    /// (e.g., via the Lutron iOS app or LEAP). Scans downward in chunks, skipping already-known IDs,
    /// and continues past the lowest known/discovered runtime ID until consecutive empty IDs confirm
    /// the end of the active runtime block.
    static func scanRuntimeAssignments(
        client: LEAPClient,
        existing: [String: [PresetAssignment]],
        maxScanCount: Int = 1500
    ) async -> [String: [PresetAssignment]] {
        var merged = existing
        var knownHrefs = Set(existing.values.flatMap { $0.map(\.href) })
        let topId = 2_147_483_647
        let minId = topId - maxScanCount

        // Find lowest already-known runtime ID so we never stop early above active runtime assignments
        var lowestActiveId = topId
        var knownRuntimeCount = 0
        for href in knownHrefs {
            if let last = href.split(separator: "/").last, let id = Int(last),
               id <= topId && id >= topId - 100_000 {
                lowestActiveId = min(lowestActiveId, id)
                knownRuntimeCount += 1
            }
        }

        let chunkSize = 25
        let stopAfterEmpty = knownRuntimeCount == 0 ? 150 : 75
        var consecutiveEmptyBelowActive = 0
        var cursor = topId

        while cursor > minId {
            let chunkLow = max(minId, cursor - chunkSize + 1)
            let slice = Array((chunkLow...cursor).reversed())
            cursor = chunkLow - 1

            let toProbe = slice.filter { id in
                !knownHrefs.contains("/dimmedlevelassignment/\(id)") &&
                !knownHrefs.contains("/switchedlevelassignment/\(id)")
            }

            var foundInChunk: [PresetAssignment] = []
            if !toProbe.isEmpty {
                await withTaskGroup(of: PresetAssignment?.self) { group in
                    for id in toProbe {
                        let dimHref = "/dimmedlevelassignment/\(id)"
                        let swHref = "/switchedlevelassignment/\(id)"
                        group.addTask {
                            if let r = try? await client.read(dimHref, timeout: 5.0),
                               r.isSuccess, let body = r.body,
                               let parsed = parseAssignment(from: body) {
                                return parsed
                            }
                            if let r = try? await client.read(swHref, timeout: 5.0),
                               r.isSuccess, let body = r.body,
                               let parsed = parseAssignment(from: body) {
                                return parsed
                            }
                            return nil
                        }
                    }
                    for await found in group {
                        if let found {
                            foundInChunk.append(found)
                        }
                    }
                }
            }

            for found in foundInChunk {
                if knownHrefs.insert(found.href).inserted {
                    merged[found.presetHref, default: []].append(found)
                }
                if let last = found.href.split(separator: "/").last, let id = Int(last) {
                    lowestActiveId = min(lowestActiveId, id)
                }
            }

            let hadKnownInChunk = toProbe.count < slice.count
            if chunkLow >= lowestActiveId || !foundInChunk.isEmpty || hadKnownInChunk {
                consecutiveEmptyBelowActive = 0
            } else {
                consecutiveEmptyBelowActive += slice.count
                if consecutiveEmptyBelowActive >= stopAfterEmpty {
                    break
                }
            }
        }
        return merged
    }

    /// Push a target zone list onto a specific RA3 preset using minimal Create/Update/Delete LEAP diffs.
    static func syncPreset(
        client: LEAPClient,
        presetHref: String,
        desiredTargets: [BehaviorTarget],
        currentAssignments: [PresetAssignment]
    ) async throws -> [PresetAssignment] {
        var currentByZone: [String: PresetAssignment] = [:]
        for a in currentAssignments {
            currentByZone[a.zoneHref] = a
        }

        let desiredByZone = Dictionary(uniqueKeysWithValues: desiredTargets.map { ($0.zoneHref, $0) })
        var finalAssignments: [PresetAssignment] = []

        // 1. Delete assignments for zones removed from the behavior
        for (zoneHref, existing) in currentByZone where desiredByZone[zoneHref] == nil {
            let resp = try await client.delete(existing.href)
            if !resp.isSuccess && resp.statusCodeInt != 404 {
                throw LEAPError.serverError(resp.statusCode, "Failed deleting \(existing.href)")
            }
        }

        // 2. Create or Update desired targets
        for target in desiredTargets {
            if let existing = currentByZone[target.zoneHref], existing.kind == target.kind {
                if target.matches(existing) {
                    // Already matches hardware — zero network traffic!
                    finalAssignments.append(existing)
                } else {
                    // Update in place
                    let body = makeAssignmentPayload(presetHref: presetHref, target: target, existingHref: existing.href)
                    let resp = try await client.update(existing.href, body: body)
                    guard resp.isSuccess, let respBody = resp.body, let parsed = parseAssignment(from: respBody) else {
                        throw LEAPError.serverError(resp.statusCode, "Failed updating \(existing.href)")
                    }
                    finalAssignments.append(parsed)
                }
            } else {
                // If kind mismatched (rare), delete old first
                if let existing = currentByZone[target.zoneHref] {
                    _ = try? await client.delete(existing.href)
                }
                let createUrl = target.kind == .dimmed
                    ? "\(presetHref)/dimmedlevelassignment"
                    : "\(presetHref)/switchedlevelassignment"
                let body = makeAssignmentPayload(presetHref: presetHref, target: target, existingHref: nil)
                let resp = try await client.create(createUrl, body: body)
                guard resp.isSuccess, let respBody = resp.body, let parsed = parseAssignment(from: respBody) else {
                    throw LEAPError.serverError(resp.statusCode, "Failed creating assignment on \(presetHref)")
                }
                finalAssignments.append(parsed)
            }
        }

        return finalAssignments
    }

    static func updateButtonEngraving(client: LEAPClient, button: LutronButton, newText: String) async throws {
        let readResp = try await client.read(button.href)
        guard var btnDict = readResp.body?["Button"] as? [String: Any] else {
            throw LEAPError.serverError(readResp.statusCode, "Could not read \(button.href)")
        }
        btnDict["Engraving"] = ["Text": newText]
        let upd = try await client.update(button.href, body: ["Button": btnDict])
        if !upd.isSuccess {
            throw LEAPError.serverError(upd.statusCode, "Failed updating engraving on \(button.href)")
        }
    }

    static func renameArea(client: LEAPClient, areaHref: String, newName: String) async throws {
        let upd = try await client.update(areaHref, body: ["Area": ["Name": newName]])
        if !upd.isSuccess {
            throw LEAPError.serverError(upd.statusCode, "Failed renaming area \(areaHref)")
        }
    }

    static func renameZone(client: LEAPClient, zoneHref: String, newName: String) async throws {
        let upd = try await client.update(zoneHref, body: ["Zone": ["Name": newName]])
        if !upd.isSuccess {
            throw LEAPError.serverError(upd.statusCode, "Failed renaming zone \(zoneHref)")
        }
    }

    static func renameControlStation(client: LEAPClient, stationHref: String, newName: String) async throws {
        let upd = try await client.update(stationHref, body: ["ControlStation": ["Name": newName]])
        if !upd.isSuccess {
            throw LEAPError.serverError(upd.statusCode, "Failed renaming keypad station \(stationHref)")
        }
    }

    // MARK: - Parsing & Serialization Helpers

    static func parseAssignment(from body: [String: Any]) -> PresetAssignment? {
        if let d = body["DimmedLevelAssignment"] as? [String: Any],
           let href = d["href"] as? String,
           let parentHref = (d["Parent"] as? [String: Any])?["href"] as? String,
           let zoneHref = (d["AssignableResource"] as? [String: Any])?["href"] as? String {
            let level = d["Level"] as? Int ?? 0
            let fade = stringValue(d["FadeTime"]) ?? "2"
            let delay = stringValue(d["DelayTime"]) ?? "0"
            return PresetAssignment(
                href: href,
                presetHref: parentHref,
                zoneHref: zoneHref,
                kind: .dimmed,
                level: level,
                switchedOn: nil,
                fadeTime: fade,
                delayTime: delay
            )
        }
        if let s = body["SwitchedLevelAssignment"] as? [String: Any],
           let href = s["href"] as? String,
           let parentHref = (s["Parent"] as? [String: Any])?["href"] as? String,
           let zoneHref = (s["AssignableResource"] as? [String: Any])?["href"] as? String {
            let swStr = (s["SwitchedLevel"] as? String ?? "Off").lowercased()
            let delay = stringValue(s["DelayTime"]) ?? "0"
            return PresetAssignment(
                href: href,
                presetHref: parentHref,
                zoneHref: zoneHref,
                kind: .switched,
                level: nil,
                switchedOn: swStr == "on",
                fadeTime: "0",
                delayTime: delay
            )
        }
        return nil
    }

    private static func makeAssignmentPayload(
        presetHref: String,
        target: BehaviorTarget,
        existingHref: String?
    ) -> [String: Any] {
        switch target.kind {
        case .dimmed:
            var inner: [String: Any] = [
                "Parent": ["href": presetHref],
                "AssignableResource": ["href": target.zoneHref],
                "Level": max(0, min(100, target.level)),
                "FadeTime": target.fadeTime,
                "DelayTime": target.delayTime
            ]
            if let existingHref { inner["href"] = existingHref }
            return ["DimmedLevelAssignment": inner]
        case .switched:
            var inner: [String: Any] = [
                "Parent": ["href": presetHref],
                "AssignableResource": ["href": target.zoneHref],
                "SwitchedLevel": target.switchedOn ? "On" : "Off",
                "DelayTime": target.delayTime
            ]
            if let existingHref { inner["href"] = existingHref }
            return ["SwitchedLevelAssignment": inner]
        }
    }

    private static func parseTimestamp(_ dict: [String: Any]?) -> LutronTimestamp? {
        guard let d = dict,
              let y = d["Year"] as? Int,
              let mo = d["Month"] as? Int,
              let day = d["Day"] as? Int,
              let h = d["Hour"] as? Int,
              let mi = d["Minute"] as? Int,
              let s = d["Second"] as? Int else {
            return nil
        }
        return LutronTimestamp(Year: y, Month: mo, Day: day, Hour: h, Minute: mi, Second: s, Utc: d["Utc"] as? String)
    }

    private static func stringValue(_ any: Any?) -> String? {
        if let s = any as? String { return s }
        if let i = any as? Int { return String(i) }
        if let d = any as? Double { return String(d) }
        return nil
    }
}
