import Foundation

/** 서버가 알려 준 지금 상태. 열차 안 방송처럼 출발한 뒤에는 thisStation이 다가오는 역이다. */
struct RideView: Equatable, Decodable {
    var rideId: String
    var status: RideStatus
    var line: String?
    var thisStation: String?
    var nextStation: String?
    var prepareToAlight: Bool
    /** 경로 구간들(태평 ▶ 선릉, 선릉 ▶ 강남). */
    var legs: [RideLeg] = []
    /** 따라가는(골라 둔) 열차 번호. */
    var trainNo: String?
    /** 이번 구간 끝(환승역·내릴 역)과 남은 정거장. */
    var target: String?
    var remainingStops: Int?
    /** 놓침·바꿈을 잠깐 알린다. */
    var notice: RideNoticeKind?
    /** 최종 목적지까지 남은 정거장(늘 보여 주는 숫자. 환승이 여러 번이어도 하나). */
    var totalRemainingStops: Int?

    enum CodingKeys: String, CodingKey { case rideId, status, line, thisStation, nextStation, prepareToAlight, legs, trainNo, target, remainingStops, notice, totalRemainingStops }

    init(rideId: String, status: RideStatus, line: String? = nil, thisStation: String? = nil, nextStation: String? = nil, prepareToAlight: Bool = false,
         legs: [RideLeg] = [], trainNo: String? = nil, target: String? = nil, remainingStops: Int? = nil, notice: RideNoticeKind? = nil, totalRemainingStops: Int? = nil) {
        self.rideId = rideId
        self.status = status
        self.line = line
        self.thisStation = thisStation
        self.nextStation = nextStation
        self.prepareToAlight = prepareToAlight
        self.legs = legs
        self.trainNo = trainNo
        self.target = target
        self.remainingStops = remainingStops
        self.notice = notice
        self.totalRemainingStops = totalRemainingStops
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rideId = try c.decode(String.self, forKey: .rideId)
        status = RideStatus(rawValue: try c.decode(String.self, forKey: .status)) ?? .unknown
        line = try c.decodeIfPresent(String.self, forKey: .line)
        thisStation = try c.decodeIfPresent(String.self, forKey: .thisStation)
        nextStation = try c.decodeIfPresent(String.self, forKey: .nextStation)
        prepareToAlight = try c.decodeIfPresent(Bool.self, forKey: .prepareToAlight) ?? false
        legs = try c.decodeIfPresent([RideLeg].self, forKey: .legs) ?? []
        trainNo = try c.decodeIfPresent(String.self, forKey: .trainNo)
        target = try c.decodeIfPresent(String.self, forKey: .target)
        remainingStops = try c.decodeIfPresent(Int.self, forKey: .remainingStops)
        notice = try c.decodeIfPresent(String.self, forKey: .notice).flatMap(RideNoticeKind.init(rawValue:))
        totalRemainingStops = try c.decodeIfPresent(Int.self, forKey: .totalRemainingStops)
    }
}

enum RideStatus: String {
    /** 역에서 열차를 기다림(처음, 열차 놓침, 환승 중) */
    case waiting = "WAITING"
    case atStation = "AT_STATION"
    case moving = "MOVING"
    /** 역 사이(터널)에서 멈춤 */
    case holdingBetween = "HOLDING_BETWEEN"
    /** 탄 열차 소식이 2분 넘게 없음 */
    case stale = "STALE"
    /** 내릴 역에 도착(더 따라가지 않음) */
    case arrived = "ARRIVED"
    case unknown = "UNKNOWN"
}

struct RideLeg: Equatable, Decodable, Hashable {
    var line: String
    var from: String
    var to: String
    /** 지나는 역(양 끝 포함). 전체 경로 막대에 쓴다(노선도 응답의 구간에는 비어 있음). */
    var stations: [String] = []

    init(line: String, from: String, to: String, stations: [String] = []) {
        self.line = line; self.from = from; self.to = to; self.stations = stations
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        line = try c.decode(String.self, forKey: .line)
        from = try c.decode(String.self, forKey: .from)
        to = try c.decode(String.self, forKey: .to)
        stations = try c.decodeIfPresent([String].self, forKey: .stations) ?? []
    }

    private enum CodingKeys: String, CodingKey { case line, from, to, stations }
}

/** TRANSFER: 환승역에 도착(다음 구간 열차를 골라 둠). */
enum RideNoticeKind: String { case transfer = "TRANSFER" }

/** 가로 노선도: 지금 구간 방향의 역(타는 역 몇 정거장 전부터 구간 끝까지)과 그 위 열차. 이번정거장과 같은 배치. */
struct TrainStrip: Equatable, Decodable {
    var leg: RideLeg
    var stations: [String]
    var boardIndex: Int
    var trains: [StripTrain]
    /** 정거장 하나 평균 초(정차 포함)와 정차 초: 받은 위치 사이 움직임을 이어 그리는 기준. */
    var secondsPerStop: Int?
    var dwellSeconds: Int?
}

struct StripTrain: Equatable, Decodable, Identifiable {
    var trainNo: String
    var station: String
    /** ENTERING(진입)·ARRIVED(도착)·DEPARTED(출발) 등 */
    var status: String
    var terminal: String?
    var selected: Bool
    var seenSecondsAgo: Int
    /** 전광판 말투: "[2]번째 전역 (야탑)", "전역 도착 (모란)", "태평 진입". */
    var message: String?
    /** 타는 역까지 대략 몇 분(0: 지금 타는 역, nil: 지나감). */
    var etaMinutes: Int?
    /** 이 역에 온 지 몇 초. */
    var atStationSeconds: Int?
    var id: String { trainNo }
}

enum MotionKind: String, Encodable { case moving = "MOVING", stopped = "STOPPED" }

/** 폰이 느낀 출발·정차. */
struct Motion: Equatable, Encodable {
    var kind: MotionKind
    var at: Date
}

/** 진행 중인 탑승. 서버에 닿지 못하면 마지막 상태를 두고 online만 내린다(지하에서 잠깐 끊겨도 화면이 비지 않게). */
struct ActiveRide: Equatable {
    var origin: String
    var destination: String?
    var view: RideView
    var online: Bool
    var updatedAt: Date
    var unsentMotions: Int = 0
    var startedAt: Date

    /** 내릴 역 알림이 막 켜졌나. 환승 뒤 다시 켜지면 또 울린다. */
    static func alightAlertStarted(before: ActiveRide?, after: ActiveRide?) -> Bool {
        guard let after, after.view.prepareToAlight else { return false }
        guard let before else { return true }
        return !before.view.prepareToAlight || before.view.rideId != after.view.rideId
    }

    /**
     * 조용한 역 안내(가로로 영상을 볼 때 다이나믹 아일랜드가 안 보여서, 개발자 결정): 열차가 역을 떠나 이번 역이 바뀐 순간.
     * 내릴·갈아탈 준비가 켜지는 때는 소리 있는 알림이 대신하고, 위치를 모르다가 다시 찾은 때는 떠난 순간이 아니라 뺀다. Android와 같은 규칙.
     */
    static func stationPassed(before: ActiveRide?, after: ActiveRide?) -> Bool {
        guard let b = before?.view, let a = after?.view, let here = a.thisStation, let was = b.thisStation else { return false }
        // 골라 둔 열차가 타는 역·갈아탈 역으로 다가오는 중이면 사람은 아직 승강장에 있다(에뮬레이터 재생에서 탑승 전에 "이번 역 태평"이 떴다)
        // 타는 역보다 더 뒤에 있는 열차(야탑 → 모란)도 마찬가지라, 이번 역이 지금 구간의 역 목록에 없으면 아직 타기 전이다(2026-12-04)
        let leg = a.legs.first { $0.line == a.line }
        let beforeBoard = leg.map { !$0.stations.isEmpty && !$0.stations.contains(here) } ?? false
        let boarding = here == after?.origin || a.legs.contains { $0.from == here } || beforeBoard
        return a.rideId == b.rideId && a.status == .moving && !a.prepareToAlight && !boarding && here != was
    }
}

protocol RideRepository {
    func start(origin: String, destination: String?) async throws -> RideView
    func get(rideId: String) async throws -> RideView
    func sendMotion(rideId: String, motions: [Motion], sentAt: Date) async throws -> RideView
    /** 경로가 없으면(내릴 역 없음) nil. */
    func strip(rideId: String) async throws -> TrainStrip?
    func choose(rideId: String, line: String, trainNo: String) async throws -> RideView
    func end(rideId: String) async throws
}

/** 서버 탑승 API(README의 API 표와 같은 모양). */
struct RemoteRideRepository: RideRepository {
    let api: APIClient

    private struct StartBody: Encodable { let originStation: String; let destinationStation: String? }
    private struct MotionBody: Encodable { let events: [Motion]; let sentAt: Date }
    private struct ChooseBody: Encodable { let line: String; let trainNo: String }

    func start(origin: String, destination: String?) async throws -> RideView {
        try await api.post("api/rides", body: StartBody(originStation: origin, destinationStation: destination))
    }

    func get(rideId: String) async throws -> RideView {
        try await api.get("api/rides/\(rideId)")
    }

    func sendMotion(rideId: String, motions: [Motion], sentAt: Date) async throws -> RideView {
        try await api.post("api/rides/\(rideId)/motion", body: MotionBody(events: motions, sentAt: sentAt))
    }

    func strip(rideId: String) async throws -> TrainStrip? {
        try await api.getOptional("api/rides/\(rideId)/trains")
    }

    func choose(rideId: String, line: String, trainNo: String) async throws -> RideView {
        try await api.post("api/rides/\(rideId)/train", body: ChooseBody(line: line, trainNo: trainNo))
    }

    func end(rideId: String) async throws {
        try await api.delete("api/rides/\(rideId)")
    }
}
