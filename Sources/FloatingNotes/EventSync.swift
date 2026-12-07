import EventKit
import Foundation

struct SyncPayload: Equatable {
    var events: [FeishuEvent]
    var calendarNames: [String]
}

enum CalendarSyncError: Error, Equatable {
    case denied
    case restricted
    case message(String)
}

/// Read-only EventKit sync. Nothing here saves, updates, or deletes a calendar item.
final class EventSync {
    private let store = EKEventStore()

    func sync(readAll: Bool, completion: @escaping (Result<SyncPayload, CalendarSyncError>) -> Void) {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .notDetermined {
            store.requestFullAccessToEvents { [weak self] granted, error in
                guard let self else { return }
                if granted {
                    self.fetch(readAll: readAll, completion: completion)
                } else if let error {
                    completion(.failure(.message(error.localizedDescription)))
                } else {
                    completion(.failure(.denied))
                }
            }
            return
        }
        if status == .restricted {
            completion(.failure(.restricted))
        } else if status == .denied {
            completion(.failure(.denied))
        } else if status == .writeOnly {
            completion(.failure(.message("系统只给了写入权限。Will Do It 只读取日历，需要完全访问权限。")))
        } else if status == .fullAccess {
            fetch(readAll: readAll, completion: completion)
        } else {
            // Older systems report the deprecated authorized status here.
            fetch(readAll: readAll, completion: completion)
        }
    }

    private func fetch(readAll: Bool, completion: @escaping (Result<SyncPayload, CalendarSyncError>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let calendars = self.store.calendars(for: .event)
            let chosen = readAll ? calendars : calendars.filter(self.matches)
            let names = chosen.map(\.title).sorted()
            guard !chosen.isEmpty else {
                completion(.success(SyncPayload(events: [], calendarNames: [])))
                return
            }
            let start = Date().addingTimeInterval(-24 * 3600)
            let end = Date().addingTimeInterval(30 * 24 * 3600)
            let predicate = self.store.predicateForEvents(withStart: start, end: end, calendars: chosen)
            let events = self.store.events(matching: predicate).compactMap { event -> FeishuEvent? in
                guard event.status != .canceled else { return nil }
                let rawTitle = event.title ?? ""
                return FeishuEvent(
                    id: event.eventIdentifier ?? UUID().uuidString,
                    title: rawTitle.isEmpty ? "未命名日程" : rawTitle,
                    start: event.startDate,
                    end: event.endDate ?? event.startDate,
                    calendarName: event.calendar?.title ?? "系统日历",
                    allDay: event.isAllDay
                )
            }.sorted { $0.start < $1.start }
            completion(.success(SyncPayload(events: events, calendarNames: names)))
        }
    }

    private func matches(_ calendar: EKCalendar) -> Bool {
        let haystack = calendar.source.title + " " + calendar.title
        return ["feishu", "飞书", "lark", "caldav"].contains {
            haystack.localizedCaseInsensitiveContains($0)
        }
    }
}
