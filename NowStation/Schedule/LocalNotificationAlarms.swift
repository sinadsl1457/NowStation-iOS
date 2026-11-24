import Foundation
import UserNotifications

/**
 * 예약 알림을 로컬 알림으로 건다. iOS는 Android의 "알람 및 리마인더" 권한이 없고, 알림 예약은 운영체제가 제시각에 띄운다.
 * 반복은 요일마다 반복 알림 하나씩(앱이 깨지 않아도 다음 주에 또 울린다), 한 번짜리는 날짜까지 정한 알림 하나.
 * 무료 서명이라 시간 민감 알림(집중 모드 뚫기)은 쓰지 못한다.
 */
struct LocalNotificationAlarms: ReservationAlarms {
    static let category = "RESERVATION"
    static let startAction = "START"
    static let snoozeAction = "SNOOZE"
    static let idKey = "reservation"

    private var center: UNUserNotificationCenter { .current() }

    /** 알림의 "탑승 시작"(앱을 연다)·"5분 뒤 다시"(앱을 열지 않음). 앱 시작 때 한 번. */
    static func registerCategory() {
        let start = UNNotificationAction(identifier: startAction, title: "탑승 시작", options: [.foreground])
        let snooze = UNNotificationAction(identifier: snoozeAction, title: "5분 뒤 다시", options: [])
        let cat = UNNotificationCategory(identifier: category, actions: [start, snooze], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([cat])
    }

    func arm(_ r: Reservation, now: Date) {
        removePending(r.id)
        guard r.enabled else { return }
        let content = content(for: r, title: "\(r.leadMinutes)분 뒤 출발 예정이에요")
        if r.repeats {
            for day in r.days {
                let (weekday, minute) = Self.alertSlot(day: day, minuteOfDay: r.minuteOfDay, lead: r.leadMinutes)
                var c = DateComponents()
                c.calendar = Reservation.calendar
                c.timeZone = Reservation.calendar.timeZone
                c.weekday = weekday
                c.hour = minute / 60
                c.minute = minute % 60
                add("res.\(r.id).w\(day)", content, UNCalendarNotificationTrigger(dateMatching: c, repeats: true))
            }
        } else if let at = r.nextAlert(after: now) {
            var c = Reservation.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: at)
            c.calendar = Reservation.calendar
            c.timeZone = Reservation.calendar.timeZone
            add("res.\(r.id).once", content, UNCalendarNotificationTrigger(dateMatching: c, repeats: false))
        }
    }

    func cancel(_ id: String) {
        removePending(id)
        center.removePendingNotificationRequests(withIdentifiers: ["res.\(id).snooze"])
    }

    func snooze(_ r: Reservation, at: Date, now: Date) {
        center.add(snoozeRequest(r, at: at, now: now))
    }

    /** 알림 버튼으로 화면 없이 깨어났을 때: 등록이 끝날 때까지 기다린다. */
    func snoozeNow(_ r: Reservation, at: Date, now: Date) async {
        try? await center.add(snoozeRequest(r, at: at, now: now))
    }

    private func snoozeRequest(_ r: Reservation, at: Date, now: Date) -> UNNotificationRequest {
        // 다시 울릴 때 나갈 시각까지 남은 분(올림). 나갈 시각이 지났으면 "지금 출발할 시각"
        let cal = Reservation.calendar
        var departure = cal.startOfDay(for: at).addingTimeInterval(TimeInterval(r.minuteOfDay * 60))
        if departure < at.addingTimeInterval(-12 * 3600) { departure = cal.date(byAdding: .day, value: 1, to: departure)! }
        let minutes = Int((departure.timeIntervalSince(at) / 60).rounded(.up))
        let title = minutes > 0 ? "\(minutes)분 뒤 출발 예정이에요" : "지금 출발할 시각이에요"
        let interval = max(1, at.timeIntervalSince(now))
        return UNNotificationRequest(identifier: "res.\(r.id).snooze", content: content(for: r, title: title),
                                     trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
    }

    /** 요일(1=월…7=일)과 나갈 시각 → 알림이 울릴 애플 요일(1=일…7=토)과 분. 0:05 출발 10분 전이면 전날 23:55. */
    static func alertSlot(day: Int, minuteOfDay: Int, lead: Int) -> (weekday: Int, minute: Int) {
        var d = day
        var m = minuteOfDay - lead
        if m < 0 {
            m += 1440
            d = d == 1 ? 7 : d - 1
        }
        return (d == 7 ? 1 : d + 1, m)
    }

    private func content(for r: Reservation, title: String) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = "\(TimeText.of(r.minuteOfDay)) · \(r.origin.name) → \(r.destination.name)"
        c.sound = .default
        c.categoryIdentifier = Self.category
        c.userInfo = [Self.idKey: r.id]
        return c
    }

    private func add(_ id: String, _ content: UNNotificationContent, _ trigger: UNNotificationTrigger) {
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    private func removePending(_ id: String) {
        center.removePendingNotificationRequests(withIdentifiers: ["res.\(id).once"] + (1...7).map { "res.\(id).w\($0)" })
    }
}
