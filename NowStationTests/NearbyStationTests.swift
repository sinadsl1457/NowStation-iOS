import XCTest
@testable import NowStation

/** 가까운 역 규칙과 홈의 위치 채우기. Android NearbyStationTest·HomeViewModelTest와 같은 경우들. */
final class NearbyStationTests: XCTestCase {
    static let 태평 = Station(name: "태평", lines: ["수인분당선"], lat: 37.440019, lon: 127.127709)
    static let 홍대입구 = Station(name: "홍대입구", lines: ["2호선"], lat: 37.557192, lon: 126.925381)
    static let 강남 = Station(name: "강남", lines: ["2호선", "신분당선"], lat: 37.497175, lon: 127.027926)

    func test_1km_안에서_가장_가까운_역과_거리() {
        let near = NearbyStation.find([Self.홍대입구, Self.태평], lat: 37.4413, lon: 127.1288)
        XCTAssertEqual(near?.station.name, "태평")
        XCTAssertEqual(near?.meters ?? 0, 172, accuracy: 3)
    }

    func test_1km_밖이면_없다() {
        XCTAssertNil(NearbyStation.find([Self.태평], lat: 37.46, lon: 127.13))
    }

    func test_좌표가_없는_역은_건너뛴다() {
        XCTAssertNil(NearbyStation.find([Station(name: "태평", lines: [])], lat: 37.440019, lon: 127.127709))
    }

    func test_역_이름에_맞는_조사() {
        XCTAssertEqual(withRo("태평"), "태평으로")
        XCTAssertEqual(withRo("홍대입구"), "홍대입구로")
        XCTAssertEqual(withRo("서울"), "서울로")
    }
}

final class FakeLocation: CurrentLocation {
    var result: LocationResult
    private(set) var asks: [Bool] = []
    init(_ result: LocationResult) { self.result = result }
    func get(ask: Bool) async -> LocationResult {
        asks.append(ask)
        return result
    }
}

final class CoordStations: StationRepository {
    func search(_ query: String) async throws -> [Station] { [] }
    func lines() async throws -> [String] { [] }
    func all() async throws -> [Station] { [NearbyStationTests.태평, NearbyStationTests.홍대입구, NearbyStationTests.강남] }
}

@MainActor
final class HomeLocateTests: XCTestCase {
    private func vm(_ location: FakeLocation) -> HomeViewModel {
        HomeViewModel(stations: CoordStations(), tracker: RideTracker(repository: FakeRideRepository()), recentStore: MemoryRecentStore(), location: location)
    }

    func test_켤_때_가까운_역이_있으면_묻지_않고_조용히_채운다() async {
        let loc = FakeLocation(.located(lat: 37.4413, lon: 127.1288))
        let v = vm(loc)
        await v.fillFromLocation(ask: false)
        XCTAssertEqual(v.origin?.name, "태평")
        XCTAssertNotNil(v.originMeters)
        XCTAssertNil(v.notice)
        XCTAssertEqual(loc.asks, [false])
    }

    func test_켤_때_권한이_없거나_멀면_비워_두고_안내도_없다() async {
        for result in [LocationResult.noPermission, .located(lat: 37.46, lon: 127.13)] {
            let v = vm(FakeLocation(result))
            await v.fillFromLocation(ask: false)
            XCTAssertNil(v.origin)
            XCTAssertNil(v.notice)
            XCTAssertNil(v.message)
        }
    }

    func test_이미_고른_타는_역은_켤_때_덮지_않는다() async {
        let v = vm(FakeLocation(.located(lat: 37.4413, lon: 127.1288)))
        v.origin = NearbyStationTests.강남
        await v.fillFromLocation(ask: false)
        XCTAssertEqual(v.origin?.name, "강남")
        XCTAssertNil(v.originMeters)
    }

    func test_버튼은_타는_역만_바꾸고_알린다() async {
        let loc = FakeLocation(.located(lat: 37.5572, lon: 126.9245))
        let v = vm(loc)
        v.origin = NearbyStationTests.태평
        v.destination = NearbyStationTests.강남
        await v.locate()
        XCTAssertEqual(v.origin?.name, "홍대입구")
        XCTAssertEqual(v.destination?.name, "강남")
        XCTAssertEqual(v.notice, .moved("홍대입구"))
        XCTAssertFalse(v.locating)
        XCTAssertEqual(loc.asks, [true])
    }

    func test_버튼_결과_역이_없음_권한_없음_위치_못_찾음() async {
        let far = vm(FakeLocation(.located(lat: 37.46, lon: 127.13)))
        await far.locate()
        XCTAssertEqual(far.notice, .noneNearby)

        let denied = vm(FakeLocation(.noPermission))
        await denied.locate()
        XCTAssertEqual(denied.notice, .needPermission)

        let lost = vm(FakeLocation(.unavailable))
        await lost.locate()
        XCTAssertNil(lost.notice)
        XCTAssertEqual(lost.message, "위치를 찾지 못했어요. 잠시 후 다시 눌러 주세요")
    }

    func test_직접_고르거나_바꾸면_거리_표시를_지운다() async {
        let v = vm(FakeLocation(.located(lat: 37.4413, lon: 127.1288)))
        await v.fillFromLocation(ask: false)
        v.swap()
        XCTAssertNil(v.originMeters)

        await v.locate()
        XCTAssertNotNil(v.originMeters)
        v.edit(.origin)
        v.pick(NearbyStationTests.강남)
        XCTAssertNil(v.originMeters)
    }
}
