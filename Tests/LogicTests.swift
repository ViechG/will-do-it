import Foundation

@main
enum LogicTests {
    static func main() {
        var failed = 0
        func check(_ name: String, _ condition: Bool, _ detail: String = "") {
            if condition { return }
            failed += 1
            FileHandle.standardError.write(Data("FAIL \(name) \(detail)\n".utf8))
        }

        let calendar = shanghai()
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 9, minute: 0))!

        if let parsed = NaturalTime.parseLeading("明天下午3点 回电话", now: now, calendar: calendar) {
            check("cn title", parsed.title == "回电话", parsed.title)
            check("cn hour", clock(parsed.date, calendar) == "2026-11-25 15:00", clock(parsed.date, calendar))
        } else {
            check("cn parse", false)
        }
        if let parsed = NaturalTime.parseLeading("tomorrow 3pm call mom", now: now, calendar: calendar) {
            check("en title", parsed.title == "call mom", parsed.title)
            check("en hour", clock(parsed.date, calendar) == "2026-11-25 15:00", clock(parsed.date, calendar))
        } else {
            check("en parse", false)
        }
        check("no time", NaturalTime.parseLeading("回电话", now: now, calendar: calendar) == nil)

        let anchor = Date(timeIntervalSince1970: 1_700_000_000)
        check("6h", CategoryRules.automaticCategory(for: anchor.addingTimeInterval(6 * 3600), now: anchor) == .whenever)
        check("5h", CategoryRules.automaticCategory(for: anchor.addingTimeInterval(5 * 3600), now: anchor) == .normal)
        check("5h+1s", CategoryRules.automaticCategory(for: anchor.addingTimeInterval(5 * 3600 + 1), now: anchor) == .whenever)
        check("2h", CategoryRules.automaticCategory(for: anchor.addingTimeInterval(2 * 3600), now: anchor) == .urgent)
        check("2h+1s", CategoryRules.automaticCategory(for: anchor.addingTimeInterval(2 * 3600 + 1), now: anchor) == .normal)
        check("overdue", CategoryRules.automaticCategory(for: anchor.addingTimeInterval(-3600), now: anchor) == .urgent)
        check("no due", CategoryRules.automaticCategory(due: nil, now: anchor) == .normal)

        var task = sampleTask(due: anchor.addingTimeInterval(10 * 3600))
        task.categoryOverride = true
        task.category = .urgent
        TaskEditing.applyDue(&task, due: anchor.addingTimeInterval(10 * 3600))
        check("due clears override", task.categoryOverride == nil, "")
        TaskEditing.applyDrag(&task, to: .normal)
        check("drag sets bool", task.categoryOverride == true && task.category == .normal, "")

        checkLiveFile(check)
        checkOfficialKeys(check)
        checkLegacy(check)
        checkMalformed(check)
        checkReminders(anchor, check)
        checkSave(check)

        if failed == 0 {
            print("ok")
        } else {
            FileHandle.standardError.write(Data("\(failed) failed\n".utf8))
            exit(1)
        }
    }

    static func checkLiveFile(_ check: (String, Bool, String) -> Void) {
        let url = URL(fileURLWithPath: "Tests/fixtures/tasks-demo.json")
        do {
            let data = try Data(contentsOf: url)
            let snapshot = try JSONStore.decode(data)
            check("live tasks empty", snapshot.tasks.isEmpty && snapshot.plans.isEmpty, "")
            check("demo event count", snapshot.events.isEmpty, "\(snapshot.events.count)")
            check("demo feishuDone empty", snapshot.feishuDone.isEmpty, "\(snapshot.feishuDone.count)")
            check("recurring ids kept", Set(snapshot.events.map(\.id)).count == 5, "")
            let first = snapshot.events[0]
            check("calendarName", first.calendarName == "郭威尔", first.calendarName)
            check("all day", first.allDay, "")
            check("reference date", first.start.timeIntervalSinceReferenceDate == 816_192_000, "\(first.start.timeIntervalSinceReferenceDate)")
            check("demo tasks loaded", snapshot.tasks.count >= 1, "\(snapshot.tasks.count)")

            let encoded = try JSONStore.encode(snapshot)
            let text = String(data: encoded, encoding: .utf8) ?? ""
            check("rewritten calendarName", text.contains("\"calendarName\""), "")
            check("no invented calendar key", !text.contains("\"calendar\" :"), "")
            check("no completed key", !text.contains("\"completed\""), "")
            check("no manualCategory key", !text.contains("manualCategory"), "")
            check("reference number kept", text.contains("816192000"), "")
            check("not an iso date", !text.contains("2026-11-12"), "")
            let again = try JSONStore.decode(encoded)
            check("round trip demo", again.tasks.count == snapshot.tasks.count && again.feishuDone.isEmpty, "")
            check("round trip instant", again.events[0].start.timeIntervalSinceReferenceDate == 816_192_000, "")
        } catch {
            check("live file", false, "\(error)")
        }
    }

    static func checkOfficialKeys(_ check: (String, Bool, String) -> Void) {
        var task = sampleTask(due: Date(timeIntervalSinceReferenceDate: 816_192_000))
        task.categoryOverride = true
        task.category = .urgent
        let plan = PlanItem(
            id: UUID(uuidString: "BBBBBBBB-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            title: "开会",
            start: Date(timeIntervalSinceReferenceDate: 816_200_000),
            done: false,
            createdAt: Date(timeIntervalSinceReferenceDate: 816_000_000),
            override: .whenever
        )
        let snapshot = Snapshot(tasks: [task], plans: [plan], events: [], feishuDone: [], migratedLegacyArray: false)
        do {
            let text = String(data: try JSONStore.encode(snapshot), encoding: .utf8) ?? ""
            check("writes done", text.contains("\"done\" : false"), "")
            check("writes bool override", text.contains("\"categoryOverride\" : true"), "")
            check("override is not a category string", !text.contains("\"categoryOverride\" : \"urgent\""), "")
            check("plan override kept", text.contains("\"override\" : \"whenever\""), "")
            check("still no completed", !text.contains("\"completed\""), "")
            let decoded = try JSONStore.decode(Data(text.utf8))
            check("bool survived", decoded.tasks.first?.categoryOverride == true && decoded.tasks.first?.category == .urgent, "")
            check("plan override survived", decoded.plans.first?.override == .whenever, "")

            var plain = sampleTask(due: nil)
            plain.categoryOverride = nil
            let plainText = String(data: try JSONStore.encode(Snapshot(tasks: [plain], plans: [], events: [], feishuDone: [], migratedLegacyArray: false)), encoding: .utf8) ?? ""
            check("nil override omitted", !plainText.contains("categoryOverride"), "")
        } catch {
            check("official keys", false, "\(error)")
        }
    }

    static func checkLegacy(_ check: (String, Bool, String) -> Void) {
        let id = "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC"
        let data = Data("""
        [{"id":"\(id)","title":"旧任务","category":"whenever","done":false,"createdAt":750000000}]
        """.utf8)
        do {
            let snapshot = try JSONStore.decode(data)
            check("legacy flag", snapshot.migratedLegacyArray, "")
            check("legacy title", snapshot.tasks.first?.title == "旧任务", "")
            check("legacy category", snapshot.tasks.first?.category == .whenever, "")
            check("legacy done", snapshot.tasks.first?.done == false, "")
            let text = String(data: try JSONStore.encode(snapshot), encoding: .utf8) ?? ""
            check("legacy becomes document", text.contains("\"tasks\"") && text.contains("\"done\""), "")
        } catch {
            check("legacy", false, "\(error)")
        }
    }

    static func checkMalformed(_ check: (String, Bool, String) -> Void) {
        do {
            _ = try JSONStore.decode(Data(#"{"tasks":"nope"}"#.utf8))
            check("malformed throws", false, "decoded")
        } catch {
            check("malformed throws", true, "")
        }
    }

    static func checkReminders(_ now: Date, _ check: (String, Bool, String) -> Void) {
        let soon = sampleTask(due: now.addingTimeInterval(20 * 60))
        let specs = ReminderPlan.specs(tasks: [soon], plans: [], now: now)
        let bodies = Set(specs.map(\.body))
        check("20min leads", bodies == ["「回电话」还有 15 分钟", "「回电话」还有 5 分钟"], bodies.sorted().joined(separator: ","))
        var done = soon
        done.done = true
        check("completed silent", ReminderPlan.specs(tasks: [done], plans: [], now: now).isEmpty, "")
        let almost = sampleTask(due: now.addingTimeInterval(3 * 60))
        check("too late", ReminderPlan.specs(tasks: [almost], plans: [], now: now).isEmpty, "")
    }

    static func checkSave(_ check: (String, Bool, String) -> Void) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("wdi-tests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("tasks.json")
        do {
            try JSONStore.save(.empty, to: url)
            var snapshot = try JSONStore.load(from: url)
            snapshot.tasks = [sampleTask(due: nil)]
            try JSONStore.save(snapshot, to: url)
            let backup = directory.appendingPathComponent("tasks.json.preview-backup")
            check("backup once", FileManager.default.fileExists(atPath: backup.path), "")
            let loaded = try JSONStore.load(from: url)
            check("saved task", loaded.tasks.count == 1 && loaded.tasks[0].done == false, "")
            let text = String(data: try JSONStore.encode(loaded), encoding: .utf8) ?? ""
            check("saved official done", text.contains("\"done\""), "")
            try? FileManager.default.removeItem(at: directory)
        } catch {
            check("save", false, "\(error)")
        }
    }

    static func sampleTask(due: Date?) -> TaskItem {
        TaskItem(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            title: "回电话",
            category: .normal,
            done: false,
            due: due,
            createdAt: Date(timeIntervalSinceReferenceDate: 816_000_000),
            categoryOverride: nil
        )
    }

    static func shanghai() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        calendar.locale = Locale(identifier: "zh_CN")
        return calendar
    }

    static func clock(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "%04d-%02d-%02d %02d:%02d", parts.year!, parts.month!, parts.day!, parts.hour!, parts.minute!)
    }
}
