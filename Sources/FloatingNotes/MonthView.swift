import SwiftUI

struct MonthView: View {
    @ObservedObject var model: AppModel
    @State private var draft = ""
    @State private var time: Date = MonthView.nineAM()

    private let symbols = ["日", "一", "二", "三", "四", "五", "六"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                monthBar
                CalendarStatus(model: model)

                HStack(spacing: 0) {
                    ForEach(symbols, id: \.self) { symbol in
                        Text(symbol)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }

                let cells = monthCells(model.visibleMonth)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                        if let day {
                            dayCell(day)
                        } else {
                            Color.clear.frame(height: 48)
                        }
                    }
                }

                Divider().opacity(0.45)

                selectedDaySection
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
    }

    private var monthBar: some View {
        HStack(spacing: 8) {
            monthStep(-1)
            Text(DueFormat.monthTitle(model.visibleMonth))
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .frame(minWidth: 108)
            monthStep(1)
            Spacer(minLength: 8)
            Button("今天") { model.goToToday() }
                .buttonStyle(.bordered)
                .controlSize(.regular)
        }
        .frame(minHeight: 40)
    }

    private func monthStep(_ delta: Int) -> some View {
        Button {
            model.shiftMonth(delta)
        } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(delta < 0 ? "上个月" : "下个月")
    }

    private var selectedDaySection: some View {
        let entries = model.entries(on: model.selectedDay)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(DueFormat.dayTitle(model.selectedDay))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(entries.count) 项")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
            }

            HStack(spacing: 8) {
                DatePicker("", selection: $time, displayedComponents: [.hourAndMinute])
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .frame(width: 76)
                TextField("给这一天添加日程…", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onSubmit(addPlan)
                Button(action: addPlan) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.tint)
                }
                .buttonStyle(.plain)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !model.canSave)
                .help("添加日程")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))

            if entries.isEmpty {
                Text("这一天还没有任务")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            } else {
                VStack(spacing: 5) {
                    ForEach(entries) { entry in
                        dayEntryRow(entry)
                    }
                }
            }
        }
    }

    private func dayEntryRow(_ entry: DayEntry) -> some View {
        HStack(spacing: 7) {
            Circle()
                .fill(Theme.color(for: entry.category))
                .frame(width: 6, height: 6)
            Text(DueFormat.clockString(entry.date))
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(Theme.secondary)
            Text(entry.title.isEmpty ? "未命名" : entry.title)
                .font(.system(size: 12))
                .strikethrough(entry.done)
                .foregroundStyle(entry.done ? Theme.secondary : Theme.ink)
                .lineLimit(2)
            Spacer(minLength: 4)
            if entry.isFeishu {
                Text("飞书")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
            } else if entry.isPlan {
                Text("计划")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.tertiary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    private func dayCell(_ day: Date) -> some View {
        let calendar = Calendar.current
        let isToday = calendar.isDateInToday(day)
        let isSelected = calendar.isDate(day, inSameDayAs: model.selectedDay)
        let number = calendar.component(.day, from: day)
        let marks = model.entries(on: day)
        return Button {
            model.select(day: day)
        } label: {
            VStack(spacing: 2) {
                Text("\(number)")
                    .font(.system(size: 12, weight: isToday ? .bold : (isSelected ? .semibold : .regular)))
                    .foregroundStyle(isToday ? Color.accentColor : Theme.ink)
                Rectangle()
                    .fill(isToday ? Theme.today : Color.clear)
                    .frame(width: 14, height: 2)
                    .clipShape(Capsule())
                HStack(spacing: 2) {
                    ForEach(Array(marks.prefix(3).enumerated()), id: \.offset) { _, entry in
                        Circle()
                            .fill(Theme.color(for: entry.category))
                            .frame(width: 4, height: 4)
                    }
                    if marks.count > 3 {
                        Text("+")
                            .font(.system(size: 7))
                            .foregroundStyle(Theme.secondary)
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Sunday-first grid. `Calendar.weekday` is Sunday = 1 in the Gregorian calendar,
    /// independent of the locale's firstWeekday.
    private func monthCells(_ month: Date) -> [Date?] {
        let calendar = Calendar.current
        guard
            let start = calendar.date(from: calendar.dateComponents([.year, .month], from: month)),
            let range = calendar.range(of: .day, in: .month, for: start)
        else { return [] }
        let blanks = calendar.component(.weekday, from: start) - 1
        var cells: [Date?] = Array(repeating: nil, count: blanks)
        for day in range {
            cells.append(calendar.date(byAdding: .day, value: day - 1, to: start))
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }

    private func addPlan() {
        model.addPlan(draft, on: model.selectedDay, at: time)
        draft = ""
    }

    private static func nineAM() -> Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = 9
        components.minute = 0
        return Calendar.current.date(from: components) ?? Date()
    }
}

struct CalendarStatus: View {
    @ObservedObject var model: AppModel

    var body: some View {
        switch model.calendarPhase {
        case .idle:
            EmptyView()
        case .loading:
            Banner(title: "正在读取日历…", detail: "范围是昨天到往后 30 天。不会创建或修改任何事件。")
        case .ready:
            EmptyView()
        case .denied:
            Banner(
                title: "没有日历权限",
                detail: "在系统设置里允许 Will Do It 读取日历。本地任务和手动安排不受影响。",
                actionTitle: "打开系统设置",
                action: { SystemUI.openCalendarPrivacy() }
            )
        case .restricted:
            Banner(
                title: "日历访问受限制",
                detail: "这台 Mac 不允许读取日历。任务列表仍然可用。"
            )
        case .noMatch:
            Banner(
                title: "没有匹配的日历",
                detail: "默认只读取名称里带飞书、Lark 或 CalDAV 的日历。",
                actionTitle: "改为读取全部",
                action: { model.setReadAll(true) }
            )
        case .failed(let message):
            Banner(
                title: "日历同步失败",
                detail: message,
                actionTitle: "重试",
                action: { model.sync() }
            )
        }
    }
}
