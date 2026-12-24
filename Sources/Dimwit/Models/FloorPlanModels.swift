import Foundation
import CoreGraphics

struct ApartmentSpec: Codable, Sendable {
    let name: String
    let address: String
    let unit: String
    let ceilingHeight: Double
    let bounds: PlanBounds
    let rooms: [RoomZone]
    let walls: [WallSegment]
    let fixtures: [PlanFixture]
}

struct PlanBounds: Codable, Sendable {
    let minX: Double
    let maxX: Double
    let minY: Double
    let maxY: Double

    var width: Double { maxX - minX }
    var height: Double { maxY - minY }
}

struct RoomZone: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    let shortName: String?
    let printedDims: String?
    let material: String
    let polygon: [[Double]]
    let labelPos: [Double]
    let category: String
    let notes: String?

    var cgPolygon: [CGPoint] {
        polygon.compactMap { pair in
            guard pair.count >= 2 else { return nil }
            return CGPoint(x: pair[0], y: pair[1])
        }
    }

    var labelPoint: CGPoint {
        guard labelPos.count >= 2 else { return .zero }
        return CGPoint(x: labelPos[0], y: labelPos[1])
    }
}

struct WallOpening: Codable, Identifiable, Sendable {
    let id: String
    let kind: String // "window" | "door"
    let doorKind: String?
    let offset: Double
    let width: Double
    let hinge: String?
    let swingDir: Double?
    let defaultOpenDeg: Double?
    let label: String?
}

struct WallSegment: Codable, Identifiable, Sendable {
    let id: String
    let kind: String // "exterior" | "core" | "interior" | "half-wall" | "glass"
    let x1: Double
    let y1: Double
    let x2: Double
    let y2: Double
    let openings: [WallOpening]?

    var rect: CGRect {
        CGRect(
            x: min(x1, x2),
            y: min(y1, y2),
            width: abs(x2 - x1),
            height: abs(y2 - y1)
        )
    }

    var isHorizontal: Bool {
        abs(x2 - x1) >= abs(y2 - y1)
    }
}

struct PlanFixture: Codable, Identifiable, Sendable {
    let id: String
    let kind: String
    let label: String?
    let x: Double
    let y: Double
    let w: Double
    let d: Double
    let facing: String?

    var rect: CGRect {
        CGRect(x: x, y: y, width: w, height: d)
    }
}
