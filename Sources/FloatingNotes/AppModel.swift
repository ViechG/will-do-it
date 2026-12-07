import Combine
import Foundation

enum CalendarPhase: Equatable {
    case idle
    case loading
    case ready
    case denied
    case restricted
    case noMatch
    case failed(String)

    var bannerTitle: String? {
        switch self {
        case .idle, .ready: return nil
        case .loading: return "正在读取日历…"
        case .denied: return "没有日历权限"
        case .restricted: return "日历访问受限制"
        case .noMatch: return "没有匹配的日历"
        case .failed: return "日历同步失败"
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var tasks: [TaskItem] = []
    @Published var plans: [PlanItem] = []
    @Published var events: [FeishuEvent] = []
    @Published var feishuDone: [String] = []
    @Published var loadError: String?
    @Published var calendarPhase: CalendarPhase = .idle
    @Published var matchedCalendarNames: [String] = []
    @Published var lastSync: Date?
    @Published var selectedDay: Date
    @Published var visibleMonth: Date
    @Published var tab: AppTab = .tasks
    @Published var readAllCalendars: Bool
    @Published var launchAtLogin: Bool
    @Published var launchAtLoginError: String?
    @Published var notificationError: String?
    @Published var showSettings = false
    @Published var editingTitleID: UUID?
    @Published var titleDraft = ""
    @Published var dueEditorID: UUID?
    @Published var scheduleCollapsed = false
    @Published var dueCollapsed = false
    @Published var unscheduledCollapsed = false
    @Published private(set) var now = Date()

    let canSave: Bool
    private var dirty = false
    private var saveItem: DispatchWorkItem?
    private var timer: Timer?
    private let defaults = UserDefaults.standard
    private let calendar = Calendar.current
    private let reminders = ReminderScheduler()
    private let eventSync = EventSync()

    init() {
        let today = Calendar.current.startOfDay(for: Date())
        selectedDay = today
        visibleMonth = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: today)) ?? today
        readAllCalendars = UserDefaults.standard.bool(forKey: "feishu.allCalendars")
        launchAtLogin = UserDefaults.standard.bool(forKey: "launchAtLogin")
        do {
            let loaded = try JSONStore.load()
            tasks = loaded.tasks
            plans = loaded.plans
            events = loaded.events
            feishuDone = loaded.feishuDone
            canSave = true
            dirty = loaded.migratedLegacyArray
        } catch {
            canSave = false
            loadError = "\(error)"
        }
        reminders.onDenied = { [weak self] in
            self?.notificationError = "通知权限被拒绝，到点提醒不会响。已有的提醒不会被清掉。"
        }
    }

    var incompleteCount: Int {
        tasks.reduce(0) { $0 + ($1.done ? 0 : 1) }
    }

    var showsCachedEvents: Bool {
        switch calendarPhase {
        case .denied, .restricted, .noMatch:
            return false
        case .idle, .loading, .ready, .failed:
            return true
        }
    }

    func start() {
        if dirty { scheduleSave() }
        if defaults.bool(forKey: "launchAtLogin") {
            setLaunchAtLogin(true)
        }
        remind()
        sync()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    func flush() {
        saveItem?.cancel()
        guard dirty, canSave else { return }
        do {
            try JSONStore.save(snapshot)
            dirty = false
        } catch {
            loadError = "保存失败：\(error.localizedDescription)"
        }
    }

    func refreshIfNeeded() {
        guard calendarPhase != .loading else { return }
        switch calendarPhase {
        case .ready:
            if let lastSync, Date().timeIntervalSince(lastSync) < 600 { return }
            sync()
        default:
            sync()
        }
    }

    func addTask(_ raw: String) {
        guard canSave else { return }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let parsed = NaturalTime.parseLeading(text, now: now, calendar: calendar)
        let due = parsed?.date
        let task = TaskItem(
            title: parsed?.title ?? text,
            category: due == nil ? .normal : CategoryRules.automaticCategory(for: due!, now: now),
            done: false,
            due: due,
            createdAt: now,
            categoryOverride: nil
        )
        tasks.insert(task, at: 0)
        if let due { select(day: due) }
        changed()
    }

    func addPlan(_ raw: String) {
        guard canSave else { return }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let parsed = NaturalTime.parseLeading(text, now: now, calendar: calendar)
        let start: Date
        let title: String
        if let parsed {
            start = parsed.date
            title = parsed.title
        } else {
            title = text
            var parts = calendar.dateComponents([.year, .month, .day], from: Date())
            parts.hour = 9
            parts.minute = 0
            start = calendar.date(from: parts) ?? Date()
        }
        plans.append(PlanItem(title: title, start: start, done: false, createdAt: now, override: nil))
        changed()
    }

    func addPlan(_ raw: String, on day: Date, at time: Date) {
        guard canSave else { return }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        var parts = calendar.dateComponents([.year, .month, .day], from: day)
        let clock = calendar.dateComponents([.hour, .minute], from: time)
        parts.hour = clock.hour
        parts.minute = clock.minute
        guard let start = calendar.date(from: parts) else { return }
        plans.append(PlanItem(title: text, start: start, done: false, createdAt: now, override: nil))
        changed()
    }

    func tasks(in category: TaskCategory) -> [TaskItem] {
        tasks
            .filter { !$0.done && effectiveCategory($0) == category }
            .sorted { lhs, rhs in
                switch (lhs.due, rhs.due) {
                case let (left?, right?): return left < right
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return lhs.createdAt > rhs.createdAt
                }
            }
    }

    var completedTasks: [TaskItem] {
        tasks.filter(\.done).sorted { $0.createdAt > $1.createdAt }
    }

    func toggleTask(_ id: UUID) {
        updateTask(id) { $0.done.toggle() }
    }

    func deleteTask(_ id: UUID) {
        tasks.removeAll { $0.id == id }
        changed()
    }

    func setDue(_ id: UUID, _ due: Date?) {
        updateTask(id) { TaskEditing.applyDue(&$0, due: due) }
    }

    func moveTask(_ id: UUID, to category: TaskCategory) {
        updateTask(id) { TaskEditing.applyDrag(&$0, to: category) }
    }

    func resetAuto(_ id: UUID) {
        updateTask(id) { TaskEditing.resetAuto(&$0, now: now) }
    }

    func beginEditTitle(_ task: TaskItem) {
        editingTitleID = task.id
        titleDraft = task.title
    }

    func commitTitle() {
        guard let id = editingTitleID else { return }
        let text = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            updateTask(id) { $0.title = text }
        }
        editingTitleID = nil
    }

    func clearCompleted() {
        tasks.removeAll { $0.done }
        plans.removeAll { $0.done }
        feishuDone.removeAll()
        changed()
    }

    func togglePlan(_ id: UUID) {
        guard let index = plans.firstIndex(where: { $0.id == id }) else { return }
        var copy = plans
        copy[index].done.toggle()
        plans = copy
        changed()
    }

    func deletePlan(_ id: UUID) {
        plans.removeAll { $0.id == id }
        changed()
    }

    /// Recurring Feishu events share an id. Done state is stored per occurrence
    /// as `id#<reference-date seconds>`. A legacy bare id (from the original app)
    /// only marks instances on or before today, so a future class is not struck through.
    static func eventDoneKey(id: String, start: Date) -> String {
        "\(id)#\(Int(start.timeIntervalSinceReferenceDate.rounded()))"
    }

    func toggleEvent(_ id: String, start: Date) {
        let key = Self.eventDoneKey(id: id, start: start)
        if let index = feishuDone.firstIndex(of: key) {
            feishuDone.remove(at: index)
        } else if isEventDone(id, start: start), let bare = feishuDone.firstIndex(of: id) {
            // Unchecking a legacy all-id mark: drop the bare id and keep
            // any other past instances independently if needed.
            feishuDone.remove(at: bare)
        } else {
            feishuDone.removeAll { $0 == id }
            feishuDone.append(key)
        }
        changed()
    }

    func isEventDone(_ id: String, start: Date) -> Bool {
        let key = Self.eventDoneKey(id: id, start: start)
        if feishuDone.contains(key) { return true }
        if feishuDone.contains(id) {
            return calendar.startOfDay(for: start) <= calendar.startOfDay(for: now)
        }
        return false
    }

    var todaySchedule: [ScheduleRow] {
        var rows: [ScheduleRow] = []
        for plan in plans where calendar.isDateInToday(plan.start) {
            rows.append(ScheduleRow(token: "plan-\(plan.id.uuidString)", start: plan.start, kind: .plan(plan)))
        }
        if showsCachedEvents {
            for (index, event) in events.enumerated() where calendar.isDateInToday(event.start) {
                let token = "event-\(index)-\(event.id)-\(event.start.timeIntervalSinceReferenceDate)"
                rows.append(ScheduleRow(token: token, start: event.start, kind: .event(event)))
            }
        }
        return rows.sorted { $0.start < $1.start }
    }

    var tasksDueToday: [TaskItem] {
        tasks
            .filter { task in
                guard !task.done, let due = task.due else { return false }
                return calendar.isDateInToday(due)
            }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }

    var unscheduledTasks: [TaskItem] {
        tasks
            .filter { !$0.done && $0.due == nil }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func hasItems(on day: Date) -> Bool {
        if tasks.contains(where: { task in
            guard let due = task.due else { return false }
            return calendar.isDate(due, inSameDayAs: day)
        }) { return true }
        if plans.contains(where: { calendar.isDate($0.start, inSameDayAs: day) }) { return true }
        guard showsCachedEvents else { return false }
        return events.contains { calendar.isDate($0.start, inSameDayAs: day) }
    }

    func entries(on date: Date) -> [DayEntry] {
        var result: [DayEntry] = []
        for task in tasks {
            guard let due = task.due, calendar.isDate(due, inSameDayAs: date) else { continue }
            result.append(DayEntry(
                id: "task-\(task.id.uuidString)",
                date: due,
                title: task.title,
                category: effectiveCategory(task),
                done: task.done,
                isPlan: false,
                isFeishu: false
            ))
        }
        for plan in plans where calendar.isDate(plan.start, inSameDayAs: date) {
            result.append(DayEntry(
                id: "plan-\(plan.id.uuidString)",
                date: plan.start,
                title: plan.title,
                category: effectiveCategory(plan),
                done: plan.done,
                isPlan: true,
                isFeishu: false
            ))
        }
        if showsCachedEvents {
            for (index, event) in events.enumerated() where calendar.isDate(event.start, inSameDayAs: date) {
                result.append(DayEntry(
                    id: "event-\(index)-\(event.id)-\(event.start.timeIntervalSinceReferenceDate)",
                    date: event.start,
                    title: event.title,
                    category: CategoryRules.automaticCategory(for: event.start, now: now),
                    done: isEventDone(event.id, start: event.start),
                    isPlan: false,
                    isFeishu: true
                ))
            }
        }
        return result.sorted { $0.date < $1.date }
    }

    func select(day: Date) {
        selectedDay = calendar.startOfDay(for: day)
        visibleMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: selectedDay)) ?? selectedDay
    }

    func shiftMonth(_ delta: Int) {
        guard let next = calendar.date(byAdding: .month, value: delta, to: visibleMonth) else { return }
        visibleMonth = next
    }

    func goToToday() {
        select(day: Date())
    }

    func setReadAll(_ enabled: Bool) {
        readAllCalendars = enabled
        defaults.set(enabled, forKey: "feishu.allCalendars")
        sync()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLogin = enabled
        defaults.set(enabled, forKey: "launchAtLogin")
        do {
            try LoginItem.set(enabled)
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
    }

    func sync() {
        guard calendarPhase != .loading else { return }
        calendarPhase = .loading
        let readAll = readAllCalendars
        eventSync.sync(readAll: readAll) { [weak self] result in
            Task { @MainActor in
                self?.applySync(result)
            }
        }
    }

    func effectiveCategory(_ task: TaskItem) -> TaskCategory {
        if task.categoryOverride == true { return task.category }
        if let due = task.due { return CategoryRules.automaticCategory(for: due, now: now) }
        return task.category
    }

    func effectiveCategory(_ plan: PlanItem) -> TaskCategory {
        if let override = plan.override { return override }
        return CategoryRules.automaticCategory(for: plan.start, now: now)
    }

    private func tickFromTimer() {
        Task { @MainActor in
            self.tick()
        }
    }

    private func tick() {
        now = Date()
        remind()
    }

    private func changed() {
        now = Date()
        dirty = true
        scheduleSave()
        remind()
    }

    private func updateTask(_ id: UUID, _ body: (inout TaskItem) -> Void) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        var copy = tasks
        body(&copy[index])
        tasks = copy
        changed()
    }

    private func remind() {
        reminders.reschedule(tasks: tasks, plans: plans, now: now)
    }

    private func scheduleSave() {
        saveItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.flush()
            }
        }
        saveItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
    }

    private var snapshot: Snapshot {
        Snapshot(tasks: tasks, plans: plans, events: events, feishuDone: feishuDone, migratedLegacyArray: false)
    }

    private func applySync(_ result: Result<SyncPayload, CalendarSyncError>) {
        switch result {
        case .failure(.denied):
            calendarPhase = .denied
        case .failure(.restricted):
            calendarPhase = .restricted
        case .failure(.message(let message)):
            calendarPhase = .failed(message)
        case .success(let payload):
            matchedCalendarNames = payload.calendarNames
            if payload.calendarNames.isEmpty && !readAllCalendars {
                calendarPhase = .noMatch
                return
            }
            events = payload.events
            calendarPhase = .ready
            lastSync = Date()
            changed()
        }
    }
}
