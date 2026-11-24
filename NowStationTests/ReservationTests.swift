import XCTest
@testable import NowStation

private final class MemoryReservationStore: ReservationStore {
    var saved: [Reservation] = []
    func load() -> [Reservation] { saved }
    func save(_ list: [Reservation]) { saved = list }
}

private final class FakeReservationAlarms: ReservationAlarms {
    /** 예약별 다음 알림(arm이 계산한 값). */
    var armed: [String: Date] = [:]
    var snoozed: [String: Date] = [:]
    func arm(_ r: Reservation, now: Date) { armed[r.id] = r.nextAlert(after: now) }
    func cancel(_ id: String) { armed[id] = nil }
    func snooze(_ r: Reservation, at: Date, now: Date) { snoozed[r.id] = at }
}

/** Android ReservationsTest와 같은 경우들. */
@MainActor
final class ReservationTests: XCTestCase {
    private let taepyeong = Station(name: "태평", lines: ["수인분당선"])
    private let gangnam = Station(name: "강남", lines: ["2호선"])
    private let store = MemoryReservationStore()
    private let alarms = FakeReservationAlarms()

    /** 2026-11-24(화) 서울 시각. */
    private func at(_ hhmm: String, day: Int = 24, month: Int = 11) -> Date {
        let h = Int(hhmm.prefix(2))!, m = Int(hhmm.suffix(2))!
        return Reservation.calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: h, minute: m))!
    }

    private func reservations(_ now: Date) -> Reservations { Reservations(store: store, alarms: alarms, now: { now }) }

    func test_한_번짜리는_오늘_나갈_시각_10분_전에_건다() {
        let r = reservations(at("0742")).save(id: nil, origin: taepyeong, destination: gangnam, minuteOfDay: 8 * 60 + 10, days: [], lead: 10)
        XCTAssertEqual(alarms.armed[r.id], at("0800"))
        XCTAssertEqual(r.date, "2026-11-24")
    }

    func test_오늘_알릴_시각이_지났거나_지금이면_한_번짜리를_만들_수_없다() {
        let r = reservations(at("0805"))
        XCTAssertTrue(r.onceAlertPassed(minuteOfDay: 8 * 60 + 10, lead: 10))
        XCTAssertTrue(r.onceAlertPassed(minuteOfDay: 8 * 60 + 10, lead: 5))
        XCTAssertFalse(r.onceAlertPassed(minuteOfDay: 8 * 60 + 20, lead: 10))
    }

    func test_반복은_오늘_시각이_지났으면_다음_고른_요일로() {
        let r = reservations(at("1030")).save(id: nil, origin: taepyeong, destination: gangnam, minuteOfDay: 600, days: [2, 3, 4, 5, 6], lead: 10)
        XCTAssertEqual(alarms.armed[r.id], at("0950", day: 25))
    }

    func test_토요일_다음은_일월을_건너_화요일() {
        let r = reservations(at("0951", day: 28)).save(id: nil, origin: taepyeong, destination: gangnam, minuteOfDay: 600, days: [2, 3, 4, 5, 6], lead: 10)
        XCTAssertEqual(alarms.armed[r.id], at("0950", day: 1, month: 12))
    }

    func test_앱이_다시_앞으로_오면_지난_한_번짜리는_꺼지고_목록에_남는다() {
        let r = reservations(at("0742")).save(id: nil, origin: taepyeong, destination: gangnam, minuteOfDay: 490, days: [], lead: 10)
        let later = reservations(at("0900"))
        later.refresh()
        XCTAssertFalse(later.find(r.id)!.enabled)
        XCTAssertEqual(store.saved.count, 1)
        XCTAssertNil(alarms.armed[r.id])
    }

    func test_지난_한_번짜리를_다시_켜면_내일로() {
        let r = reservations(at("0742")).save(id: nil, origin: taepyeong, destination: gangnam, minuteOfDay: 490, days: [], lead: 10)
        let later = reservations(at("0900"))
        later.refresh()
        later.setEnabled(r.id, true)
        XCTAssertEqual(alarms.armed[r.id], at("0800", day: 25))
    }

    func test_5분_뒤_다시는_다음_회차와_따로() {
        let r = reservations(at("0800"))
        let saved = r.save(id: nil, origin: taepyeong, destination: gangnam, minuteOfDay: 510, days: [], lead: 10)
        r.snooze(saved.id)
        XCTAssertEqual(alarms.snoozed[saved.id], at("0805"))
        XCTAssertEqual(alarms.armed[saved.id], at("0820"))
    }

    func test_자정_직후_출발이면_알림은_전날_밤() {
        let r = reservations(at("2300")).save(id: nil, origin: taepyeong, destination: gangnam, minuteOfDay: 5, days: Set(1...7), lead: 10)
        XCTAssertEqual(alarms.armed[r.id], at("2355"))
    }

    func test_반복_요일_표시() {
        XCTAssertEqual(RepeatLabel.of([]), "안 함")
        XCTAssertEqual(RepeatLabel.of(Set(1...7)), "매일")
        XCTAssertEqual(RepeatLabel.of([1, 2, 3, 4, 5]), "주중")
        XCTAssertEqual(RepeatLabel.of([6, 7]), "주말")
        XCTAssertEqual(RepeatLabel.of([2, 3, 4, 5, 6]), "화~토")
        XCTAssertEqual(RepeatLabel.of([1, 3, 5]), "월 수 금")
        XCTAssertEqual(RepeatLabel.of([1, 2]), "월 화")
    }

    func test_시각_문구() {
        XCTAssertEqual(TimeText.of(490), "오전 8:10")
        XCTAssertEqual(TimeText.of(18 * 60 + 40), "오후 6:40")
        XCTAssertEqual(TimeText.of(0), "오전 12:00")
        XCTAssertEqual(ReservationTexts.summary(minuteOfDay: 600, days: [2, 3, 4, 5, 6], lead: 10, passed: false),
                       "매주 화~토 오전 10:00에 나가요. 오전 9:50에 알려 드려요. 오늘부터 끌 때까지 계속돼요.")
    }
}

final class LocalNotificationAlarmsTests: XCTestCase {
    func test_요일_알림은_애플_요일로_바꾸고_자정을_넘기면_전날로() {
        // 화(2) 10:00, 10분 전 → 애플 요일 화=3, 9:50
        XCTAssertEqual(LocalNotificationAlarms.alertSlot(day: 2, minuteOfDay: 600, lead: 10).weekday, 3)
        XCTAssertEqual(LocalNotificationAlarms.alertSlot(day: 2, minuteOfDay: 600, lead: 10).minute, 590)
        // 일(7) → 애플 1
        XCTAssertEqual(LocalNotificationAlarms.alertSlot(day: 7, minuteOfDay: 600, lead: 10).weekday, 1)
        // 월(1) 0:05 출발 10분 전 → 일요일(애플 1) 23:55
        let s = LocalNotificationAlarms.alertSlot(day: 1, minuteOfDay: 5, lead: 10)
        XCTAssertEqual(s.weekday, 1)
        XCTAssertEqual(s.minute, 23 * 60 + 55)
    }
}

@MainActor
final class ReservationLiveDisplayTests: XCTestCase {
    private let s = Station(name: "태평", lines: [])
    private func at(_ h: Int, _ m: Int, day: Int = 24) -> Date {
        Reservation.calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: h, minute: m))!
    }
    private func r(_ minute: Int, days: Set<Int> = [], date: String? = "2026-11-24") -> Reservation {
        Reservation(id: "r", origin: s, destination: s, minuteOfDay: minute, days: days, date: date, leadMinutes: 10)
    }

    func test_오늘_8시간_안의_예약만_잠금화면에_띄운다() {
        let now = at(7, 42)
        XCTAssertEqual(LiveActivityReservationDisplay.departureToShow(r(490), now: now), at(8, 10))
        XCTAssertNil(LiveActivityReservationDisplay.departureToShow(r(16 * 60), now: now), "8시간 넘게 남음")
        XCTAssertNil(LiveActivityReservationDisplay.departureToShow(r(7 * 60), now: now), "이미 지남")
        XCTAssertNil(LiveActivityReservationDisplay.departureToShow(r(490, date: "2026-11-25"), now: now), "내일 것")
    }

    func test_반복은_오늘이_고른_요일일_때만() {
        let now = at(7, 42) // 화요일
        XCTAssertEqual(LiveActivityReservationDisplay.departureToShow(r(600, days: [2], date: nil), now: now), at(10, 0))
        XCTAssertNil(LiveActivityReservationDisplay.departureToShow(r(600, days: [3], date: nil), now: now))
    }
}
