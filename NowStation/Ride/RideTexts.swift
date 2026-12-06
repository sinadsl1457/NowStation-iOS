import Foundation

/** 화면과 잠금화면(Live Activity)이 같은 문구를 쓰도록 한곳에 둔다. Android RideTexts와 같은 문구. */
enum RideTexts {
    /** 잠금화면을 켜는 내릴·갈아탈 알림 제목. 열차가 아직 앞 역에 서 있을 때도 켜지므로 이번 역이 아니라 구간 끝 이름. */
    static func alertTitle(_ ride: ActiveRide) -> String { "곧 \(ride.view.target ?? ride.view.thisStation ?? "")" }

    static func title(_ ride: ActiveRide) -> String {
        let v = ride.view
        if v.status == .arrived { return "\(v.thisStation ?? "") 도착" }
        // 서버가 열차가 내릴·갈아탈 역 바로 앞 역에 서면 켠다. 이름은 구간 끝(내릴·갈아탈 역)으로
        if v.prepareToAlight, let s = v.target ?? v.thisStation { return isTransfer(ride) ? "곧 \(s), 갈아탈 준비하세요" : "곧 \(s), 내릴 준비하세요" }
        if v.status == .waiting { return "\(v.thisStation ?? ride.origin)역에서 기다리는 중" }
        if v.status == .stale || v.thisStation == nil { return "위치 확인 중" }
        return "이번 역 \(v.thisStation!)"
    }

    /** 다이나믹 아일랜드처럼 몇 글자만 보이는 곳. 열차 소식이 없으면 틀린 역을 붙여 두지 않게 비운다. */
    static func chip(_ ride: ActiveRide) -> String? {
        switch ride.view.status {
        case .waiting: return "대기"
        case .atStation, .moving, .holdingBetween: return ride.view.thisStation
        case .arrived: return "도착"
        case .stale, .unknown: return nil
        }
    }

    static func detail(_ ride: ActiveRide) -> String {
        let v = ride.view
        let main: String
        switch v.status {
        case .waiting: main = "열차에 타면 자동으로 따라가요"
        case .atStation: main = ["정차 중", v.nextStation.map { "다음 역 \($0)" }].compactMap { $0 }.joined(separator: " · ")
        case .moving: main = v.nextStation.map { "다음 역 \($0)" } ?? "종점 방면"
        case .holdingBetween: main = "역 사이에서 잠시 정차 중"
        case .stale: main = v.thisStation.map { "마지막으로 확인한 역 \($0)" } ?? "열차 소식을 기다리는 중"
        case .arrived: main = "도착했어요"
        case .unknown: main = "상태를 확인하는 중"
        }
        return ride.online ? main : "\(main) · 연결 끊김(다시 시도 중)"
    }

    /** 탑승 화면 위쪽 상태 표시. 연결이 끊기면 그게 먼저다(보이는 역이 오래된 것일 수 있음). */
    static func status(_ ride: ActiveRide) -> String {
        if !ride.online { return "연결 끊김" }
        switch ride.view.status {
        case .waiting: return "기다리는 중"
        case .atStation: return "정차 중"
        case .moving: return "달리는 중"
        case .holdingBetween: return "역 사이 정차"
        case .arrived: return "도착"
        case .stale, .unknown: return "위치 확인 중"
        }
    }

    /**
     * "강남까지 8정거장": 늘 최종 목적지까지(사용자 피드백: '선릉까지 6정거장'은 선릉을 목적지로 오해하고, 환승이 여러 번이면 구간별로 다 못 보여 줌).
     * 환승은 그때그때 띠·진동으로만 알린다. 서버가 전체 수를 안 주면(옛 서버) 구간 끝까지. Android와 같은 문구.
     */
    static func remaining(_ ride: ActiveRide) -> String? {
        guard let dest = ride.destination ?? ride.view.target, let n = ride.view.totalRemainingStops ?? ride.view.remainingStops else { return nil }
        let name = ride.view.totalRemainingStops != nil ? dest : (ride.view.target ?? dest)
        return n == 0 ? "이번 역에서 내려요" : "\(name)까지 \(n)정거장"
    }

    /** 노선도 위 열차의 그 역에서의 상태: 공공 데이터 그대로라 위쪽 "이번 정거장"(다가오는 역)과 헷갈리지 않게 적는다. */
    static func trainState(_ t: StripTrain) -> String? {
        switch t.status {
        case "ENTERING": return "진입"
        case "ARRIVED": return "도착"
        case "DEPARTED": return "출발"
        default: return nil
        }
    }

    /** 타는 역까지 "약 N분", 타는 역에 있으면 "지금 타세요". 역간 평균 시간으로 센 추정이라 "약". Android와 같은 문구. */
    static func eta(_ t: StripTrain) -> String {
        guard let m = t.etaMinutes else { return "지나감" }
        return m == 0 ? "지금 타세요" : "약 \(m)분"
    }

    /** 노선도 위 열차 이름표: "왕십리행". */
    static func terminal(_ t: StripTrain) -> String { t.terminal.map { "\($0)행" } ?? "" }

    /** 이번 구간 끝이 갈아탈 역인가(내릴 역이 아니라). */
    static func isTransfer(_ ride: ActiveRide) -> Bool {
        guard let target = ride.view.target, let destination = ride.destination else { return false }
        return target != destination
    }

    /**
     * 파란 전체 화면을 띄울 때: 내릴 역에 다다랐거나 도착. 한 정거장 전(알림만 켜짐)에는 띄우지 않는다
     * (태평 → 야탑에서 모란에 들어서자마자 전체 화면이 떠 "이번 정거장 모란"을 못 봤다). 환승역은 띄우지 않는다.
     */
    static func showsAlightScreen(_ ride: ActiveRide) -> Bool {
        let v = ride.view
        if v.status == .arrived { return true }
        return v.prepareToAlight && !isTransfer(ride) && v.thisStation == (v.target ?? v.thisStation)
    }

    /** 화면 위 안내 띠: 따라가는 열차, 한 정거장 전 내릴·갈아탈 준비, 환승역 도착. Android와 같은 문구. */
    static func banner(_ ride: ActiveRide) -> String {
        let v = ride.view
        if v.prepareToAlight, let target = v.target, v.thisStation != target {
            guard isTransfer(ride) else { return "다음 역 \(target), 내릴 준비하세요" }
            // 구간에 그 역에서 시작하는 것이 없으면 같은 노선 다음 열차로 갈아타는 것(신도림행 → 대림, 서버 ShortTurns)
            guard let nextLine = v.legs.first(where: { $0.from == target })?.line else { return "다음 역 \(target)에서 내려 다음 열차로 갈아타세요" }
            return "다음 역 \(target) · \(nextLine)으로 갈아타세요"
        }
        guard let no = v.trainNo else { return "탄 열차를 아래 노선도에서 골라 주세요" }
        if v.notice == .transfer {
            let line = v.line ?? ""
            return "갈아타세요: \(line) \(v.target ?? "") 방면 \(no) 열차를 골라 뒀어요. 다른 열차면 아래에서 눌러 주세요"
        }
        return "\(no) 열차를 따라가고 있어요. 다른 열차면 아래에서 눌러 주세요"
    }

    /** "13:43 탑승"의 시각. 24시간제(오후 1시가 "01:43"으로 보이던 문제), Android와 같게. */
    static func boardedTime(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func activityState(_ ride: ActiveRide) -> RideActivityAttributes.ContentState {
        .init(title: title(ride), detail: remaining(ride) ?? detail(ride), chip: chip(ride), line: ride.view.line,
              prepareToAlight: ride.view.prepareToAlight, online: ride.online, remaining: ride.view.totalRemainingStops ?? ride.view.remainingStops)
    }
}
