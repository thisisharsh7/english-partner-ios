import Foundation

/// One reminder before the interview or exam date (nanomuse_learnings.md 8, pocketty_learnings.md 4,
/// STATUS "Decisions"): a local notification, set and shown by iOS on this iPhone. No server, no push,
/// nothing leaves the phone. Off until the learner turns on "Remind me the day before" under the date;
/// iOS asks for permission only then. The learner agrees to one date: a changed date needs the toggle
/// again. It fires once, at 7 in the evening the day before, or at 8 on the morning itself when that
/// evening has gone; never in the past and never later on the day or after it. The lock screen says
/// only "Saybol" and a neutral line: an employer, family or a classmate can read it, so it never names
/// the interview, a job, a date or a lesson. No badge, not time-sensitive, no repeat. Forget and Reset
/// remove it. The rule is pure and checked by scripts/check_lessons.sh; `sync` is the only iOS part.
enum InterviewReminder {
    /// The day key the learner turned the reminder on for, in UserDefaults; absent is off. Kept about
    /// the learner, so Forget clears it (Remembered.forgetKeys).
    static let key = "interviewReminderDay"
    /// The one pending request: adding it again replaces the old one.
    static let identifier = "interviewReminder"
    static let title = "Saybol"
    static let body = "Time for a quick practice?"
    static let eveningHour = 19
    static let morningHour = 8

    /// When the reminder fires, or nil for none. `agreed` is the stored day key, `goalDay` the date in
    /// progress.json: they must match, so a new date is never reminded about without being asked.
    static func fireDate(agreed: String?, goalDay: String?, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard let agreed, agreed == goalDay, let day = LearnerProgress.date(fromKey: agreed, calendar: calendar) else { return nil }
        if let before = calendar.date(byAdding: .day, value: -1, to: day),
           let evening = calendar.date(bySettingHour: eveningHour, minute: 0, second: 0, of: before), evening > now {
            return evening
        }
        if let morning = calendar.date(bySettingHour: morningHour, minute: 0, second: 0, of: day), morning > now {
            return morning
        }
        return nil
    }

    /// "11 Oct, evening" or "12 Oct, morning": the line in Settings and in What Maya Remembers.
    static func whenText(_ fire: Date, calendar: Calendar = .current) -> String {
        Remembered.dayText(fire, calendar: calendar) + (calendar.component(.hour, from: fire) < 12 ? ", morning" : ", evening")
    }

    /// Under the toggle: when it comes and what it says, or that the date is too close for one.
    static func note(agreed: String?, goalDay: String?, now: Date = Date(), calendar: Calendar = .current) -> String? {
        guard agreed != nil, agreed == goalDay else { return nil }
        guard let fire = fireDate(agreed: agreed, goalDay: goalDay, now: now, calendar: calendar) else {
            return "It's too close to the date for a reminder."
        }
        return "One reminder on \(whenText(fire, calendar: calendar)), set on this iPhone. It says only “\(body)”"
    }
}

#if os(iOS)
import UserNotifications

extension InterviewReminder {
    /// Asked only when the learner turns the toggle on. No badge.
    static func allow() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Makes the phone's pending reminder match the toggle and the date: the old request goes, and a new
    /// one is added only when `fireDate` gives a time. Called when either changes, on Forget and Reset,
    /// and when the app opens.
    @MainActor static func sync(now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard let fire = fireDate(agreed: UserDefaults.standard.string(forKey: key),
                                  goalDay: ProgressStore.shared.progress.goalDay, now: now) else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        center.add(UNNotificationRequest(identifier: identifier, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }
}
#endif
