import Foundation

/** 내 위치에서 가장 가까운 지원 역. 폰 안에서만 계산한다(위치를 서버로 보내지 않음). Android NearbyStation과 같은 규칙. */
struct NearbyStation: Equatable {
    let station: Station
    let meters: Int

    /** 이보다 멀면 역에 있다고 보지 않는다(집에서 켰을 때 엉뚱한 역이 채워지지 않게). */
    static let maxMeters = 1000.0

    static func find(_ stations: [Station], lat: Double, lon: Double) -> NearbyStation? {
        stations.compactMap { s -> (Station, Double)? in
            guard let a = s.lat, let b = s.lon else { return nil }
            return (s, distance(lat, lon, a, b))
        }
        .filter { $0.1 <= maxMeters }
        .min { $0.1 < $1.1 }
        .map { NearbyStation(station: $0.0, meters: Int($0.1.rounded())) }
    }

    /** 두 점 사이 지구 표면 거리(m). */
    static func distance(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = 6_371_000.0
        let dLat = (lat2 - lat1) * .pi / 180
        let dLon = (lon2 - lon1) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * .pi / 180) * cos(lat2 * .pi / 180) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(min(1, sqrt(h)))
    }
}
