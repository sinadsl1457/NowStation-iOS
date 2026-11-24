import ActivityKit
import AppIntents
import Foundation

/**
 * 출발 예약을 잠금화면·다이나믹 아일랜드에 띄운다(개발자 결정: 저장하는 순간 띄우기).
 * 무료 서명이라 APNs가 없어 앱이 앞에 있을 때만 새로 띄울 수 있고, 최대 8시간만 떠 있다 → 오늘 8시간 안의 예약만.
 * 남은 시간은 시스템이 줄여 준다(앱이 깨어 있지 않아도).
 */
struct ReservationActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var departure: Date
    }

    var reservationId: String
    var origin: String
    var destination: String
    var lines: [String]
    /** "오전 8:10" */
    var timeText: String
    var repeats: Bool

    /** "탑승 시작"은 앱을 열어야 해서(포그라운드에서 탑승을 시작) 버튼 대신 링크. */
    static func startURL(_ id: String) -> URL { URL(string: "nowstation://reservation/start/\(id)")! }
}

/** 잠금화면 버튼은 앱 안에서 돈다. 앱이 시작할 때 처리기를 넣는다(위젯 쪽은 그리기만). */
enum ReservationActivityAction {
    @MainActor static var close: ((String) async -> Void)?
}

/** "예약 취소"(한 번짜리: 예약을 끈다) / "닫기"(반복: 오늘 표시만 닫는다). 앱을 열지 않는다. */
struct CloseReservationActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "출발 예약 닫기"

    @Parameter(title: "예약") var reservationId: String

    init() {}
    init(reservationId: String) { self.reservationId = reservationId }

    @MainActor
    func perform() async throws -> some IntentResult {
        await ReservationActivityAction.close?(reservationId)
        return .result()
    }
}
