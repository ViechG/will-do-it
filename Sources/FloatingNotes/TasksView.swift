import SwiftUI
import UniformTypeIdentifiers

struct TasksView: View {
    @ObservedObject var model: AppModel
    @State private var draft = ""
    @State private var confirmClear = false
    @State private var targeted: TaskCategory?
    @State private var collapsedCompleted = false

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                inputBar
                ForEach(TaskCategory.allCases) { category in
                    section(category)
                }
                completedSection
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("添加任务，回车保存…", text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .onSubmit(commit)
            Button(action: commit) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.tint)
            }
            .buttonStyle(.plain)
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !model.canSave)
            .help("添加任务")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))
    }

    private func commit() {
        model.addTask(draft)
        draft = ""
    }

    private func section(_ category: TaskCategory) -> some View {
        let rows = model.tasks(in: category)
        let color = Theme.color(for: category)
        let isTarget = targeted == category
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                Text(category.title)
                    .font(.system(size: 12, weight: .semibold))
                Text("\(rows.count)")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
                Spacer()
            }

            if rows.isEmpty {
                Text("把任务拖到这里")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiary)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 5) {
                    ForEach(rows) { task in
                        TaskRow(model: model, task: task, category: category)
                    }
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(color.opacity(isTarget ? 0.13 : 0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(color.opacity(isTarget ? 0.9 : 0.2), lineWidth: isTarget ? 2 : 1)
        )
        .contentShape(Rectangle())
        .onDrop(of: [UTType.plainText], isTargeted: targetedBinding(category)) { providers in
            accept(providers, category: category)
        }
    }

    private var completedSection: some View {
        let items = model.completedTasks
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { collapsedCompleted.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: collapsedCompleted ? "chevron.right" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Theme.secondary)
                            .frame(width: 10)
                        Text("已完成")
                            .font(.system(size: 12, weight: .semibold))
                        Text("\(items.count)")
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Theme.secondary)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if !items.isEmpty {
                    Button("清除") { confirmClear = true }
                        .buttonStyle(.plain)
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.secondary)
                }
            }

            if !collapsedCompleted {
                if items.isEmpty {
                    Text("还没有已完成的任务")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiary)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 5) {
                        ForEach(items) { task in
                            TaskRow(model: model, task: task, category: model.effectiveCategory(task))
                        }
                    }
                }
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.025))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .alert("清除所有已完成任务？", isPresented: $confirmClear) {
            Button("清除", role: .destructive) { model.clearCompleted() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会永久删除所有已完成的任务和日程记录。")
        }
    }

    private func targetedBinding(_ category: TaskCategory) -> Binding<Bool> {
        Binding(
            get: { targeted == category },
            set: { isOn in
                if isOn {
                    targeted = category
                } else if targeted == category {
                    targeted = nil
                }
            }
        )
    }

    private func accept(_ providers: [NSItemProvider], category: TaskCategory) -> Bool {
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let text = object as? String, let id = UUID(uuidString: text) else { return }
            Task { @MainActor in
                model.moveTask(id, to: category)
            }
        }
        return true
    }
}

private struct TaskRow: View {
    @ObservedObject var model: AppModel
    var task: TaskItem
    var category: TaskCategory

    private var overdue: Bool {
        guard let due = task.due, !task.done else { return false }
        return due < model.now
    }

    private var ringHelp: String {
        guard let due = task.due else { return "标记完成" }
        return DeadlineMeter.remainingHelp(due: due, now: model.now)
    }

    @ViewBuilder
    private var taskMark: some View {
        if let due = task.due {
            let meter = DeadlineMeter.progress(from: task.createdAt, due: due, now: model.now)
            DeadlineRing(
                progress: meter.value,
                overdue: meter.overdue && !task.done,
                color: Theme.color(for: category),
                done: task.done
            )
        } else if task.done {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15))
                .foregroundStyle(Theme.secondary)
                .frame(width: 22, height: 22)
        } else {
            Image(systemName: "circle")
                .font(.system(size: 15))
                .foregroundStyle(Theme.color(for: category))
                .frame(width: 22, height: 22)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button {
                model.toggleTask(task.id)
            } label: {
                taskMark
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(ringHelp)

            VStack(alignment: .leading, spacing: 2) {
                if model.editingTitleID == task.id {
                    TextField("任务", text: $model.titleDraft)
                        .textFieldStyle(.plain)
                        .onSubmit { model.commitTitle() }
                        .onExitCommand { model.editingTitleID = nil }
                } else {
                    Text(task.title.isEmpty ? "未命名" : task.title)
                        .font(.system(size: 13))
                        .foregroundStyle(task.done ? Theme.secondary : Theme.ink)
                        .strikethrough(task.done)
                        .onTapGesture(count: 2) { model.beginEditTitle(task) }
                }

                if let due = task.due {
                    Button {
                        model.dueEditorID = task.id
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: overdue ? "exclamationmark.circle.fill" : "clock")
                                .font(.system(size: 9))
                            Text(overdue ? "已逾期 · \(DueFormat.string(due, now: model.now))" : DueFormat.string(due, now: model.now))
                                .font(.system(size: 10))
                        }
                        .foregroundStyle(overdue ? Color(nsColor: .systemRed) : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 2)

            if !task.done {
                Button {
                    model.dueEditorID = task.id
                } label: {
                    Image(systemName: "clock.badge")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondary)
                }
                .buttonStyle(.plain)
                .help("设置截止时间")
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.card)
        )
        .contentShape(Rectangle())
        .onDrag {
            NSItemProvider(object: task.id.uuidString as NSString)
        }
        .contextMenu {
            if !task.done {
                ForEach(TaskCategory.allCases) { item in
                    Button("移动到 \(item.title)") { model.moveTask(task.id, to: item) }
                }
                Divider()
                Button("按时间自动分类") { model.resetAuto(task.id) }
                Divider()
                Button("修改时间") { model.dueEditorID = task.id }
                Button("清除时间") { model.setDue(task.id, nil) }
                Button("改标题") { model.beginEditTitle(task) }
            }
            Divider()
            Button("删除", role: .destructive) { model.deleteTask(task.id) }
        }
        .popover(
            isPresented: Binding(
                get: { model.dueEditorID == task.id },
                set: { if !$0 { model.dueEditorID = nil } }
            ),
            arrowEdge: .bottom
        ) {
            DeadlineEditor(model: model, task: task)
        }
    }
}

private struct DeadlineEditor: View {
    @ObservedObject var model: AppModel
    var task: TaskItem
    @State private var date: Date

    init(model: AppModel, task: TaskItem) {
        self.model = model
        self.task = task
        _date = State(initialValue: task.due ?? Date().addingTimeInterval(3600))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("截止时间")
                .font(.system(size: 12, weight: .semibold))

            DatePicker("", selection: $date, displayedComponents: [.date, .hourAndMinute])
                .labelsHidden()
                .datePickerStyle(.compact)

            HStack(spacing: 6) {
                preset("30 分钟后") { Date().addingTimeInterval(30 * 60) }
                preset("1 小时后") { Date().addingTimeInterval(60 * 60) }
            }
            HStack(spacing: 6) {
                preset("今天 18:00") {
                    let calendar = Calendar.current
                    var components = calendar.dateComponents([.year, .month, .day], from: Date())
                    components.hour = 18
                    components.minute = 0
                    return calendar.date(from: components) ?? Date()
                }
                preset("明天 09:00") {
                    let calendar = Calendar.current
                    let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                    var components = calendar.dateComponents([.year, .month, .day], from: tomorrow)
                    components.hour = 9
                    components.minute = 0
                    return calendar.date(from: components) ?? Date()
                }
            }

            Text("到期前 30 / 15 / 5 分钟提醒；保存后按剩余时间自动归类")
                .font(.system(size: 10))
                .foregroundStyle(Theme.secondary)

            Divider()

            HStack {
                Button("清除") {
                    model.setDue(task.id, nil)
                    model.dueEditorID = nil
                }
                Spacer()
                Button("保存") {
                    model.setDue(task.id, date)
                    model.dueEditorID = nil
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(width: 280)
    }

    private func preset(_ label: String, _ value: @escaping () -> Date) -> some View {
        Button(label) {
            date = value()
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
}
