import Foundation
import Observation
import UserNotifications

/** 예약 시트 하나의 상태. 시트가 열릴 때 만들고 닫히면 버린다(Android ReservationViewModel의 시트 부분). */
@MainActor
@Observable
final class ReservationEditor: Identifiable {
    enum Page { case main, repeatDays }
    enum Outcome { case saved, blocked, notificationsOff }

    let id = UUID()
    /** nil이면 새 예약. */
    let reservationId: String?
    let origin: Station
    let destination: Station
    var minuteOfDay: Int
    var days: Set<Int>
    var lead: Int
    var page: Page = .main
    var dialOpen = false

    @ObservationIgnored private let reservations: Reservations
    @ObservationIgnored private let notificationsAllowed: () async -> Bool

    /** 한 번짜리인데 오늘 알릴 시각이 지남 → 저장 막음. */
    var passed: Bool { reservations.onceAlertPassed(minuteOfDay: minuteOfDay, lead: lead) }
    var canSave: Bool { !days.isEmpty || !passed }
    var summary: String { ReservationTexts.summary(minuteOfDay: minuteOfDay, days: days, lead: lead, passed: passed) }

    /** 새 예약: 지금보다 뒤의 가장 가까운 5분 + 미리 알림만큼(바로 저장해도 지난 시각이 아니게). */
    init(new origin: Station, _ destination: Station, reservations: Reservations, now: Date = Date(), notificationsAllowed: @escaping () async -> Bool = ReservationEditor.askNotifications) {
        let c = Reservation.calendar.dateComponents([.hour, .minute], from: now)
        let start = c.hour! * 60 + c.minute! + Reservation.defaultLead + Reservation.step
        self.reservationId = nil
        self.origin = origin
        self.destination = destination
        self.minuteOfDay = (start / Reservation.step * Reservation.step) % 1440
        self.days = []
        self.lead = Reservation.defaultLead
        self.reservations = reservations
        self.notificationsAllowed = notificationsAllowed
    }

    init(edit r: Reservation, reservations: Reservations, notificationsAllowed: @escaping () async -> Bool = ReservationEditor.askNotifications) {
        reservationId = r.id
        origin = r.origin
        destination = r.destination
        minuteOfDay = r.minuteOfDay
        days = r.days
        lead = r.leadMinutes
        self.reservations = reservations
        self.notificationsAllowed = notificationsAllowed
    }

    func step(_ minutes: Int) { minuteOfDay = ((minuteOfDay + minutes) % 1440 + 1440) % 1440 }

    func toggle(_ day: Int) {
        if days.contains(day) { days.remove(day) } else { days.insert(day) }
    }

    /** 처음 예약할 때 알림 권한부터(Android는 "알람 및 리마인더", iOS는 알림 권한이 그 자리). */
    func save() async -> Outcome {
        guard canSave else { return .blocked }
        guard await notificationsAllowed() else { return .notificationsOff }
        reservations.save(id: reservationId, origin: origin, destination: destination, minuteOfDay: minuteOfDay, days: days, lead: lead)
        return .saved
    }

    func delete() {
        if let reservationId { reservations.delete(reservationId) }
    }

    /** 아직 안 물었으면 묻고, 거절했으면 false(iOS는 다시 묻지 못해 설정 앱으로 안내). */
    static func askNotifications() async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        case .denied: return false
        default: return true
        }
    }
}
