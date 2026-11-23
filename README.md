# NowStation iOS (지금역)

지하철에서 **지금 무슨 역인지**를 잠금화면과 다이나믹 아일랜드에 보여 주는 앱의 iOS 버전입니다.
타는 역과 내릴 역을 고르고 시작하면, 승강장 전광판처럼 들어오는 열차가 보이고 탈 열차를 고르면 그 열차를 실제 위치대로 따라가며 갈아탈 역·내릴 역 한 정거장 전에 알려 줍니다.

- 경로·열차 목록·따라가기 판단은 서버가 합니다 → [NowStation-Server](https://github.com/sinadsl1457/NowStation-Server)(구조도와 판단 원리)
- 먼저 만든 Android 앱(Google Play 출시 준비 중) → [NowStation-Android](https://github.com/sinadsl1457/NowStation-Android)
- 이 iOS 앱은 화면·문구·판단 규칙을 Android와 같게 옮겼고, **무료 Apple 계정으로 내 폰에 설치해 실제 지하철에서 시험하는 용도**입니다.

<p align="center"><img src="docs/demo/nowstation-demo.gif" width="300" alt="태평에서 야탑까지: 역 고르기, 다가오는 열차 고르기, 한 정거장 전 알림, 도착"></p>
<p align="center"><sub>2026-11-16 오전 녹화 열차 데이터를 재생 서버로 흘려 시뮬레이터에서 찍은 장면(5분 23초 → 29초 요약, <a href="docs/demo/nowstation-demo.mp4">mp4</a>). 시뮬레이터에는 폰 센서가 없어 공공 데이터 속도로 진행</sub></p>

| 홈 | 역 검색 | 다가오는 열차 고르기 | 도착 |
|---|---|---|---|
| <img src="docs/screenshots/home.png" width="190"> | <img src="docs/screenshots/search.png" width="190"> | <img src="docs/screenshots/riding.png" width="190"> | <img src="docs/screenshots/alight.png" width="190"> |

| 처음 실행 | 가이드 1 | 가이드 2 | 가이드 3 | 가이드 4 |
|---|---|---|---|---|
| <img src="docs/demo/first-run.gif" width="150" alt="시작 화면 아이콘이 홈의 노선 그림으로 바뀌며 홈이 자리 잡고, 가이드 4장이 올라온다"> | <img src="docs/screenshots/guide-1.png" width="150"> | <img src="docs/screenshots/guide-2.png" width="150"> | <img src="docs/screenshots/guide-3.png" width="150"> | <img src="docs/screenshots/guide-4.png" width="150"> |

<sub>앱을 처음 켜면 시작 화면의 아이콘이 홈 머리의 노선 그림으로 바뀌며 홈이 자리 잡고(약 1.25초, 코드로 그림), 가이드 4장이 올라옵니다. 알림·위치 권한은 마지막 장 버튼에서 묻고, 가이드는 홈 오른쪽 위 ? 로 다시 봅니다(<a href="docs/demo/first-run.mp4">mp4</a>, 시뮬레이터에서 GuideUITests가 넘기며 녹화).</sub>

<sub>홈·역 검색은 시뮬레이터에서 실제 서버를 상대로 UI 테스트가 누르며 찍은 화면, 탑승 중·내릴 역 직전은 같은 화면 코드를 테스트에서 그린 것입니다(실제 열차 없이는 그 상태가 되지 않아서).</sub>

**AI와 함께 개발하며 방향을 바꾼 일:** AI가 처음 내놓은 "센서로 탄 열차 찾기"가 실제 지하철에서 실패해, 개발자가 같은 일을 하는 앱을 참고해 시나리오와 핵심 로직을 전면 수정했습니다(전광판처럼 고르고 고른 열차를 따라가기). 자세한 두 사례는 [서버 README](https://github.com/sinadsl1457/NowStation-Server#ai와-함께-개발하며-방향을-바꾼-일).

## 기술적으로 신경 쓴 부분

| 문제 | 해결 |
|---|---|
| 무료 Apple 계정은 **APNs(서버 푸시)를 쓸 수 없음**. 그런데 iOS는 화면을 끄면 앱을 곧 재워서 서버 상태를 받아 올 수 없음 | 탑승하는 동안만 위치 갱신을 켜 둔다(`UIBackgroundModes: location`, 앞에서 켠 위치 갱신은 화면을 꺼도 이어진다). 앱이 깨어 있게 하려는 것이고 위치 값은 쓰지 않는다(지하라 부정확). 탑승을 끝내면 바로 끈다 |
| 서버 푸시 없이 잠금화면을 바꿔야 함 | Live Activity를 **앱이 직접** 갱신한다. 내릴 역 직전에는 `AlertConfiguration`으로 잠금화면을 켜고 소리를 내고, 로컬 알림과 진동을 함께 보낸다 |
| 가속도 센서는 속도가 바뀌는 순간만 느껴서, 일정하게 달리는 열차와 멈춘 열차를 구분하지 못함 | 상태를 재지 않고 **사건만** 잡는다: 4초 넘게 이어지는 가속 = 출발, 출발과 반대 방향 감속이 끝남 = 도착. Android의 판단 규칙을 그대로 옮기고 **같은 합성 신호 테스트**로 맞춘 결과인지 확인 |
| 지하에서 연결이 자주 끊김 | 끊겨도 마지막 역을 그대로 보여 주고 "연결 끊김"만 표시. 못 보낸 움직임은 쌓아 뒀다가 다시 연결되면 한꺼번에 보낸다(서버는 늦게 온 움직임도 일어난 시각대로 판단) |
| 두 플랫폼의 문구가 어긋나기 쉬움 | 화면과 잠금화면 문구를 `RideTexts` 한곳에 두고, Android와 같은 문장인지 테스트로 고정 |
| 공개 저장소에 서버 주소(EC2 IP)를 올리지 않아야 함 | 주소는 저장소에 안 올라가는 `Config/Local.xcconfig`에만 둔다. 없으면 이 컴퓨터의 서버(`http://localhost:8080/`)를 본다 |

### 한계(무료 계정, 개인 테스트용)
- 7일마다 Xcode로 다시 설치해야 한다(무료 서명 만료). 한 폰에 무료 서명 앱은 3개까지
- 탑승 중 앱을 위로 밀어 강제 종료하면 멈춘다(APNs가 없어 다시 깨울 방법이 없음)
- 움직임 판단 기준값은 Android와 같은 값으로, 실제 지하철에서 다시 맞춰야 한다

## 구조

```
NowStation/
├ App/       진입점. 탑승 중이면 탑승 화면, 아니면 홈
├ Core/      서버 API(연결 실패·404·400·서버 오류 구분), 색·노선 칩(위젯과 같이 씀)
├ Station/   홈·역 검색·최근 경로(HomeViewModel), 런치 애니메이션
├ Guide/     처음 실행 가이드 4장(한 번 보면 다시 안 뜸, 홈 ? 로 다시 보기)
└ Ride/      진행 중인 탑승(RideTracker: 화면이 사라져도 계속돼야 해서 앱에 하나)
   ├ Motion/      가속도 → 출발·도착 사건(순수 Swift)
   └ Background/  RideRunner: 깨어 있기, 센서 20Hz, 5초 갱신, Live Activity, 내릴 역 알림
Shared/           Live Activity 데이터 모양(앱 + 위젯)
NowStationWidget/ 잠금화면·다이나믹 아일랜드
```

Swift·SwiftUI·Observation(iOS 17+), 외부 라이브러리 없음. 프로젝트 파일은 [XcodeGen](https://github.com/yonaskolb/XcodeGen)이 `project.yml`로 만든다.

## 테스트

**실제 지하철 탑승 시험(2026-11-20, 이 앱을 iPhone에 설치)**: 수인분당선 야탑 → 복정(6120), 복정 → 모란(6591, 골라 둔 열차를 목록에서 바꿈). 이번 역·남은 정거장·한 정거장 전 알림·도착이 실제 열차와 맞는 타이밍에 바뀜(서버 로그로 확인, 시험은 계속)

**단위 35개 + 화면 흐름 3개**(`xcodebuild test -scheme NowStation -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`, 2026-11-20 전부 통과)

**탑승 따라가기(`RideTrackerTests` 9)**: 앱의 핵심 상태
- 서버 응답의 경로 구간과 들어오는 열차 목록 읽기, 목록에서 다른 열차를 고르면 그 열차로 바꾸기
- 남은 정거장은 늘 최종 목적지까지, 갈아탈 역은 한 정거장 전 띠로만(전체 화면은 내릴 역에서만)
- 안내 띠(따라가는 열차, 갈아타기), 내릴 역 알림은 켜지는 순간 한 번만
- 지하에서 끊기면 마지막 역은 두고 "연결 끊김"만 표시, 움직임은 쌓아 뒀다 보내기 / 서버가 탑승을 모르면 끝내고 알리기
- 화면·잠금화면 문구가 Android와 같은지

**화면 흐름(UI 테스트 3개, 시뮬레이터)**
- `GuideUITests`: 처음 실행처럼 띄워 런치 애니메이션 → 가이드 4장 → 마지막 장에서 권한 → 홈
- `RideFlowUITests`(실제 서버): 역 고르기 → 탑승 시작 → 골라 둔 열차·경로 구간·들어오는 열차 확인 → 다른 열차 고르기 → 끝내기
- `ScreenshotUITests`(재생 서버): 녹화 데이터로 태평 → 야탑 도착까지 가며 README 화면을 찍는다

**홈·경로 고르기(8)**: 내릴 역 필수, 같은 역이면 시작 안 함, 타는 역 ↔ 내릴 역 바꾸기, 최근 경로는 칸에만 채움, 내릴 역 없이 저장된 옛 최근 경로 / 한글 입력 중 앞 검색이 취소된 것을 "서버에 연결할 수 없어요"로 띄우던 버그(실기기에서 발견, 실패하는 테스트로 고정)

**폰 움직임(14)**: 지금은 공공 데이터보다 출발을 먼저 알아채는 데만 쓴다
- 사건 판단 12: Android와 같은 합성 신호(출발·도착, 걷기, 짧은 밀림, 폰 돌리기) + iOS 실기기에서 발견한 것(폰을 기울여 내려놓기, 손 각도가 천천히 바뀜, 자이로 오차)
- 센서 시각 2: 폰이 잠들었다 깨도 움직임을 실제 시각으로(실기기에서 발견)

**그 밖(4)**: 노선 배지 기호, 탑승 시각 24시간제, 화면 그리기 2(탑승·내릴 준비 화면, 노선 둘인 역을 좁은 폭 320~402pt에서)

## CI/CD

- **CI**(`.github/workflows/ios.yml`): main에 push하면 GitHub의 맥 서버가 XcodeGen으로 프로젝트를 만들고 빌드 + 단위 테스트 35개. 문서만 바꾼 push는 건너뜀. UI 테스트는 실제 서버에 붙어야 해서 로컬에서만
- **CD는 없음**: TestFlight·App Store는 유료 개발자 계정이 필요하고, 무료 서명은 맥에 폰을 연결해야 만들어져서 서버에서 할 수 없다. 설치는 맥에서 `xcodebuild -configuration Release ... -allowProvisioningUpdates` → `xcrun devicectl device install app`

## 실행

1. `brew install xcodegen` → `xcodegen generate`
2. 서버 주소(선택): `Config/Local.xcconfig`에 `API_BASE_URL = https:/$()/<서버 주소>/`. 없으면 이 컴퓨터의 서버(서버 저장소의 재생 모드로 실제 녹화 데이터를 흘릴 수 있다)
3. Xcode에서 `NowStation.xcodeproj`를 열고 Signing의 Team을 내 계정으로 → 실행
