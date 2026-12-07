import Foundation

enum TaskCategory: String, Codable, CaseIterable, Identifiable, Equatable {
    case urgent, normal, whenever

    var id: String { rawValue }

    var title: String {
        switch self {
        case .urgent: return "Urgent"
        case .normal: return "Normal"
        case .whenever: return "Whenever"
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case tasks
    case calendar
    case plan

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tasks: return "Tasks"
        case .calendar: return "Calendar"
        case .plan: return "Day Plan"
        }
    }
}

/// Official task record. `categoryOverride` is a Bool, never a category name.
struct TaskItem: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var category: TaskCategory = .normal
    var done: Bool = false
    var due: Date?
    var createdAt: Date = Date()
    var categoryOverride: Bool?
}

/// Official plan record. `override` is the dragged category, or nil to follow the clock.
struct PlanItem: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var start: Date
    var done: Bool = false
    var createdAt: Date = Date()
    var override: TaskCategory?
}

struct FeishuEvent: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var calendarName: String
    var allDay: Bool
}

struct StoreFile: Codable, Equatable {
    var tasks: [TaskItem]
    var plans: [PlanItem]
    var feishuEvents: [FeishuEvent]?
    var feishuDone: [String]?
}

struct Snapshot: Equatable {
    var tasks: [TaskItem]
    var plans: [PlanItem]
    var events: [FeishuEvent]
    var feishuDone: [String]
    var migratedLegacyArray: Bool

    static let empty = Snapshot(tasks: [], plans: [], events: [], feishuDone: [], migratedLegacyArray: false)

    var file: StoreFile {
        StoreFile(tasks: tasks, plans: plans, feishuEvents: events, feishuDone: feishuDone)
    }
}

enum TaskEditing {
    /// Changing the due date clears the manual lock. A nil override is omitted on save.
    static func applyDue(_ task: inout TaskItem, due: Date?) {
        task.due = due
        task.categoryOverride = nil
    }

    static func applyDrag(_ task: inout TaskItem, to category: TaskCategory) {
        task.category = category
        task.categoryOverride = true
    }

    static func resetAuto(_ task: inout TaskItem, now: Date) {
        task.categoryOverride = nil
        if let due = task.due {
            task.category = CategoryRules.automaticCategory(due: due, now: now)
        }
    }
}

enum ScheduleKind: Equatable {
    case plan(PlanItem)
    case event(FeishuEvent)
}

struct ScheduleRow: Identifiable, Equatable {
    var token: String
    var start: Date
    var kind: ScheduleKind

    var id: String { token }
}

struct DayEntry: Identifiable, Equatable {
    var id: String
    var date: Date
    var title: String
    var category: TaskCategory
    var done: Bool
    var isPlan: Bool
    var isFeishu: Bool
}
