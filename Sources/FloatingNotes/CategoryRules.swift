import Foundation

enum CategoryRules {
    static func automaticCategory(due: Date?, now: Date) -> TaskCategory {
        guard let due else { return .normal }
        return automaticCategory(for: due, now: now)
    }

    /// Same thresholds as the installed app: >5h whenever, >2h normal, otherwise urgent.
    static func automaticCategory(for date: Date, now: Date) -> TaskCategory {
        let remaining = date.timeIntervalSince(now)
        if remaining > 5 * 3600 { return .whenever }
        if remaining > 2 * 3600 { return .normal }
        return .urgent
    }
}
