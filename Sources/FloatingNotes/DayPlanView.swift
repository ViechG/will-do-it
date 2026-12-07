import SwiftUI

struct DayPlanView: View {
    @ObservedObject var model: AppModel
    @State private var draft = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("今天 · \(DueFormat.dayTitle(Date()))")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(openCount) 项待办")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            HStack(spacing: 8) {
                TextField("添加今天的安排，例如 下午3点 回电话", text: $draft)
                    .textFieldStyle(.plain)
                    .onSubmit(commit)
                Button("添加", action: commit)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !model.canSave)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    CalendarStatus(model: model)
                    scheduleGroup
                    dueGroup
                    unscheduledGroup
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 28)
            }
        }
    }

    private var openCount: Int {
        model.todaySchedule.filter { row in
            switch row.kind {
            case .plan(let plan): return !plan.done
            case .event(let event): return !model.isEventDone(event.id, start: event.start)
            }
        }.count + model.tasksDueToday.count + model.unscheduledTasks.count
    }

    private func commit() {
        model.addPlan(draft)
        draft = ""
    }

    private var scheduleGroup: some View {
        let rows = model.todaySchedule
        return group(title: "今日日程", count: rows.count, collapsed: $model.scheduleCollapsed, empty: "今天还没有日程") {
            ForEach(rows) { row in
                switch row.kind {
                case .plan(let plan):
                    planRow(plan)
                case .event(let event):
                    eventRow(event)
                }
            }
        }
    }

    private var dueGroup: some View {
        let rows = model.tasksDueToday
        return group(title: "今日到期", count: rows.count, collapsed: $model.dueCollapsed, empty: "今天没有到期的任务") {
            ForEach(rows) { task in
                taskLine(task, time: task.due.map { DueFormat.clockString($0) })
            }
        }
    }

    private var unscheduledGroup: some View {
        let rows = model.unscheduledTasks
        return group(title: "待安排", count: rows.count, collapsed: $model.unscheduledCollapsed, empty: "没有未安排的工作") {
            ForEach(rows) { task in
                taskLine(task, time: nil)
            }
        }
    }

    private func group<Content: View>(
        title: String,
        count: Int,
        collapsed: Binding<Bool>,
        empty: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                collapsed.wrappedValue.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: collapsed.wrappedValue ? "chevron.right" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 10)
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("\(count)")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondary)
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            if !collapsed.wrappedValue {
                if count == 0 {
                    Text(empty)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                        .padding(.leading, 16)
                } else {
                    content()
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
    }

    private func planRow(_ plan: PlanItem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(DueFormat.clockString(plan.start))
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.secondary)
                .frame(width: 40, alignment: .leading)
            check(done: plan.done, start: plan.createdAt, due: plan.start, color: Theme.color(for: model.effectiveCategory(plan))) { model.togglePlan(plan.id) }
            VStack(alignment: .leading, spacing: 2) {
                Text(plan.title.isEmpty ? "未命名" : plan.title)
                    .font(.system(size: 13))
                    .foregroundStyle(plan.done ? Theme.secondary : Theme.ink)
                    .strikethrough(plan.done)
                Text("安排")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
        }
        .contextMenu {
            Button("删除安排", role: .destructive) { model.deletePlan(plan.id) }
        }
    }

    private func eventRow(_ event: FeishuEvent) -> some View {
        let done = model.isEventDone(event.id, start: event.start)
        return HStack(alignment: .top, spacing: 8) {
            Text(event.allDay ? "全天" : DueFormat.clockString(event.start))
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.secondary)
                .frame(width: 40, alignment: .leading)
            check(done: done) { model.toggleEvent(event.id, start: event.start) }
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title.isEmpty ? "未命名日程" : event.title)
                    .font(.system(size: 13))
                    .foregroundStyle(done ? Theme.secondary : Theme.ink)
                    .strikethrough(done)
                Text(event.calendarName.isEmpty ? "日程" : event.calendarName)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
        }
        .contextMenu {
            Button(done ? "标成未完成" : "只在本地标完成") {
                model.toggleEvent(event.id, start: event.start)
            }
        }
    }

    private func taskLine(_ task: TaskItem, time: String?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            if let time {
                Text(time)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 40, alignment: .leading)
            }
            check(done: task.done, start: task.createdAt, due: task.due, color: Theme.color(for: model.effectiveCategory(task))) { model.toggleTask(task.id) }
            Text(task.title.isEmpty ? "未命名" : task.title)
                .font(.system(size: 13))
                .foregroundStyle(Theme.ink)
            Spacer()
        }
    }

    private func check(
        done: Bool,
        start: Date? = nil,
        due: Date? = nil,
        color: Color = Theme.accent,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Group {
                if let start, let due {
                    let meter = DeadlineMeter.progress(from: start, due: due, now: model.now)
                    DeadlineRing(
                        progress: meter.value,
                        overdue: meter.overdue && !done,
                        color: color,
                        done: done
                    )
                } else if done {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.secondary)
                } else {
                    Image(systemName: "circle")
                        .font(.system(size: 15))
                        .foregroundStyle(color)
                }
            }
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(due.map { DeadlineMeter.remainingHelp(due: $0, now: model.now) } ?? "标记完成")
    }
}
