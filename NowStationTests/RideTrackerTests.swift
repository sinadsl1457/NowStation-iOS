import XCTest
@testable import NowStation

/** 서버 대신 쓰는 가짜. 다음 응답을 정해 두고, 받은 움직임을 기록한다. */
final class FakeRideRepository: RideRepository {
    var next: Result<RideView, APIError> = .success(RideView(rideId: "r1", status: .waiting, thisStation: "태평"))
    var sentMotions: [[Motion]] = []
    var ended: [String] = []

    func start(origin: String, destination: String?) async throws -> RideView { try next.get() }
    func get(rideId: String) async throws -> RideView { try next.get() }
    func sendMotion(rideId: String, motions: [Motion], sentAt: Date) async throws -> RideView {
        sentMotions.append(motions)
        return try next.get()
    }
    var stripResult: TrainStrip?
    var chosen: [String] = []
    func strip(rideId: String) async throws -> TrainStrip? { stripResult }
    func choose(rideId: String, line: String, trainNo: String) async throws -> RideView {
        chosen.append(trainNo)
        return try next.get()
    }
    func end(rideId: String) async throws { ended.append(rideId) }
}

@MainActor
final class RideTrackerTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func test_지하에서_끊기면_마지막_역은_두고_연결_끊김만_표시하고_움직임은_쌓아_둔다() async throws {
        let repo = FakeRideRepository()
        let tracker = RideTracker(repository: repo, now: { self.t0 })
        try await tracker.start(origin: "태평", destination: "야탑")

        repo.next = .failure(.network)
        await tracker.report(Motion(kind: .moving, at: t0))
        XCTAssertEqual(tracker.state?.online, false)
        XCTAssertEqual(tracker.state?.view.thisStation, "태평")
        XCTAssertEqual(tracker.state?.unsentMotions, 1)

        repo.next = .success(RideView(rideId: "r1", status: .moving, line: "수인분당선", thisStation: "모란", nextStation: "야탑"))
        await tracker.refresh()
        XCTAssertEqual(repo.sentMotions.last?.count, 1, "다시 연결되면 쌓인 움직임을 보낸다")
        XCTAssertEqual(tracker.state?.online, true)
        XCTAssertEqual(tracker.state?.unsentMotions, 0)
    }

    func test_노선도에서_다른_열차를_고르면_그_열차로_바꾼다() async throws {
        let repo = FakeRideRepository()
        let tracker = RideTracker(repository: repo, now: { self.t0 })
        repo.next = .success(RideView(rideId: "r1", status: .atStation, line: "수인분당선", thisStation: "모란", trainNo: "6206"))
        try await tracker.start(origin: "태평", destination: "강남")

        let other = StripTrain(trainNo: "6208", station: "이매", status: "ARRIVED", terminal: "왕십리", selected: false, seenSecondsAgo: 5)
        repo.stripResult = TrainStrip(leg: RideLeg(line: "수인분당선", from: "태평", to: "선릉"), stations: ["이매", "모란", "태평"], boardIndex: 2, trains: [other])
        let strip = try await tracker.strip()
        XCTAssertEqual(strip?.trains, [other])

        repo.next = .success(RideView(rideId: "r1", status: .atStation, line: "수인분당선", thisStation: "이매", trainNo: "6208"))
        try await tracker.choose(other, line: "수인분당선")
        XCTAssertEqual(repo.chosen, ["6208"])
        XCTAssertEqual(tracker.state?.view.trainNo, "6208")
    }

    func test_안내_띠는_따라가는_열차와_환승을_알린다() {
        func ride(_ v: RideView) -> ActiveRide { ActiveRide(origin: "태평", destination: "강남", view: v, online: true, updatedAt: t0, startedAt: t0) }
        XCTAssertEqual(RideTexts.banner(ride(RideView(rideId: "r", status: .atStation, trainNo: "6206"))), "6206 열차를 따라가고 있어요. 다른 열차면 아래에서 눌러 주세요")
        XCTAssertEqual(RideTexts.banner(ride(RideView(rideId: "r", status: .atStation, line: "2호선", trainNo: "3154", target: "강남", notice: .transfer))),
                       "갈아타세요: 2호선 강남 방면 3154 열차를 골라 뒀어요. 다른 열차면 아래에서 눌러 주세요")
        XCTAssertEqual(RideTexts.remaining(ride(RideView(rideId: "r", status: .moving, target: "선릉", remainingStops: 6))), "선릉까지 6정거장")
        XCTAssertEqual(RideTexts.title(ride(RideView(rideId: "r", status: .moving, thisStation: "선릉", prepareToAlight: true, target: "선릉"))), "곧 선릉, 갈아탈 준비하세요")
        XCTAssertEqual(RideTexts.title(ride(RideView(rideId: "r", status: .moving, thisStation: "강남", prepareToAlight: true, target: "강남"))), "곧 강남, 내릴 준비하세요")
    }

    func test_잠금화면_알림_제목은_열차가_앞_역에_서_있어도_내릴_역_이름() {
        // 센서를 끈 뒤 서버는 열차가 내릴 역 바로 앞 역(서울숲)에 서면 내릴 준비를 켠다. 이번 역 이름을 쓰면 "곧 서울숲"이 된다
        let v = RideView(rideId: "r", status: .atStation, line: "수인분당선", thisStation: "서울숲", nextStation: "왕십리", prepareToAlight: true, target: "왕십리")
        let ride = ActiveRide(origin: "태평", destination: "왕십리", view: v, online: true, updatedAt: t0, startedAt: t0)
        XCTAssertEqual(RideTexts.alertTitle(ride), "곧 왕십리")
        XCTAssertEqual(RideTexts.title(ride), "곧 왕십리, 내릴 준비하세요")
    }

    func test_남은_정거장은_늘_최종_목적지까지_환승은_한_정거장_전_띠로만() {
        let legs = [RideLeg(line: "수인분당선", from: "태평", to: "선릉"), RideLeg(line: "2호선", from: "선릉", to: "강남")]
        func ride(_ v: RideView) -> ActiveRide { ActiveRide(origin: "태평", destination: "강남", view: v, online: true, updatedAt: t0, startedAt: t0) }
        let v = RideView(rideId: "r", status: .moving, line: "수인분당선", thisStation: "수서", nextStation: "대모산입구", legs: legs, target: "선릉", remainingStops: 6, totalRemainingStops: 8)
        XCTAssertEqual(RideTexts.remaining(ride(v)), "강남까지 8정거장")
        let near = RideView(rideId: "r", status: .moving, line: "수인분당선", thisStation: "한티", nextStation: "선릉", prepareToAlight: true, legs: legs, target: "선릉", remainingStops: 1, totalRemainingStops: 3)
        XCTAssertEqual(RideTexts.banner(ride(near)), "다음 역 선릉 · 2호선으로 갈아타세요")
    }

    func test_신도림행에서_대림에_내려_갈아탈_때는_노선_대신_다음_열차라고_말한다() {
        // 서버는 신도림행이면 갈아탈 역을 대림으로 준다(구간에는 대림에서 시작하는 것이 없다)
        let v = RideView(rideId: "r", status: .atStation, line: "2호선", thisStation: "구로디지털단지", nextStation: "대림", prepareToAlight: true,
                         legs: [RideLeg(line: "2호선", from: "선릉", to: "합정")], target: "대림")
        let ride = ActiveRide(origin: "선릉", destination: "합정", view: v, online: true, updatedAt: t0, startedAt: t0)
        XCTAssertEqual(RideTexts.banner(ride), "다음 역 대림에서 내려 다음 열차로 갈아타세요")
    }

    func test_서버_응답의_구간과_열차를_읽는다() throws {
        let json = #"{"rideId":"r1","status":"MOVING","line":"수인분당선","thisStation":"수서","nextStation":"대모산입구","prepareToAlight":false,"legs":[{"line":"수인분당선","from":"태평","to":"선릉"},{"line":"2호선","from":"선릉","to":"강남"}],"trainNo":"6206","target":"선릉","remainingStops":6,"notice":"TRANSFER"}"#
        let v = try JSONDecoder().decode(RideView.self, from: Data(json.utf8))
        XCTAssertEqual(v.legs.map(\.to), ["선릉", "강남"])
        XCTAssertEqual(v.remainingStops, 6)
        XCTAssertEqual(v.notice, .transfer)
    }

    func test_서버가_탑승을_모르면_끝내고_알린다() async throws {
        let repo = FakeRideRepository()
        let tracker = RideTracker(repository: repo)
        try await tracker.start(origin: "태평", destination: nil)

        repo.next = .failure(.notFound)
        await tracker.refresh()
        XCTAssertNil(tracker.state)
        XCTAssertTrue(tracker.lostNotice)
    }

    func test_내릴_역_알림은_켜지는_순간_한_번만() async throws {
        let repo = FakeRideRepository()
        let tracker = RideTracker(repository: repo)
        var alerts = 0
        tracker.onChange = { old, new in if ActiveRide.alightAlertStarted(before: old, after: new) { alerts += 1 } }
        try await tracker.start(origin: "태평", destination: "야탑")

        repo.next = .success(RideView(rideId: "r1", status: .moving, thisStation: "야탑", nextStation: "이매", prepareToAlight: true))
        await tracker.refresh()
        await tracker.refresh()
        XCTAssertEqual(alerts, 1)
    }

    func test_최근_경로는_맨_앞에_넣고_같은_경로는_하나만_최대_3개() {
        let a = Station(name: "태평", lines: ["수인분당선"]), b = Station(name: "야탑", lines: ["수인분당선"])
        var routes: [RecentRoute] = []
        routes = RecentRoute.push(routes, RecentRoute(origin: a, destination: b))
        routes = RecentRoute.push(routes, RecentRoute(origin: b, destination: nil))
        routes = RecentRoute.push(routes, RecentRoute(origin: a, destination: b))
        XCTAssertEqual(routes.map(\.origin.name), ["태평", "야탑"])
        for name in ["강남", "선릉", "한티"] { routes = RecentRoute.push(routes, RecentRoute(origin: Station(name: name, lines: []), destination: nil)) }
        XCTAssertEqual(routes.map(\.origin.name), ["한티", "선릉", "강남"])
    }

    func test_문구는_Android와_같다() {
        let ride = ActiveRide(origin: "태평", destination: "야탑",
                              view: RideView(rideId: "r1", status: .atStation, thisStation: "모란", nextStation: "야탑"),
                              online: false, updatedAt: t0, startedAt: t0)
        XCTAssertEqual(RideTexts.title(ride), "이번 역 모란")
        XCTAssertEqual(RideTexts.detail(ride), "정차 중 · 다음 역 야탑 · 연결 끊김(다시 시도 중)")
        XCTAssertEqual(RideTexts.status(ride), "연결 끊김")
    }
}

final class LineSymbolTests: XCTestCase {
    func test_호선은_숫자_그_밖의_노선은_첫_글자() {
        XCTAssertEqual(lineSymbol("2호선"), "2")
        XCTAssertEqual(lineSymbol("9호선"), "9")
        XCTAssertEqual(lineSymbol("수인분당선"), "수")
        XCTAssertEqual(lineSymbol("신분당선"), "신")
    }
}

final class BoardedTimeTests: XCTestCase {
    func test_탑승_시각은_24시간제() {
        let kst = TimeZone(identifier: "Asia/Seoul")!
        let afternoon = ISO8601DateFormatter().date(from: "2026-11-19T04:43:00Z")! // 서울 13:43
        XCTAssertEqual(RideTexts.boardedTime(afternoon, timeZone: kst), "13:43")
    }

}

/** 가로 화면용 조용한 역 안내를 언제 띄우나. */
final class StationNoticeTests: XCTestCase {
    func test_조용한_역_안내는_열차가_역을_떠나_이번_역이_바뀐_순간에만() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        func ride(_ status: RideStatus, _ here: String?, alight: Bool = false, id: String = "r1") -> ActiveRide {
            ActiveRide(origin: "태평", destination: "홍대입구", view: RideView(rideId: id, status: status, thisStation: here, prepareToAlight: alight), online: true, updatedAt: t0, startedAt: t0)
        }
        XCTAssertTrue(ActiveRide.stationPassed(before: ride(.atStation, "압구정로데오"), after: ride(.moving, "서울숲")), "압구정로데오를 떠나 서울숲으로")
        XCTAssertTrue(ActiveRide.stationPassed(before: ride(.waiting, "태평"), after: ride(.moving, "가천대")), "타는 역을 떠남")
        XCTAssertFalse(ActiveRide.stationPassed(before: ride(.moving, "서울숲"), after: ride(.moving, "서울숲")), "같은 역으로 가는 중 갱신")
        XCTAssertFalse(ActiveRide.stationPassed(before: ride(.moving, "서울숲"), after: ride(.atStation, "서울숲")), "역에 도착만 함")
        XCTAssertFalse(ActiveRide.stationPassed(before: ride(.holdingBetween, "서울숲"), after: ride(.moving, "서울숲")), "역 사이 정차 뒤 다시 출발")
        XCTAssertFalse(ActiveRide.stationPassed(before: ride(.atStation, "서울숲"), after: ride(.moving, "왕십리", alight: true)), "내릴·갈아탈 준비는 소리 있는 알림이 대신")
        XCTAssertFalse(ActiveRide.stationPassed(before: ride(.stale, nil), after: ride(.moving, "서울숲")), "위치를 모르다가 다시 찾음")
        XCTAssertFalse(ActiveRide.stationPassed(before: nil, after: ride(.moving, "서울숲")), "탑승 시작")
        XCTAssertFalse(ActiveRide.stationPassed(before: ride(.atStation, "선릉", id: "r1"), after: ride(.moving, "역삼", id: "r2")), "새 탑승")
        // 골라 둔 열차가 타는 역·갈아탈 역으로 다가오는 중: 사람은 아직 승강장에 있다(에뮬레이터 재생에서 "이번 역 태평"이 탑승 전에 떴다)
        XCTAssertFalse(ActiveRide.stationPassed(before: ride(.atStation, "가천대"), after: ride(.moving, "태평")), "타는 역으로 다가오는 열차")
        let legs = [RideLeg(line: "수인분당선", from: "태평", to: "왕십리"), RideLeg(line: "2호선", from: "왕십리", to: "홍대입구")]
        func withLegs(_ r: ActiveRide) -> ActiveRide { var r = r; r.view.legs = legs; return r }
        XCTAssertFalse(ActiveRide.stationPassed(before: withLegs(ride(.atStation, "상왕십리")), after: withLegs(ride(.moving, "왕십리"))), "갈아탈 역으로 다가오는 다음 구간 열차")
    }

    func test_골라_둔_열차가_타는_역보다_더_뒤에_있으면_조용한_역_안내를_띄우지_않는다() {
        // 태평에서 시작했는데 골라 둔 열차가 야탑에 있었다: 열차가 모란으로 넘어가면 승강장에 서 있는데 "이번 역 모란"이 떴다
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let legs = [
            RideLeg(line: "수인분당선", from: "태평", to: "선릉", stations: ["태평", "가천대", "복정", "수서", "대모산입구", "개포동", "구룡", "도곡", "한티", "선릉"]),
            RideLeg(line: "2호선", from: "선릉", to: "강남", stations: ["선릉", "역삼", "강남"]),
        ]
        func ride(_ status: RideStatus, _ here: String, _ line: String) -> ActiveRide {
            var view = RideView(rideId: "r1", status: status, thisStation: here, prepareToAlight: false)
            view.line = line
            view.legs = legs
            return ActiveRide(origin: "태평", destination: "강남", view: view, online: true, updatedAt: t0, startedAt: t0)
        }

        XCTAssertFalse(ActiveRide.stationPassed(before: ride(.atStation, "야탑", "수인분당선"), after: ride(.moving, "모란", "수인분당선")), "타는 역보다 뒤(야탑 → 모란)")
        XCTAssertFalse(ActiveRide.stationPassed(before: ride(.atStation, "종합운동장", "2호선"), after: ride(.moving, "삼성", "2호선")), "갈아탈 역보다 뒤(종합운동장 → 삼성)")
        XCTAssertTrue(ActiveRide.stationPassed(before: ride(.atStation, "태평", "수인분당선"), after: ride(.moving, "가천대", "수인분당선")), "탄 뒤(태평 → 가천대)")
        XCTAssertTrue(ActiveRide.stationPassed(before: ride(.atStation, "선릉", "2호선"), after: ride(.moving, "역삼", "2호선")), "갈아탄 뒤(선릉 → 역삼)")
    }
}
