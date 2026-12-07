import Foundation

struct ReminderSpec: Equatable {
    var identifier: String
    var title: String
    var body: String
    var fire: Date
}

enum ReminderPlan {
    /// 30 / 15 / 5 minutes before a task due date or a plan start.
    /// Feishu events are not notified here; the calendar app already owns those.
    static func specs(tasks: [TaskItem], plans: [PlanItem], now: Date, limit: Int = 60) -> [ReminderSpec] {
        var all: [ReminderSpec] = []
        for task in tasks where !task.done {
            guard let due = task.due else { continue }
            all.append(contentsOf: leads(token: "task.\(task.id.uuidString)", title: task.title, due: due, now: now))
        }
        for plan in plans where !plan.done {
            all.append(contentsOf: leads(token: "plan.\(plan.id.uuidString)", title: plan.title, due: plan.start, now: now))
        }
        all.sort { $0.fire < $1.fire }
        return Array(all.prefix(limit))
    }

    private static func leads(token: String, title: String, due: Date, now: Date) -> [ReminderSpec] {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = name.isEmpty ? "未命名" : name
        return [30, 15, 5].compactMap { minutes in
            let fire = due.addingTimeInterval(TimeInterval(-minutes * 60))
            guard fire > now.addingTimeInterval(1) else { return nil }
            return ReminderSpec(
                identifier: "wdi.\(token).\(minutes)",
                title: "任务提醒",
                body: "「\(shown)」还有 \(minutes) 分钟",
                fire: fire
            )
        }
    }
}
