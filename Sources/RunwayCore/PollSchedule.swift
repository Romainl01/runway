import Foundation

/// Adaptive interval: 4 min while usage moved in the last 10 min, 5 min otherwise; exponential
/// backoff on 429 / 5xx, capped at 15 min. The server's Retry-After and the call budget are the
/// `CallGate`'s job: the loop never sleeps less than the gate asks.
public struct PollSchedule: Sendable, Equatable {
    /// 4 min: a 5 h session moves about 1 % a minute at most. That is 15 calls an hour out of the
    /// 20 the `CallGate` allows, so a click or a popover open is answered within its 60 s gap.
    public static let fastInterval: TimeInterval = 240
    public static let slowInterval: TimeInterval = 300
    public static let activityWindow: TimeInterval = 600
    public static let maxBackoff: TimeInterval = 900
    /// Expired token / Claude Code missing: nothing to fetch, just watch the keychain.
    public static let idleInterval: TimeInterval = 120

    public private(set) var lastChangeAt: Date?
    public private(set) var consecutiveThrottles = 0

    public init() {}

    public mutating func recordSuccess(changed: Bool, now: Date) {
        consecutiveThrottles = 0
        if changed { lastChangeAt = now }
    }

    public mutating func recordThrottle() {
        consecutiveThrottles += 1
    }

    public func nextInterval(now: Date) -> TimeInterval {
        if consecutiveThrottles > 0 {
            let exponent = Double(min(consecutiveThrottles - 1, 10))
            return min(Self.maxBackoff, Self.fastInterval * pow(2, exponent))
        }
        if let lastChangeAt, now.timeIntervalSince(lastChangeAt) < Self.activityWindow {
            return Self.fastInterval
        }
        return Self.slowInterval
    }
}
