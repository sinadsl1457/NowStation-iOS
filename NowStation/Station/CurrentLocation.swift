import CoreLocation
import Foundation

enum LocationResult: Equatable {
    case located(lat: Double, lon: Double)
    case noPermission
    case unavailable
}

/** 지금 위치 한 번. [ask]면 아직 안 물었을 때 묻고 답을 기다린다(켤 때는 묻지 않음: 가이드에서 이유를 보여 준 뒤 묻는다). */
protocol CurrentLocation {
    func get(ask: Bool) async -> LocationResult
}

/** 위치를 쓰지 않는 자리(화면 그리기 테스트 등). */
struct NoCurrentLocation: CurrentLocation {
    func get(ask: Bool) async -> LocationResult { .noPermission }
}

/** CLLocationManager로 한 번 받는다(최대 10초). 위치 값은 폰 밖으로 보내지 않는다. */
@MainActor
final class DeviceCurrentLocation: NSObject, CurrentLocation, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var authWaiters: [CheckedContinuation<Void, Never>] = []
    private var locationWaiters: [CheckedContinuation<CLLocation?, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func get(ask: Bool) async -> LocationResult {
        if manager.authorizationStatus == .notDetermined {
            guard ask else { return .noPermission }
            await withCheckedContinuation { c in
                authWaiters.append(c)
                manager.requestWhenInUseAuthorization()
            }
        }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: break
        default: return .noPermission
        }
        let found = await withTaskGroup(of: CLLocation?.self) { group in
            group.addTask { await self.requestOnce() }
            group.addTask {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            await self.finish(nil) // 시간이 다 되면 기다리던 쪽도 끝낸다
            return first
        }
        guard let found else { return .unavailable }
        return .located(lat: found.coordinate.latitude, lon: found.coordinate.longitude)
    }

    private func requestOnce() async -> CLLocation? {
        await withCheckedContinuation { c in
            locationWaiters.append(c)
            manager.requestLocation()
        }
    }

    private func finish(_ location: CLLocation?) {
        let waiters = locationWaiters
        locationWaiters = []
        waiters.forEach { $0.resume(returning: location) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard manager.authorizationStatus != .notDetermined else { return }
            let waiters = authWaiters
            authWaiters = []
            waiters.forEach { $0.resume() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in finish(locations.last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in finish(nil) }
    }
}
