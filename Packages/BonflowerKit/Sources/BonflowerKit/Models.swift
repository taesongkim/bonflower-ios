import Foundation

// The slices of bonflower.com's JSON the widget reads. Every field the server might leave out is optional, and
// unknown keys are ignored, so a server change that adds fields never breaks an installed widget.
// Source of truth: bonflower-2 src/journey.ts board() and src/home.ts GET /api/home.

/// A player's color: an OKLCH hue number (the usual case) or, in a few places on the web, a CSS token name.
public enum Hue: Codable, Equatable, Sendable {
    case degrees(Int)
    case token(String)

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let n = try? c.decode(Int.self) { self = .degrees(n) }
        else if let d = try? c.decode(Double.self) { self = .degrees(Int(d.rounded())) }
        else { self = .token(try c.decode(String.self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .degrees(let n): try c.encode(n)
        case .token(let s): try c.encode(s)
        }
    }

    public var degrees: Int? { if case .degrees(let n) = self { return n } else { return nil } }
}

// MARK: GET /api/home

public struct HomeResponse: Decodable, Sendable {
    public var spaces: [Space]
    public var today: String?

    public struct Space: Decodable, Sendable {
        public var id: String
        public var name: String?
        /// lobby | live | finished | final
        public var state: String?
        public var startDate: String?
        public var endDate: String?
        public var hue: Hue?
    }
}

// MARK: GET /api/board

public struct BoardResponse: Decodable, Sendable {
    public var journey: Journey
    /// The day it is for you, in your own time zone (YYYY-MM-DD).
    public var today: String
    public var members: [Member]

    public struct Journey: Decodable, Sendable {
        public var id: String
        public var name: String?
        public var startDate: String
        public var endDate: String
        /// lobby | active | ended
        public var status: String?
        public var settings: Settings?
    }

    public struct Settings: Decodable, Sendable {
        /// How many lives everyone starts with.
        public var missedLimit: Int?
    }

    public struct Member: Decodable, Sendable {
        public var userId: String
        public var displayName: String?
        public var hue: Hue?
        public var isYou: Bool?
        public var standing: Standing?
        public var commitments: [Commitment]?
        /// commitmentId → day → "done" | "skip" | "fail" | "autoFail"
        public var cells: [String: [String: String]]?
    }

    public struct Standing: Decodable, Sendable {
        /// lobby | in | paused | out | done
        public var state: String?
        public var livesLost: Int?
        public var missedDays: [String]?
    }

    public struct Commitment: Decodable, Sendable {
        public var id: String
        /// Null on a friend's private row. Your own rows always have it.
        public var text: String?
        public var order: Int?
        public var `private`: Bool?
        public var createdDay: String?
        public var archivedDay: String?
        public var removedDay: String?
        public var code: String?
        public var icon: String?
    }
}
