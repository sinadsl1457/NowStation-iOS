import XCTest

/** 홈 → 역 고르기 → 출발 예약 시트 → 시계판으로 오전 10:00 → 반복 화~토 → 저장 → 홈 예약 목록 → 전체 목록에서 밀어 삭제. 단계마다 화면을 첨부한다. */
final class ReservationUITests: XCTestCase {
    func test_화요일부터_토요일_오전_10시_예약을_만들고_지운다() {
        let app = XCUIApplication()
        app.launchArguments += ["-skipLaunchIntro"]
        app.launch()
        addUIInterruptionMonitor(withDescription: "권한") { alert in
            for label in ["허용", "Allow", "앱을 사용하는 동안 허용", "Allow While Using App"] where alert.buttons[label].exists {
                alert.buttons[label].tap(); return true
            }
            return false
        }

        // 앞선 실행이 남긴 탑승·예약을 치운다(같은 시뮬레이터를 다시 쓴다)
        if app.buttons["탑승 끝내기"].waitForExistence(timeout: 3) {
            app.buttons["탑승 끝내기"].tap()
            app.alerts.buttons["끝내기"].tap()
        }
        let row = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '전에 알려요'")).firstMatch
        while row.waitForExistence(timeout: 2) {
            row.tap()
            XCTAssertTrue(app.staticTexts["예약 고치기"].waitForExistence(timeout: 5))
            app.swipeUp()
            app.buttons["예약 삭제"].tap()
        }

        pick(app, "태평")
        pick(app, "야탑")
        let reserve = app.buttons["출발 예약"]
        XCTAssertTrue(reserve.waitForExistence(timeout: 5))
        reserve.tap()
        XCTAssertTrue(app.staticTexts["출발 예약"].waitForExistence(timeout: 5))
        snap(app, "1-예약-시트")

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '오전' OR label BEGINSWITH '오후'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["나갈 시각"].waitForExistence(timeout: 5))
        snap(app, "2-시계판")
        app.buttons["오전"].tap()
        app.buttons["10시"].tap()
        XCTAssertTrue(app.buttons["00분"].waitForExistence(timeout: 3), "시를 고르면 분으로 넘어간다")
        app.buttons["00분"].tap()
        snap(app, "3-오전-10시")
        app.buttons["확인"].tap()
        XCTAssertTrue(app.buttons["오전 10:00"].waitForExistence(timeout: 3))

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '반복'")).firstMatch.tap()
        for d in ["화", "수", "목", "금", "토"] { app.buttons["매주 \(d)요일"].tap() }
        snap(app, "4-반복-화토")
        app.buttons["뒤로"].tap()
        XCTAssertTrue(app.staticTexts["화~토"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["매주 화~토 오전 10:00에 나가요. 오전 9:50에 알려 드려요. 오늘부터 끌 때까지 계속돼요."].exists)
        snap(app, "5-돌아옴")

        app.buttons["저장"].tap()
        // 알림 권한 창이 떠 있으면 위 모니터가 처리(홈 머리 왼쪽 위 빈자리를 눌러 깨운다: 가운데는 탑승 시작 버튼)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.06)).tap()
        XCTAssertTrue(app.staticTexts["반복 · 10분 전에 알려요"].waitForExistence(timeout: 10), "홈 예약 목록")
        snap(app, "6-홈-예약-목록")

        // 홈에서 밀어 "수정" → 고치기 시트, 닫으면 줄도 닫혀 있다
        swipeLeft(app, on: app.staticTexts["반복 · 10분 전에 알려요"])
        XCTAssertTrue(app.buttons["수정"].waitForExistence(timeout: 3), "홈에서도 밀면 수정·삭제 버튼이 나온다")
        app.buttons["수정"].tap()
        XCTAssertTrue(app.staticTexts["예약 고치기"].waitForExistence(timeout: 5))
        // 시트 제목을 잡고 화면 아래까지 끌어내려 닫는다(swipeDown은 시트 안 스크롤만 움직였다)
        let title = app.staticTexts["예약 고치기"]
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        snap(app, "6b-수정-닫음")
        XCTAssertTrue(app.staticTexts["예약 고치기"].waitForNonExistence(timeout: 5), "시트를 내리면 닫힌다")
        XCTAssertTrue(app.staticTexts["반복 · 10분 전에 알려요"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["삭제"].exists, "수정을 누르면 줄이 닫힌다")

        // 제목 오른쪽 "전체 N" → 전체 목록(밀려 들어옴) → 줄을 왼쪽으로 밀어 삭제 → 다 지우면 홈으로
        app.buttons["예약 전체 보기, 1개"].tap()
        XCTAssertTrue(app.staticTexts["왼쪽으로 밀면 수정하거나 삭제할 수 있어요"].waitForExistence(timeout: 5))
        snap(app, "7-전체-목록")
        swipeLeft(app, on: app.staticTexts["반복 · 10분 전에 알려요"])
        XCTAssertTrue(app.buttons["삭제"].waitForExistence(timeout: 3), "밀면 수정·삭제 버튼이 나온다")
        XCTAssertTrue(app.buttons["수정"].exists)
        snap(app, "8-밀기")
        app.buttons["삭제"].tap()
        XCTAssertFalse(app.staticTexts["반복 · 10분 전에 알려요"].waitForExistence(timeout: 3), "지우면 목록에서 사라진다")
        XCTAssertTrue(app.buttons["출발 예약"].waitForExistence(timeout: 5), "다 지우면 홈으로 돌아온다")
        snap(app, "9-삭제-홈")
    }

    /** 사람 손처럼 천천히 왼쪽으로 민다(XCUIElement.swipeLeft는 글자 칸 안에서만 짧게 민다). 카드 오른쪽에서 화면 왼쪽 가까이까지. */
    private func swipeLeft(_ app: XCUIApplication, on element: XCUIElement) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let y = element.frame.midY
        let start = origin.withOffset(CGVector(dx: app.frame.width * 0.62, dy: y))
        let end = origin.withOffset(CGVector(dx: app.frame.width * 0.12, dy: y))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.05)
    }

    private func pick(_ app: XCUIApplication, _ name: String) {
        app.staticTexts["고르기"].firstMatch.tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5))
        app.textFields.firstMatch.typeText(name)
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 10))
        app.staticTexts[name].firstMatch.tap()
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
