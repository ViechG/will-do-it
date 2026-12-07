import SwiftUI

enum Theme {
    static let paper = Color(nsColor: .windowBackgroundColor)
    static let card = Color.white
    static let ink = Color(red: 0.09, green: 0.09, blue: 0.10)
    static let secondary = Color(red: 0.36, green: 0.36, blue: 0.39)
    static let tertiary = Color(red: 0.52, green: 0.52, blue: 0.55)
    static let line = Color.primary.opacity(0.08)
    static let urgent = Color(nsColor: .systemRed)
    static let normal = Color(nsColor: .systemYellow)
    static let whenever = Color(nsColor: .systemGreen)
    static let today = Color(nsColor: .systemOrange)
    static let accent = Color.accentColor

    static func color(for category: TaskCategory) -> Color {
        switch category {
        case .urgent: return urgent
        case .normal: return normal
        case .whenever: return whenever
        }
    }
}

struct Banner: View {
    var title: String
    var detail: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.today.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}


enum DeadlineMeter {
    /// Progress from 0 (just set / far away) to 1 (due or overdue).
    static func progress(from start: Date, due: Date, now: Date) -> (value: Double, overdue: Bool) {
        if now >= due { return (1, true) }
        let span = due.timeIntervalSince(start)
        let total = span > 60 ? span : 7 * 24 * 3600
        let elapsed = now.timeIntervalSince(start)
        return (min(1, max(0, elapsed / total)), false)
    }

    static func remainingHelp(due: Date, now: Date) -> String {
        let seconds = due.timeIntervalSince(now)
        if seconds <= 0 { return "已逾期" }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return "距截止还有 \(minutes) 分钟" }
        let hours = minutes / 60
        if hours < 24 {
            let rest = minutes % 60
            return rest == 0 ? "距截止还有 \(hours) 小时" : "距截止还有 \(hours) 小时 \(rest) 分"
        }
        let days = hours / 24
        let restHours = hours % 24
        return restHours == 0 ? "距截止还有 \(days) 天" : "距截止还有 \(days) 天 \(restHours) 小时"
    }
}

struct DeadlineRing: View {
    var progress: Double
    var overdue: Bool
    var color: Color
    var done: Bool

    var body: some View {
        let ringColor = done ? Theme.secondary : (overdue ? Theme.urgent : color)
        ZStack {
            Circle()
                .fill(Color.primary.opacity(0.001))
            Circle()
                .stroke(ringColor.opacity(done ? 0.22 : 0.18), lineWidth: 2.25)
            if done {
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Theme.secondary)
            } else {
                Circle()
                    .trim(from: 0, to: min(1, max(0, progress)))
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 2.25, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if overdue {
                    Image(systemName: "exclamationmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Theme.urgent)
                }
            }
        }
        .frame(width: 18, height: 18)
        .frame(width: 24, height: 24)
        .contentShape(Circle())
    }
}
