import ActivityKit
import Foundation

/** 예약을 잠금화면에 띄우고 내리는 일. Reservations가 저장·켜고 끄기·삭제 때 부른다(테스트에서는 없음). */
@MainActor
protocol ReservationLiveDisplay {
    func show(_ r: Reservation, now: Date)
    func hide(_ id: String)
}

struct LiveActivityReservationDisplay: ReservationLiveDisplay {
    /** Live Activity가 떠 있을 수 있는 최대 시간. */
    static let maxSpan: TimeInterval = 8 * 3600

    /** 오늘 회차의 나갈 시각이 지금부터 8시간 안이면 그 시각. 아니면 nil(띄우지 않는다). */
    static func departureToShow(_ r: Reservation, now: Date) -> Date? {
        guard r.enabled else { return nil }
        let cal = Reservation.calendar
        let today = cal.startOfDay(for: now)
        if r.repeats {
            guard r.days.contains(Reservation.weekday(of: now)) else { return nil }
        } else {
            guard r.date == Reservation.dayString(now) else { return nil }
        }
        let departure = today.addingTimeInterval(TimeInterval(r.minuteOfDay * 60))
        let left = departure.timeIntervalSince(now)
        return left > 0 && left <= maxSpan ? departure : nil
    }

    func show(_ r: Reservation, now: Date) {
        hide(r.id)
        guard ActivityAuthorizationInfo().areActivitiesEnabled, let departure = Self.departureToShow(r, now: now) else { return }
        let attributes = ReservationActivityAttributes(
            reservationId: r.id, origin: r.origin.name, destination: r.destination.name,
            lines: Array(Set(r.origin.lines + r.destination.lines)).sorted(),
            timeText: TimeText.of(r.minuteOfDay), repeats: r.repeats
        )
        // 나갈 시각이 지나면 시스템이 "오래된 정보"로 본다. 그 뒤엔 사용자가 닫거나 시스템이 내린다
        _ = try? Activity.request(attributes: attributes, content: .init(state: .init(departure: departure), staleDate: departure), pushType: nil)
    }

    func hide(_ id: String) {
        for a in Activity<ReservationActivityAttributes>.activities where a.attributes.reservationId == id {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
