import ActivityKit
import SwiftUI
import UserNotifications

/** 앱에 하나씩: 서버, 탑승, 탑승 중 돌아가는 것들. 화면 이동 없이 "탑승 중이면 탑승 화면, 아니면 홈". */
@MainActor
final class AppModel {
    let tracker: RideTracker
    let runner: RideRunner
    let home: HomeViewModel
    let reservations = Reservations(store: DefaultsReservationStore(), alarms: LocalNotificationAlarms(), display: LiveActivityReservationDisplay())
    let probe = SensorDriftProbe()

    init() {
        let api = APIClient()
        tracker = RideTracker(repository: RemoteRideRepository(api: api))
        runner = RideRunner(tracker: tracker, probe: probe)
        home = HomeViewModel(stations: RemoteStationRepository(api: api), tracker: tracker, recentStore: DefaultsRecentRouteStore())
    }

    /** 예약의 "탑승 시작"(알림 버튼·잠금화면 카드): 그 경로로 바로 시작하고 예약 카드는 내린다(탑승 카드가 대신 뜬다). */
    func startReserved(_ id: String) async {
        guard tracker.state == nil, let r = reservations.find(id) else { return }
        LiveActivityReservationDisplay().hide(id)
        await home.startRoute(origin: r.origin, destination: r.destination)
    }

    /** 잠금화면 카드의 "예약 취소"(한 번짜리는 예약을 끈다) / "닫기"(반복은 오늘 카드만). */
    func closeReserved(_ id: String) {
        if let r = reservations.find(id), !r.repeats {
            reservations.setEnabled(id, false)
        } else {
            LiveActivityReservationDisplay().hide(id)
        }
    }
}

@main
struct NowStationApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    /** 앱 모델은 AppDelegate가 갖는다: 알림 버튼으로 화면 없이 깨어날 때도 예약을 다뤄야 해서. */
    private var model: AppModel { delegate.model }
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView(tracker: model.tracker, home: model.home, reservations: model.reservations, probe: model.probe, askPermissions: model.runner.requestPermissions)
                // 처음 실행이면 가이드 마지막 장 버튼에서 묻는다(이유를 보여 준 뒤). 이미 본 사람은 전처럼 켤 때
                .onAppear { if GuideStore.seen { model.runner.requestPermissions() } }
                // 잠금화면 예약 카드의 "탑승 시작"(nowstation://reservation/start/<id>)
                .onOpenURL { url in
                    guard url.host() == "reservation", url.pathComponents.dropFirst().first == "start", let id = url.pathComponents.last else { return }
                    Task { await model.startReserved(id) }
                }
        }
        // iOS는 알림이 울려도 앱을 깨우지 않는다 → 앞으로 올 때 지난 한 번짜리를 끄고 다시 건다
        .onChange(of: phase) { _, p in if p == .active { model.reservations.refresh() } }
    }
}

struct RootView: View {
    let tracker: RideTracker
    let home: HomeViewModel
    var reservations: Reservations?
    var probe: SensorDriftProbe?
    var askPermissions: () -> Void = {}
    // 첫 실행 애니메이션: 앱을 새로 켤 때 홈에서만. UI 테스트는 덮개가 첫 탭을 가져가지 않게 애니메이션·가이드를 끈다
    @State private var intro = LaunchIntro()
    private let skipIntro = ProcessInfo.processInfo.arguments.contains("-skipLaunchIntro")
    // UI 테스트(-skipLaunchIntro)는 처음 실행 가이드만 건너뛰고, 설정의 "사용법 다시 보기"로는 연다
    @State private var showGuide = !GuideStore.seen && !ProcessInfo.processInfo.arguments.contains("-skipLaunchIntro")

    var body: some View {
        Group {
            if let ride = tracker.state {
                RideScreen(ride: ride, probe: probe,
                           loadStrip: { try await tracker.strip() },
                           onPick: { try await tracker.choose($0, line: $1) }) { Task { await tracker.end() } }
                    .onAppear { intro.finished = true }
            } else {
                let running = !(intro.finished || skipIntro)
                ZStack {
                    HomeView(vm: home, onShowGuide: { withAnimation(.easeOut(duration: 0.35)) { showGuide = true } }, reservations: reservations)
                        .environment(\.launchIntro, running ? intro : nil)
                    // 런치 애니메이션이 끝나 홈이 된 뒤 아래에서 올라온다. 처음 한 번만(다시 보기는 홈에서)
                    if !running && showGuide {
                        GuideView {
                            GuideStore.markSeen()
                            withAnimation(.easeOut(duration: 0.3)) { showGuide = false }
                            askPermissions()
                        }
                        .transition(.move(edge: .bottom))
                    }
                    if running { LaunchOverlay(intro: intro) }
                }
                .animation(.easeOut(duration: 0.4), value: running)
            }
        }
        // 파란 화면(홈 머리 영역, 내릴 준비)에서는 상태 표시줄 글자를 흰색으로. 화면 색은 모두 직접 정해 두었다
        .preferredColorScheme(tracker.state.map { $0.view.prepareToAlight ? .dark : .light } ?? .dark)
        .alert("탑승 정보를 잃었어요", isPresented: Binding(get: { tracker.lostNotice }, set: { tracker.lostNotice = $0 })) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("서버가 다시 시작돼 탑승을 이어 갈 수 없어요. 다시 시작해 주세요.")
        }
    }
}

/** 앱을 보고 있을 때도 내릴 역 알림이 배너·소리로 뜨게. */
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor lazy var model = AppModel()

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        LocalNotificationAlarms.registerCategory()
        // 잠금화면 예약 카드의 닫기 버튼은 앱이 꺼져 있으면 화면 없이 깨어나 여기로 온다
        ReservationActivityAction.close = { [weak self] id in self?.model.closeReserved(id) }
        return true
    }

    /**
     * 예약 알림 버튼. "5분 뒤 다시"는 앱을 열지 않아서 꺼져 있던 앱이 화면 없이 깨어난다 → 화면을 기다리지 않고 여기서
     * 알림 등록이 끝날 때까지 기다린다(돌아가면 곧 다시 잠든다).
     */
    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let id = response.notification.request.content.userInfo[LocalNotificationAlarms.idKey] as? String,
              let r = model.reservations.find(id) else { return }
        switch response.actionIdentifier {
        case LocalNotificationAlarms.startAction:
            await model.startReserved(r.id)
        case LocalNotificationAlarms.snoozeAction:
            let now = Date()
            await LocalNotificationAlarms().snoozeNow(r, at: now.addingTimeInterval(TimeInterval(Reservation.snoozeMinutes * 60)), now: now)
        default: break
        }
    }

    /**
     * 탑승 중(백그라운드에서 도는 중)에 밀어 닫으면 운영체제가 끝내기 직전에 한 번 부른다.
     * 다이나믹 아일랜드 표시는 앱이 죽어도 남아서(실기기) 여기서 끈다. 곧 죽으므로 끝날 때까지 잠깐(최대 2초) 기다린다.
     */
    func applicationWillTerminate(_ application: UIApplication) {
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            for a in Activity<RideActivityAttributes>.activities {
                await a.end(nil, dismissalPolicy: .immediate)
            }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 2)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
