import XCTest

// 테스트 계층: E2E — 실제 앱을 시뮬레이터에서 예시 데이터(메모리 저장소)로 띄워 주요 화면을 차례로 열고
// 스크린샷을 남긴다. 화면이 열리는지 확인하는 것이 목적이고, 지도 검색 결과처럼 네트워크에 기대는 내용은 검증하지 않는다.
final class ScreenTourTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        // 빈 상태 투어는 예시 데이터 없이 메모리 저장소만 쓴다(처음 설치한 사람이 보는 화면).
        var seed = name.contains("test_emptyTour") ? ["-inMemoryStore"] : ["-ui-demo"]
        // 미리보기 영상엔 '이름 정하기' 자리 표시 대신 이름이 들어간 인사를 보인다(UserDefaults 실행 인자).
        if name.contains("test_app_preview") { seed += ["-myNickname", "하준"] }
        app.launchArguments = seed + ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-skipSplash", "-skipOnboarding"]
        addUIInterruptionMonitor(withDescription: "권한") { alert in
            for label in ["Don’t Allow", "Don't Allow", "허용 안 함", "OK", "확인"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
        app.launch()
    }

    /// 훈련 탭 세 갈래(연습·경기·드릴)를 예시 데이터로 위에서 아래까지 찍는다(색 배치 비교용, 12-09).
    func test_trainingBranches() {
        tab("훈련")
        for b in ["연습", "경기", "드릴"] {
            branch(b)
            for i in 0..<4 { snap("T-\(b)-\(i)"); app.swipeUp(); sleep(1) }
            for _ in 0..<5 { app.swipeDown() }
        }
    }

    /// 같은 예시 데이터로 기록 방식 '보통'(지금 홈)과 '간단'(간단 홈)의 홈을 위에서 아래까지 찍어 비교한다(12-08).
    /// 예시 데이터엔 실력 레벨이 없어 양쪽 다 실력 질문 카드가 화면 한 장을 차지했다. 레벨을 정해 실제 사용자 홈처럼 찍는다.
    func test_homeSimpleVsFull() {
        for mode in ["normal", "simple"] {
            app.terminate()
            app.launchArguments += ["-player.level", "growing", "-record.mode", mode]
            app.launch()
            XCTAssertTrue(app.buttons["tab-홈"].waitForExistence(timeout: 15), "홈 탭이 보여야 한다")
            sleep(2)
            if mode == "simple" {
                // 한 화면 요약판: 예시 데이터(다음 경기·돌아보기 알림이 있는 주)에서도 스크롤 없이 바로 기록하기까지 보여야 한다.
                let quick = app.buttons.matching(NSPredicate(format: "label CONTAINS '드릴 시작'")).firstMatch
                let barTop = app.buttons["tab-홈"].frame.minY - 4
                XCTAssertTrue(quick.exists, "간단 요약판에 바로 기록하기가 없다")
                XCTAssertLessThanOrEqual(quick.frame.maxY, barTop, "예시 데이터에서 바로 기록하기가 첫 화면 밖이다")
            }
            for i in 0..<8 { snap("H-\(mode)-\(i)"); app.swipeUp(); sleep(1) }
            app.launchArguments.removeLast(4)
        }
    }

    /// 기록이 하나도 없을 때 일곱 탭과 훈련 세 갈래, 컨디션, (+) 메뉴가 어떻게 보이는지 남긴다.
    func test_emptyTour() {
        XCTAssertTrue(app.buttons["tab-홈"].waitForExistence(timeout: 15), "홈 탭이 보여야 한다")
        snap("E01-home"); app.swipeUp(); snap("E01b-home-bottom")
        if tapVisible("새 기록") { sleep(1); snap("E01c-new-record-menu"); tapButton("취소") }
        tab("기록"); snap("E02-diary"); app.swipeUp(); snap("E02b-diary-bottom")
        tab("기록"); if tapText("컨디션 흐름") { sleep(1); snap("E02c-condition"); back() }
        tab("훈련"); for b in ["연습", "경기", "드릴"] { branch(b); snap("E03-training-\(b)"); app.swipeUp(); snap("E03b-training-\(b)-bottom"); for _ in 0..<3 { app.swipeDown() } }
        tab("성장"); snap("E04-growth"); app.swipeUp(); snap("E04b-growth-bottom")
        tab("락커"); snap("E05-locker"); if tapButton("문 열기") { sleep(1); snap("E05b-locker-open") }
        app.swipeUp(); snap("E05c-locker-bottom")
        tab("홈"); if tapButton("home-팀") { sleep(1); snap("E07-team") }
        tab("홈"); if tapButton("home-뭐할까") { sleep(1); snap("E08-whatnow"); app.swipeUp(); snap("E08b-whatnow-bottom") }
        // 설정 맨 아래: 앱 정보, 처리방침·문의 링크.
        tab("홈")
        if tapButton("설정") { sleep(1); snap("E06-settings"); app.swipeUp(); app.swipeUp(); snap("E06b-settings-bottom"); tapButton("닫기") }
    }

    func test_tour() {
        XCTAssertTrue(app.buttons["tab-홈"].waitForExistence(timeout: 15), "홈 탭이 보여야 한다")
        snap("01-home")
        app.swipeUp(); snap("01b-home-bottom")

        // 수업 기록 편집기
        app.swipeDown()
        if newRecord("수업 기록") {
            snap("02-lesson-editor")
            if tapMore() { snap("02b-lesson-editor-mid"); app.swipeUp(); snap("02c-lesson-editor-bottom") }
            tapButton("닫기")
        }

        // 접힌 상태로도 저장되고 완료 화면이 나와야 한다(한 줄만 적고 저장).
        tab("홈")
        if newRecord("수업 기록") {
            // Form은 화면 밖 칸을 아직 안 만든다. 보일 때까지 조금씩 내린다.
            var lineView = app.textViews["오늘의 배움 한 줄"].firstMatch
            for _ in 0..<6 where !(lineView.exists && lineView.isHittable) {
                if app.textFields["오늘의 배움 한 줄"].firstMatch.exists { lineView = app.textFields["오늘의 배움 한 줄"].firstMatch; break }
                nudgeUp()
            }
            if lineView.waitForExistence(timeout: 3) {
                lineView.tap(); lineView.typeText("스톱 왼쪽이 잘 됐음")
                XCTAssertTrue(tapButton("저장"), "저장 버튼이 없다")
                // 지난 기록으로 짐작해 채운 장소·스케이트는 저장 전에 묻는다(SaveAsk). 짐작한 대로 고르고 넘어간다.
                for _ in 0..<4 {
                    let ask = app.alerts.firstMatch
                    guard ask.waitForExistence(timeout: 2) else { break }
                    snap("02g-save-ask")
                    ask.buttons.firstMatch.tap(); sleep(1)
                }
                XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5), "저장 후 완료 화면이 안 나왔다")
                snap("02h-saved")
                tapButton("닫기")
            } else {
                XCTFail("오늘의 배움 칸을 못 찾았다")
                tapButton("닫기")
            }
        }

        // 우리 팀: 일정·참석·라인업
        tab("홈")
        if tapText("목동 펭귄스") {
            snap("01c-team")
            if tapText("강남 베어스") {
                snap("01d-team-event"); app.swipeUp(); snap("01e-team-event-bottom")
                // 라인업을 링크 모양으로 바꿔 찍는다.
                let rink = app.segmentedControls.buttons.matching(NSPredicate(format: "label == %@", "링크장")).allElementsBoundByIndex.first { $0.isHittable }
                if let rink { rink.tap(); sleep(1); snap("01e2-lineup-rink") }
                back()
            }
            back()
        }

        // 미니게임 기록: 슛 차트
        if newRecord("미니게임 리뷰") {
            snap("02d-game-editor")
            if tapMore() {
                // 펼치면 슛 차트가 지금 위치보다 위에 생긴다. 위로 올린 뒤 찾는다.
                for _ in 0..<3 { app.swipeDown() }
                if tapText("슛 차트") { snap("02e-shot-chart") }
            }
            tapButton("닫기")
        }
        // 최근 기록에서 미니게임 상세
        tab("홈")
        if tapText("미니게임") { snap("02f-game-detail"); app.swipeUp(); snap("02g-game-detail-bottom"); back() }

        // 훈련 탭: 연습 · 경기 · 드릴
        tab("훈련"); for _ in 0..<3 { app.swipeDown() }
        snap("04d0-training-practice")
        branch("경기"); snap("04d1-training-game")
        branch("드릴")
        do {
            snap("04d-practice")
            if tapText("드릴 고르기") { snap("04e-drill-picker"); if tapText("라인 스톱") { sleep(1); snap("04f-drill-run"); tapButton("그만하기") } else { tapButton("닫기") } }
            if app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "고치기")).firstMatch.exists {
                app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "고치기")).firstMatch.tap(); sleep(1); snap("04m-routine-editor"); tapButton("닫기")
            }
        }

        // 하루 일기 편집기
        tab("홈"); for _ in 0..<3 { app.swipeDown() }
        if tapText("하루 일기") { sleep(1); snap("03b-journal-editor"); app.swipeUp(); snap("03c-journal-editor-bottom"); tapButton("닫기") }

        // 성장: 시즌 리포트, AI 요약
        tab("성장")
        if tapText("시즌 리포트 만들기") { sleep(2); snap("04k-season-report"); back() }
        tab("성장")
        if tapText("AI로 돌아보기") { sleep(1); snap("04l-ai-summary"); back() }

        // 설정 → Apple 건강
        tab("홈")
        // 쉼표까지: 설정 줄 이름은 "제목, 설명"이라 '보이는 칸'의 "Apple 건강을 연결하면…" 안내 글을 집지 않는다.
        if tapButton("설정") { if tapText("Apple 건강,") { sleep(1); snap("01h-health-connect"); back() }; tapButton("닫기") }

        // 성장: 컨디션 흐름
        tab("성장"); for _ in 0..<3 { app.swipeDown() }
        if tapText("컨디션 흐름") { sleep(2); snap("04i-condition"); app.swipeUp(); snap("04j-condition-list"); back() }

        // 성장: 기술 상세(내 최고)
        tab("성장")
        if tapText("하키 스톱") { sleep(1); snap("04g-skill-detail"); app.swipeUp(); snap("04h-skill-detail-bottom"); back() }

        // 홈 꾸미기·설정
        tab("홈")
        if tapText("홈 꾸미기") { sleep(1); snap("01f-home-edit"); tapButton("완료") }
        if tapButton("설정") { sleep(1); app.swipeUp(); snap("01g-settings"); tapButton("닫기") }

        // 다이어리
        tab("기록"); snap("03-diary")
        // 성장
        tab("성장"); for _ in 0..<3 { app.swipeDown() }; snap("04-growth")
        app.swipeUp(); snap("04b-growth-mid")
        app.swipeUp(); snap("04c-growth-bottom")
        // 팀·뭐할까는 성장 스크롤을 다 찍은 뒤에(앞에 끼우면 성장 중간·아래 캡처가 뭐할까 화면이 된다)
        tab("홈"); if tapButton("home-팀") { sleep(1); snap("07-team") }
        tab("홈"); if tapButton("home-뭐할까") { sleep(1); snap("08-whatnow"); app.swipeUp(); snap("08b-whatnow-bottom") }

        // 훈련(드릴) → 하키 아카데미 → 규칙·전술: 목록, 반칙 그림, 링크 구조, 전술
        drills(); snap("04n-practice-academy")
        openRules(); snap("05-explore")
        if tapText("자주 나오는 반칙") {
            snap("05b-fouls"); app.swipeUp(); snap("05c-fouls-bottom")
            // 끝까지 내렸을 때 마지막 줄이 하단 바·홈 버튼에 가리지 않는지 본다.
            for _ in 0..<3 { app.swipeUp() }
            snap("05c2-fouls-end"); back()
        }
        for (name, shot) in [("링크 구조", "05d-rink-rule"), ("선수 장비", "05d2-equipment"), ("주요 페널티", "05d3-penalties"),
                             ("경기 시간·연장", "05e-gametime"), ("골 무효", "05f-nogoal"), ("골키퍼가 반칙하면", "05f2-goalie"),
                             ("자주 듣는 말", "05f3-terms")] {
            openRules()
            if tapText(name) { snap(shot); back() }
        }
        openRules()
        if tapText("1-2-1 포어체크") { sleep(3); snap("05g-tactic"); back() }
        // 하단 바 가림 검사: 훈련(드릴) 맨 아래 카드가 끝까지 내렸을 때 바 위에 온전히 보여야 한다.
        drills()
        for _ in 0..<6 { app.swipeUp() }
        sleep(1); snap("05g2-explore-bottom")
        let lastCard = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "링크장 찾기")).firstMatch
        let barTop = app.buttons["tab-훈련"].frame.minY - 20   // 바 위 여백(6) + 홈 원이 솟은 높이(14)
        XCTAssertTrue(lastCard.exists, "드릴 맨 아래 카드가 없다")
        XCTAssertLessThanOrEqual(lastCard.frame.maxY, barTop + 1, "맨 아래 카드가 하단 바에 가려짐: 카드 끝 \(lastCard.frame.maxY) > 바 위 \(barTop)")
        if tapText("링크장 찾기") { sleep(4); snap("05h-rink-finder"); app.swipeUp(); snap("05i-rink-finder-list"); back() }
        drills()
        if tapText("기술 도감") { sleep(1); snap("04o-skill-guide"); back() }

        // 락커: 닫힌 문 → 문 열기 → 꾸미기 → 러너 → 연마 기록
        tab("락커"); sleep(2); snap("06-locker-closed")
        if tapButton("문 열기") { sleep(1); snap("06b-locker-open"); tapButton("문 닫기") }
        if tapText("꾸미기") { sleep(1); snap("06c-customize"); tapButton("완료") }
        app.swipeUp()
        tab("락커")
        // 바로 가기에서 못 찾으면 문을 열고 스케이트 → A세트 길로 들어간다.
        var inRunners = tapText("러너(날)")
        if !inRunners, tapButton("문 열기"), tapText("스케이트 1켤레") { snap("06d-skate-detail"); inRunners = true }
        if inRunners {
            snap("07-runners")
            // 스케이트 목록 → (신발 행) → 스케이트 상세 → A세트 행 → 러너 상세(제목 '러너'). 두 번까지 누른다.
            for _ in 0..<3 where !app.navigationBars["러너"].exists {
                if !tapText("A세트") { break }
                sleep(1)
            }
            if app.navigationBars["러너"].exists {
                snap("07b-runner-detail")
                // Form은 화면 밖 줄을 늦게 만든다. 버튼이 생길 때까지 내린다.
                let add = app.buttons["연마 기록 추가"]
                for _ in 0..<8 where !(add.exists && add.isHittable) { app.swipeUp() }
                snap("07c-runner-detail-bottom")
                if add.exists && add.isHittable {
                    add.tap(); sleep(1); snap("07d-sharpening-editor"); app.swipeUp(); snap("07e-sharpening-editor-mid"); tapButton("닫기")
                } else {
                    XCTContext.runActivity(named: "못 찾음: 연마 기록 추가") { _ in }; snap("miss-연마 기록 추가")
                }
            } else {
                XCTContext.runActivity(named: "못 찾음: 러너 상세") { _ in }; snap("miss-러너 상세")
            }
        }
    }

    /// App Store 앱 미리보기 영상용 동선(ui-screens.yml의 record로 녹화한다). 화면마다 잠깐 멈춰 보여 준다.
    /// 확인은 탭이 열리는지만 본다 — 영상이 목적이라 내용은 다른 시험이 검증한다.
    func test_app_preview() {
        XCTAssertTrue(app.buttons["tab-홈"].waitForExistence(timeout: 15), "홈 탭이 보여야 한다")
        sleep(3)
        app.swipeUp(velocity: .slow); sleep(2)
        app.swipeDown(velocity: .slow); sleep(1)
        tab("기록"); sleep(3)
        tab("훈련"); branch("경기"); sleep(3)
        // 성장은 한 번만 밀어 샷 차트까지만 보인다. 리포트를 찾아 내려가면 영상 절반이 스크롤이 됐다.
        tab("성장"); sleep(2)
        app.swipeUp(velocity: .slow); sleep(3)
        tab("락커"); sleep(2)
        if tapButton("문 열기") { sleep(5) }
        tab("홈"); sleep(2)
    }

    // MARK: - 도우미

    /// 훈련 탭의 갈래(연습·경기·드릴)를 고른다.
    private func branch(_ name: String) {
        // 숨은 탭에도 같은 갈래 버튼이 있다. 보이는(누를 수 있는) 것만 누른다.
        let all = app.segmentedControls.buttons.matching(NSPredicate(format: "label == %@", name))
        _ = all.firstMatch.waitForExistence(timeout: 3)
        for i in 0..<min(all.count, 10) {
            let seg = all.element(boundBy: i)
            if seg.exists && seg.isHittable { seg.tap(); sleep(1); return }
        }
        XCTFail("훈련 갈래 \(name)이 없다")
    }

    /// 훈련 탭 → 드릴 갈래, 맨 위로.
    private func drills() {
        tab("훈련"); for _ in 0..<3 { app.swipeDown() }; branch("드릴")
    }

    /// 훈련 탭 드릴 갈래 → 하키 아카데미의 '규칙·전술'을 연다.
    private func openRules() {
        drills()
        if !tapText("규칙·전술") { XCTFail("규칙·전술 타일이 없다") }
        sleep(1)
    }

    /// 접힌 기록 편집기의 '더 적기'. Form은 화면 밖 줄을 늦게 만들어서 생길 때까지 내린다.
    @discardableResult
    private func tapMore() -> Bool {
        let b = app.buttons["더 적기"]
        for _ in 0..<8 where !(b.exists && b.isHittable) { app.swipeUp() }
        guard b.exists && b.isHittable else { snap("miss-더 적기"); return false }
        b.tap(); sleep(1); return true
    }

    /// 화면을 조금만 위로 민다.
    private func nudgeUp() {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func snap(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// 상단 (+) '새 기록' 메뉴에서 고른다.
    @discardableResult
    private func newRecord(_ label: String) -> Bool {
        // 숨은 탭에도 같은 이름의 버튼이 있다. 보이는(누를 수 있는) 것만 누른다.
        // 앞 단계에서 '무엇을 기록할까요?' 메뉴가 열린 채 남으면 (+)가 가려져 못 누른다. 그때는 바로 고른다.
        if !app.staticTexts["무엇을 기록할까요?"].exists {
            guard tapVisible("새 기록") else { snap("miss-새 기록"); return false }
            sleep(1)
        }
        guard tapVisible(label) else { snap("miss-\(label)"); return false }
        sleep(1); return true
    }

    @discardableResult
    private func tapVisible(_ label: String) -> Bool {
        let all = app.buttons.matching(NSPredicate(format: "label == %@ OR identifier == %@", label, label))
        _ = all.firstMatch.waitForExistence(timeout: 3)
        for i in 0..<min(all.count, 10) {
            let b = all.element(boundBy: i)
            if b.exists && b.isHittable { b.tap(); return true }
        }
        return false
    }

    private func tab(_ name: String) {
        // 직접 그린 하단 바(식별자 tab-이름). 한 번 더 누르면 그 탭 첫 화면으로 돌아간다.
        let custom = app.buttons["tab-\(name)"]
        if custom.waitForExistence(timeout: 5) { custom.tap(); usleep(300_000); custom.tap(); sleep(1); return }
        let b = app.tabBars.buttons[name]
        if b.waitForExistence(timeout: 3) { b.tap() } else { XCTFail("탭 \(name)이 없다") }
    }

    /// 숨은 탭 스택의 제목 줄 버튼이 먼저 잡힐 수 있다. 보이는 제목 줄의 첫 버튼(뒤로)을 누른다.
    /// 오른쪽 위 알림 종(inbox-bell)은 뒤로가 아니다 — 빌드 136 전체 시험에서 종이 먼저 잡혀 알림함이 화면을 덮었다.
    private func back() {
        let named = app.navigationBars.buttons.matching(identifier: "BackButton")
        for i in 0..<min(named.count, 6) {
            let b = named.element(boundBy: i)
            if b.exists && b.isHittable { b.tap(); sleep(1); return }
        }
        let all = app.navigationBars.buttons
        for i in 0..<min(all.count, 12) {
            let b = all.element(boundBy: i)
            if b.identifier == "inbox-bell" { continue }
            if b.exists && b.isHittable { b.tap(); sleep(1); return }
        }
    }

    @discardableResult
    private func tapButton(_ label: String) -> Bool {
        let b = app.buttons[label]
        guard b.waitForExistence(timeout: 3) else { return false }
        b.tap()
        return true
    }

    /// 글자가 들어간 버튼·셀·글을 찾아 누른다. 안 보이면 조금씩 내려서 찾는다(한 번에 많이 내리면 지나친다).
    @discardableResult
    private func tapText(_ text: String) -> Bool {
        let pred = NSPredicate(format: "label CONTAINS %@", text)
        // 하단 바(있으면 그 윗선, 시트 안이면 화면 92%) 아래는 누르지 않는다. 바 뒤를 누르면 바의 탭이 대신 눌린다.
        let bar = app.buttons["tab-홈"]
        // tab-홈 버튼의 프레임은 바 윗선 바로 아래에서 시작한다(솟은 원은 offset이라 프레임 밖).
        let limit = bar.exists && bar.isHittable ? bar.frame.minY - 4 : app.frame.height * 0.92
        for _ in 0..<14 {
            for q in [app.buttons, app.cells, app.staticTexts] {
                // 숨은 탭(투명 스택)에도 같은 글자가 있을 수 있어 firstMatch만 보지 않고 보이는 것을 찾는다.
                let all = q.matching(pred)
                for i in 0..<min(all.count, 8) {
                    let el = all.element(boundBy: i)
                    if el.exists && el.isHittable && el.frame.midY < limit && el.frame.minY > 40 { el.tap(); return true }
                }
            }
            nudgeUp()
        }
        XCTContext.runActivity(named: "못 찾음: \(text)") { _ in }
        snap("miss-\(text)")   // 왜 못 찾았는지 화면으로 남긴다.
        return false
    }
}
