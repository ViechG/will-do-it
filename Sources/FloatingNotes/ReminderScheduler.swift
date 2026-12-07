import Foundation
import UserNotifications

/// Schedules 30 / 15 / 5 minute local reminders without calling
/// `removeAllPendingNotificationRequests`. Only `wdi.` identifiers that are
/// obsolete or whose fire date changed are removed, then missing ones are added.
final class ReminderScheduler {
    var onDenied: (() -> Void)?
    private let center = UNUserNotificationCenter.current()
    private let queue = DispatchQueue(label: "local.willdoit.preview.reminders")
    private var generation = 0
    private var reportedDenial = false

    func reschedule(tasks: [TaskItem], plans: [PlanItem], now: Date) {
        let desired = ReminderPlan.specs(tasks: tasks, plans: plans, now: now)
        queue.async { [weak self] in
            guard let self else { return }
            self.generation += 1
            let token = self.generation
            self.center.getNotificationSettings { [weak self] settings in
                self?.handle(settings: settings, desired: desired, token: token)
            }
        }
    }

    private func handle(settings: UNNotificationSettings, desired: [ReminderSpec], token: Int) {
        queue.async { [weak self] in
            guard let self, token == self.generation else { return }
            switch settings.authorizationStatus {
            case .notDetermined:
                self.center.requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
                    guard let self else { return }
                    self.queue.async {
                        guard token == self.generation else { return }
                        guard granted else {
                            self.reportDenial()
                            return
                        }
                        self.fetchPending(desired: desired, token: token)
                    }
                }
            case .denied:
                self.reportDenial()
            default:
                self.fetchPending(desired: desired, token: token)
            }
        }
    }

    private func fetchPending(desired: [ReminderSpec], token: Int) {
        center.getPendingNotificationRequests { [weak self] pending in
            self?.queue.async {
                self?.apply(desired: desired, pending: pending, token: token)
            }
        }
    }

    private func apply(desired: [ReminderSpec], pending: [UNNotificationRequest], token: Int) {
        guard token == generation else { return }
        let wanted = Dictionary(uniqueKeysWithValues: desired.map { ($0.identifier, $0) })
        var remove: [String] = []
        var keep = Set<String>()
        for request in pending where request.identifier.hasPrefix("wdi.") {
            if let spec = wanted[request.identifier], sameFire(request, spec.fire) {
                keep.insert(request.identifier)
            } else {
                remove.append(request.identifier)
            }
        }
        if !remove.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: remove)
        }
        for spec in desired where !keep.contains(spec.identifier) {
            let content = UNMutableNotificationContent()
            content.title = spec.title
            content.body = spec.body
            content.sound = .default
            let parts = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: spec.fire
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            let request = UNNotificationRequest(identifier: spec.identifier, content: content, trigger: trigger)
            center.add(request)
        }
    }

    private func sameFire(_ request: UNNotificationRequest, _ fire: Date) -> Bool {
        guard let trigger = request.trigger as? UNCalendarNotificationTrigger,
              let next = trigger.nextTriggerDate() else { return false }
        return abs(next.timeIntervalSince(fire)) < 1.5
    }

    private func reportDenial() {
        guard !reportedDenial else { return }
        reportedDenial = true
        DispatchQueue.main.async { [weak self] in
            self?.onDenied?()
        }
    }
}
