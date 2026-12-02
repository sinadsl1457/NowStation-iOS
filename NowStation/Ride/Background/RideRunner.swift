import ActivityKit
import AudioToolbox
import CoreLocation
import CoreMotion
import Foundation
import UserNotifications

/**
 * 탑승하는 동안 돌아가는 것들(Android의 포그라운드 서비스 자리).
 * - 앱이 잠들지 않게: 위치 갱신을 켜 둔다(APNs 없이 혼자 쓰는 빌드. 위치 값은 쓰지 않는다)
 * - 가속도 → 출발·정차 사건 → 서버
 * - 5초마다 서버에서 새 상태
 * - 잠금화면·다이나믹 아일랜드(Live Activity), 내릴 역 직전 알림·진동
 */
@MainActor
final class RideRunner: NSObject {
    private let tracker: RideTracker
    private let probe: SensorDriftProbe
    private let location = CLLocationManager()
    private let motion = CMMotionManager()
    private let motionQueue = OperationQueue()
    private var detector = MotionDetector()
    private var refreshTask: Task<Void, Never>?
    private var stationDismiss: Task<Void, Never>?
    private var activity: Activity<RideActivityAttributes>?

    private static let refreshSeconds: UInt64 = 5
    private static let gravity = 9.80665
    private static let useMotion = false

    init(tracker: RideTracker, probe: SensorDriftProbe) {
        self.tracker = tracker
        self.probe = probe
        super.init()
        motionQueue.maxConcurrentOperationCount = 1
        location.delegate = self
        tracker.onChange = { [weak self] old, new in self?.changed(old, new) }
        clearLeftovers()
    }

    /** 탑승 중에 앱이 죽으면 Live Activity가 운영체제에 남는다. 앱은 탑승을 이어 가지 않으므로 켜질 때 지운다. */
    private func clearLeftovers() {
        for a in Activity<RideActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /** 처음 시작 전에 한 번: 위치·알림 권한. */
    func requestPermissions() {
        if location.authorizationStatus == .notDetermined { location.requestWhenInUseAuthorization() }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func changed(_ old: ActiveRide?, _ new: ActiveRide?) {
        switch (old, new) {
        case (nil, let ride?): begin(ride)
        case (_?, nil): finish()
        case (_, let ride?):
            // 설정의 알림 스위치(갈아타기·내릴 역·진동)를 따른다
            let prefs = AlertSettings.current
            let alert = ActiveRide.alightAlertStarted(before: old, after: new) && prefs.allows(transfer: RideTexts.isTransfer(ride))
            updateActivity(ride, alert: alert)
            if alert { alertAlight(ride, vibrate: prefs.vibrate) }
            else if prefs.station && ActiveRide.stationPassed(before: old, after: new) { announceStation(ride) }
        default: break
        }
    }

    private func begin(_ ride: ActiveRide) {
        probe.begin()
        keepAwake()
        // 센서는 꺼 둔다(개발자 결정 2026-12-02): 붐비는 열차에서 앉아 영상을 보니 출발 16번 중 맞게 잡은 게 없고 틀린 출발 2번.
        // 서버도 움직임을 판단에 쓰지 않는다(RideRules.useMotion). 감지 코드와 테스트는 다시 시도할 때를 위해 남긴다
        if Self.useMotion { startMotion() }
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.refreshSeconds * 1_000_000_000)
                await self?.tracker.refresh()
            }
        }
        startActivity(ride)
    }

    private func finish() {
        probe.end()
        refreshTask?.cancel()
        refreshTask = nil
        stationDismiss?.cancel()
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.stationNotice])
        motion.stopDeviceMotionUpdates()
        letSleep()
        let a = activity
        activity = nil
        Task { await a?.end(nil, dismissalPolicy: .immediate) }
    }

    // MARK: 깨어 있기

    private func keepAwake() {
        location.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        location.distanceFilter = kCLDistanceFilterNone
        location.pausesLocationUpdatesAutomatically = false
        location.allowsBackgroundLocationUpdates = true
        location.showsBackgroundLocationIndicator = true
        location.startUpdatingLocation()
    }

    /** 탑승이 끝나면 위치 갱신과 백그라운드 허용을 함께 끈다. */
    private func letSleep() {
        location.stopUpdatingLocation()
        location.allowsBackgroundLocationUpdates = false
        location.showsBackgroundLocationIndicator = false
    }

    // MARK: 움직임

    private func startMotion() {
        // 가속도 + 자이로(회전 빠르기: 사람이 폰을 들거나 내려놓는지 가린다)를 한 번에 받는다
        guard motion.isDeviceMotionAvailable else { return }
        detector = MotionDetector()
        let detector = self.detector
        motion.deviceMotionUpdateInterval = 0.05
        motion.startDeviceMotionUpdates(to: motionQueue) { [weak self] data, _ in
            guard let data else { return }
            let g = Self.gravity
            let at = SensorClock.wallTime(of: data.timestamp, now: Date(), uptime: ProcessInfo.processInfo.systemUptime)
            // 판단 규칙은 중력 포함 가속도를 받는다(Android와 같은 입력)
            let a = (x: data.gravity.x + data.userAcceleration.x, y: data.gravity.y + data.userAcceleration.y, z: data.gravity.z + data.userAcceleration.z)
            let r = data.rotationRate
            let sample = AccelSample(at: at, x: a.x * g, y: a.y * g, z: a.z * g, gyro: Vec(x: r.x, y: r.y, z: r.z))
            guard let event = detector.accept(sample) else { return }
            Task { @MainActor [weak self] in await self?.tracker.report(event) }
        }
    }

    // MARK: Live Activity

    private func startActivity(_ ride: ActiveRide) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = RideActivityAttributes(origin: ride.origin, destination: ride.destination)
        activity = try? Activity.request(attributes: attributes,
                                         content: .init(state: RideTexts.activityState(ride), staleDate: nil))
    }

    private func updateActivity(_ ride: ActiveRide, alert: Bool) {
        guard let activity else { return }
        let content = ActivityContent(state: RideTexts.activityState(ride), staleDate: nil)
        Task {
            if alert {
                // 잠금화면이 켜지며 알림처럼 보인다(APNs 없이 앱이 직접 갱신)
                let config = AlertConfiguration(title: "\(RideTexts.alertTitle(ride))",
                                                body: RideTexts.isTransfer(ride) ? "갈아탈 준비하세요" : "내릴 준비하세요", sound: .default)
                await activity.update(content, alertConfiguration: config)
            } else {
                await activity.update(content)
            }
        }
    }

    // MARK: 내릴 역 알림

    private func alertAlight(_ ride: ActiveRide, vibrate: Bool) {
        if vibrate { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
        let content = UNMutableNotificationContent()
        content.title = RideTexts.title(ride)
        content.body = ride.view.nextStation.map { "다음 역 \($0)" } ?? ""
        content.sound = .default
        let request = UNNotificationRequest(identifier: "alight-\(ride.view.rideId)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    /** 역을 떠날 때 토스트처럼: 소리 없이 배너만, 2.5초 뒤 지운다(개발자 결정: 5초는 길다). 같은 이름으로 덮어써 알림 센터에 쌓이지 않는다. */
    private func announceStation(_ ride: ActiveRide) {
        let content = UNMutableNotificationContent()
        content.title = RideTexts.title(ride)
        content.body = RideTexts.remaining(ride) ?? RideTexts.detail(ride)
        content.sound = nil
        content.threadIdentifier = Self.stationNotice
        let center = UNUserNotificationCenter.current()
        center.add(UNNotificationRequest(identifier: Self.stationNotice, content: content, trigger: nil))
        stationDismiss?.cancel()
        stationDismiss = Task {
            try? await Task.sleep(for: .milliseconds(2500))
            guard !Task.isCancelled else { return }
            center.removeDeliveredNotifications(withIdentifiers: [Self.stationNotice])
        }
    }

    static let stationNotice = "station"
}

extension RideRunner: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
