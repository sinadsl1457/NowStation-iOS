import Foundation
import Observation

/**
 * 출발 예약: 나갈 시각 [leadMinutes]분 전에 알린다. Android Reservation과 같은 규칙.
 * [days]가 비면 한 번([date] 하루, 오늘만)이고, 있으면 그 요일마다 끌 때까지(종료일 없음, 개발자 결정).
 */
struct Reservation: Codable, Equatable, Identifiable {
    var id: String
    var origin: Station
    var destination: Station
    /** 하루 중 분(8:10 = 490). 5분 단위(시계판이 5분 단위만 고른다). */
    var minuteOfDay: Int
    /** 1=월 … 7=일(Android DayOfWeek와 같은 번호). */
    var days: Set<Int>
    /** 한 번짜리의 날짜("2026-11-24"). 반복이면 nil. */
    var date: String?
    var leadMinutes: Int
    var enabled: Bool = true

    var repeats: Bool { !days.isEmpty }

    static let leads = [5, 10, 15, 20]
    static let defaultLead = 10
    static let snoozeMinutes = 5
    static let step = 5

    /** 지하철 시간이라 서울 시각으로 고정(폰 시간대를 바꿔도 출발 시각은 그대로). */
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        c.locale = Locale(identifier: "ko_KR")
        return c
    }()

    /** 그 날 나갈 시각 기준 알림 시각. */
    func alert(on day: Date) -> Date {
        let start = Self.calendar.startOfDay(for: day)
        return start.addingTimeInterval(TimeInterval((minuteOfDay - leadMinutes) * 60))
    }

    /**
     * 다음에 알릴 시각. 알릴 시각이 이미 지났으면 그 회차는 건너뛴다. 꺼져 있거나 한 번짜리가 지났으면 nil.
     */
    func nextAlert(after now: Date) -> Date? {
        guard enabled else { return nil }
        let cal = Self.calendar
        if !repeats {
            guard let d = date.flatMap(Self.parseDay) else { return nil }
            let at = alert(on: d)
            return at > now ? at : nil
        }
        // 알림이 전날로 넘어갈 수 있어(0:05 출발, 10분 전) 어제부터 본다
        for offset in -1...7 {
            guard let day = cal.date(byAdding: .day, value: offset, to: now) else { continue }
            guard days.contains(Self.weekday(of: day)) else { continue }
            let at = alert(on: day)
            if at > now { return at }
        }
        return nil
    }

    /** 1=월 … 7=일. */
    static func weekday(of day: Date) -> Int {
        let w = calendar.component(.weekday, from: day) // 1=일 … 7=토
        return w == 1 ? 7 : w - 1
    }

    static func dayString(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func parseDay(_ s: String) -> Date? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
}

/** 반복 요일을 줄로 보여 줄 때: 안 함 / 매일 / 주중 / 주말 / 화~토 / 월 수 금. iOS 알람과 같은 묶음. */
enum RepeatLabel {
    static let order = [1, 2, 3, 4, 5, 6, 7]
    static func short(_ day: Int) -> String { ["월", "화", "수", "목", "금", "토", "일"][day - 1] }

    static func of(_ days: Set<Int>) -> String {
        let picked = order.filter(days.contains)
        if picked.isEmpty { return "안 함" }
        if picked.count == 7 { return "매일" }
        if days == [1, 2, 3, 4, 5] { return "주중" }
        if days == [6, 7] { return "주말" }
        // 3일 이상 이어지면 범위로(화~토), 아니면 나열
        let run = zip(picked, picked.dropFirst()).allSatisfy { $1 == $0 + 1 }
        if picked.count >= 3 && run { return "\(short(picked.first!))~\(short(picked.last!))" }
        return picked.map(short).joined(separator: " ")
    }
}

/** 오전 8:10 / 오후 6:40. 예약 화면·목록·알림이 같이 쓴다. */
enum TimeText {
    static func of(_ minuteOfDay: Int) -> String {
        let m = ((minuteOfDay % 1440) + 1440) % 1440
        let h = m / 60
        let h12 = h % 12 == 0 ? 12 : h % 12
        return "\(h < 12 ? "오전" : "오후") \(h12):\(String(format: "%02d", m % 60))"
    }
}

/** 예약 시트·홈 목록이 같이 쓰는 문구(Android ReservationTexts와 같다). */
enum ReservationTexts {
    static func summary(minuteOfDay: Int, days: Set<Int>, lead: Int, passed: Bool) -> String {
        let at = TimeText.of(minuteOfDay)
        let alert = TimeText.of(minuteOfDay - lead)
        if days.isEmpty {
            return passed ? "알릴 시각(\(alert))이 이미 지났어요. 더 늦은 시각을 골라 주세요." : "오늘 \(at)에 나가요. \(alert)에 알려 드려요."
        }
        let label = RepeatLabel.of(days)
        let when: String
        switch label {
        case "매일": when = "매일"
        case "주중": when = "평일마다"
        case "주말": when = "주말마다"
        default: when = "매주 " + label.replacingOccurrences(of: " ", with: "·")
        }
        return "\(when) \(at)에 나가요. \(alert)에 알려 드려요. 오늘부터 끌 때까지 계속돼요."
    }

    static func detail(_ r: Reservation) -> String { "\(r.repeats ? "반복" : "한 번") · \(r.leadMinutes)분 전에 알려요" }

    static func dayLabel(_ r: Reservation, today: Date) -> String {
        if r.repeats { return RepeatLabel.of(r.days) }
        if let tomorrow = Reservation.calendar.date(byAdding: .day, value: 1, to: today), r.date == Reservation.dayString(tomorrow) { return "내일" }
        return "오늘"
    }
}

/** 폰 안에만 둔다(서버로 보내지 않음). */
protocol ReservationStore {
    func load() -> [Reservation]
    func save(_ list: [Reservation])
}

/** 한 키에 목록 전체를 JSON으로(반쪽 저장 방지). Android와 같은 키 이름. */
struct DefaultsReservationStore: ReservationStore {
    var defaults: UserDefaults = .standard
    private let key = "reservations_v1"

    func load() -> [Reservation] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Reservation].self, from: data)) ?? []
    }

    func save(_ list: [Reservation]) {
        defaults.set(try? JSONEncoder().encode(list), forKey: key)
    }
}

/** 알림 예약 부탁. 구현은 로컬 알림(UNUserNotificationCenter). */
protocol ReservationAlarms {
    /** 이 예약의 알림을 지금 상태대로 다시 건다(꺼졌으면 지운다). */
    func arm(_ r: Reservation, now: Date)
    func cancel(_ id: String)
    /** "5분 뒤 다시": 예약의 다음 회차와 따로 한 번 더. */
    func snooze(_ r: Reservation, at: Date, now: Date)
}

/**
 * 예약 목록과 알림을 함께 맞춘다. 홈·알림 응답이 같이 쓰므로 앱에 하나.
 * iOS는 알림이 울려도 앱을 깨우지 않아서, 한 번짜리가 지난 것은 앱이 앞으로 올 때 [refresh]가 끈다.
 */
@MainActor
@Observable
final class Reservations {
    private(set) var list: [Reservation]
    @ObservationIgnored private let store: ReservationStore
    @ObservationIgnored private let alarms: ReservationAlarms
    @ObservationIgnored private let now: () -> Date
    /** 잠금화면 표시(Live Activity). 테스트에서는 없음. */
    @ObservationIgnored private let display: ReservationLiveDisplay?

    init(store: ReservationStore, alarms: ReservationAlarms, display: ReservationLiveDisplay? = nil, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.alarms = alarms
        self.display = display
        self.now = now
        list = store.load()
    }

    func find(_ id: String) -> Reservation? { list.first { $0.id == id } }

    /** 한 번짜리는 오늘만 고른다(개발자 결정). 오늘 알릴 시각이 이미 지났으면 만들 수 없다. */
    func onceAlertPassed(minuteOfDay: Int, lead: Int) -> Bool {
        let probe = Reservation(id: "", origin: .init(name: "", lines: []), destination: .init(name: "", lines: []), minuteOfDay: minuteOfDay, days: [], date: nil, leadMinutes: lead)
        return probe.alert(on: now()) <= now()
    }

    @discardableResult
    func save(id: String?, origin: Station, destination: Station, minuteOfDay: Int, days: Set<Int>, lead: Int) -> Reservation {
        let r = Reservation(
            id: id ?? UUID().uuidString, origin: origin, destination: destination,
            minuteOfDay: minuteOfDay, days: days,
            date: days.isEmpty ? Reservation.dayString(now()) : nil,
            leadMinutes: lead
        )
        write(list.filter { $0.id != r.id } + [r])
        alarms.arm(r, now: now())
        display?.show(r, now: now())
        return r
    }

    func delete(_ id: String) {
        alarms.cancel(id)
        display?.hide(id)
        write(list.filter { $0.id != id })
    }

    /** 지난 한 번짜리를 다시 켜면 다음에 올 그 시각으로(오늘 지났으면 내일). iOS 알람과 같다. */
    func setEnabled(_ id: String, _ on: Bool) {
        guard var r = find(id) else { return }
        r.enabled = on
        if on && !r.repeats {
            let t = now()
            let day = r.alert(on: t) > t ? t : Reservation.calendar.date(byAdding: .day, value: 1, to: t)!
            r.date = Reservation.dayString(day)
        }
        replace(r)
        alarms.arm(r, now: now())
        if on { display?.show(r, now: now()) } else { display?.hide(id) }
    }

    func snooze(_ id: String) {
        guard let r = find(id) else { return }
        alarms.snooze(r, at: now().addingTimeInterval(TimeInterval(Reservation.snoozeMinutes * 60)), now: now())
    }

    /** 앱이 앞으로 올 때: 지난 한 번짜리는 끄고, 나머지는 다시 건다(알림이 지워졌을 수도 있다). */
    func refresh() {
        let t = now()
        for r in list {
            if r.enabled && !r.repeats && r.nextAlert(after: t) == nil {
                var off = r
                off.enabled = false
                replace(off)
                alarms.cancel(r.id)
            } else {
                alarms.arm(r, now: t)
            }
        }
    }

    private func replace(_ r: Reservation) { write(list.map { $0.id == r.id ? r : $0 }) }

    private func write(_ l: [Reservation]) {
        // 이른 시각부터(홈 목록 순서)
        list = l.sorted { ($0.minuteOfDay, $0.id) < ($1.minuteOfDay, $1.id) }
        store.save(list)
    }
}
