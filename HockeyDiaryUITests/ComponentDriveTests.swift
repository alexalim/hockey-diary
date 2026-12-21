import XCTest

// 테스트 계층: E2E — 실제 앱을 시뮬레이터에서 빈 저장소(-inMemoryStore, 예시 데이터 없음)로 띄우고
// 컴포넌트 하나씩 사용자처럼 구동한다: 적고 → 저장하고 → 다른 화면에서 보이는지 → 지우면 사라지는지.
// 화면을 찍는 ScreenTourTests와 달리 결과를 단언한다. 네트워크·건강 앱처럼 시뮬레이터 밖에 기대는 것은 다루지 않는다.
final class ComponentDriveTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-inMemoryStore", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-skipSplash", "-skipOnboarding"]
        addUIInterruptionMonitor(withDescription: "권한") { alert in
            for label in ["Don’t Allow", "Don't Allow", "허용 안 함", "OK", "확인"] where alert.buttons[label].exists {
                alert.buttons[label].tap(); return true
            }
            return false
        }
        app.launch()
        XCTAssertTrue(app.buttons["tab-홈"].waitForExistence(timeout: 15), "홈 탭이 보여야 한다")
    }

    // MARK: 수업 기록: 저장 → 기록 탭에 보임 → 상세 → 지우면 사라짐

    func test_lesson_save_show_delete() {
        let memo = "크로스오버 바깥 발 체중"
        XCTAssertTrue(newRecord("수업 기록"))
        guard let field = formField("오늘의 배움 한 줄") else { XCTFail("오늘의 배움 칸이 없다"); return }
        field.tap(); field.typeText(memo)
        // 돌아보기: 잘한 것 하나(빠른 기록에서도 보인다)
        let well = "멈출 때 무릎을 굽혔다"
        // 앞 칸 키보드(와 '키보드 닫기' 줄)가 이 칸을 가리면 초점이 안 옮겨진다. 닫고 쓰는 도우미로.
        typeInto("오늘 잘한 것 하나", well)
        XCTAssertTrue(tapButton("저장"), "저장 버튼이 없다")
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5), "저장 완료 화면이 안 나왔다")
        tapButton("닫기")

        tab("기록")
        XCTAssertNotNil(find("수업"), "기록 탭 오늘 칸에 수업 기록이 없다")
        XCTAssertTrue(tapText("수업"), "수업 기록을 못 눌렀다")
        XCTAssertNotNil(find(memo), "상세에 적은 메모가 없다")
        XCTAssertNotNil(find(well, swipes: 2), "상세에 잘한 것이 없다")
        // 시뮬레이터는 건강 앱 연결 전이다. 그때도 건강 앱 안내와 연결 버튼이 보여야 한다(심사 2.5.1).
        XCTAssertNotNil(find("Apple Health", swipes: 4), "연결 전 상세에 Apple 건강 안내가 없다")
        XCTAssertNotNil(find("Apple 건강 연결하기", swipes: 1), "상세에 건강 연결 버튼이 없다")
        snap("detail-health-connect")
        XCTAssertTrue(tapText("이 기록 지우기"), "지우기 버튼이 없다")
        let confirm = app.sheets.buttons["지우기"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "지우기 확인창이 없다"); confirm.tap()
        sleep(1)
        tab("기록")
        XCTAssertNil(find("수업", swipes: 2), "지운 뒤에도 수업 기록이 남아 있다")
        XCTAssertNotNil(find("이날은 비어 있어요"), "빈 안내가 다시 안 나온다")
    }

    // MARK: 하루 일기: 저장 → 기록 탭에 본문 보임

    func test_journal_save_shows_in_diary() {
        let body = "첫 자유 연습 다녀옴"
        XCTAssertTrue(newRecord("하루 일기"))
        guard let field = formField("오늘 하루 어땠어요?") else { XCTFail("일기 칸이 없다"); return }
        field.tap(); field.typeText(body)
        XCTAssertTrue(tapButton("저장"))
        sleep(1)
        tab("기록")
        XCTAssertNotNil(find(body), "기록 탭에 일기 본문이 없다")
    }

    // MARK: 저장이 실패하면 닫지 않고 알린다(예전엔 실패해도 닫혀서 저장된 줄 알았다)
    // 테스트 계층: E2E — -failSaves 로 저장 실패를 주입하고, 편집 화면이 남아 '저장하지 못했어요'를 띄우는지 본다.

    func test_save_failure_is_reported() {
        relaunch(with: "-failSaves")
        XCTAssertTrue(newRecord("하루 일기"))
        guard let field = formField("오늘 하루 어땠어요?") else { XCTFail("일기 칸이 없다"); return }
        field.tap(); field.typeText("저장 실패 시험")
        XCTAssertTrue(tapButton("저장"))
        XCTAssertTrue(app.alerts["저장하지 못했어요"].waitForExistence(timeout: 3), "저장이 실패했는데 알리지 않는다")
        snap("save-failed-alert")
        app.alerts.buttons["확인"].tap(); sleep(1)
        // 글을 적은 칸은 빈칸 안내 문구로 못 찾는다. 편집 화면 제목과 적은 글이 남았는지 본다.
        XCTAssertTrue(app.navigationBars["하루 일기"].exists, "저장 실패 뒤 편집 화면이 닫혔다")
        XCTAssertNotNil(find("저장 실패 시험", swipes: 2), "저장 실패 뒤 적은 내용이 사라졌다")
    }

    // MARK: 자유 연습·미니게임·정규게임: 빈 채로도 저장되고 기록 탭에 종류가 남는다

    func test_practice_and_games_save() {
        for label in ["자유 연습", "미니게임 리뷰", "정규게임 리뷰"] {
            tab("홈")
            XCTAssertTrue(newRecord(label), "\(label) 편집기가 안 열렸다")
            XCTAssertTrue(tapButton("저장"), "\(label) 저장 버튼이 없다")
            XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5), "\(label) 저장 완료 화면이 안 나왔다")
            tapButton("닫기")
        }
        tab("기록")
        for title in ["자유 연습", "미니게임", "정규게임"] {
            XCTAssertNotNil(find(title), "기록 탭에 \(title)이 없다")
        }
    }

    // MARK: 저장 전에 묻기: 지난번 링크장으로 짐작한 장소를 빠른 기록에서 저장할 때 맞는지 묻는다
    // 테스트 계층: E2E — 첫 기록에 링크장을 적고, 두 번째 빠른 기록을 저장하면 '어디서 탔어요?'가 뜨고 고르면 저장된다.

    func test_save_asks_usual_rink_before_saving() {
        XCTAssertTrue(newRecord("자유 연습"))
        XCTAssertTrue(tapButton("더 적기"), "빠른 기록에 '더 적기'가 없다"); sleep(1)
        XCTAssertTrue(tapText("실내 링크"), "빙판 고르기에 실내 링크가 없다")
        guard let rink = formField("링크장 이름") else { XCTFail("링크장 이름 칸이 없다"); return }
        rink.tap(); rink.typeText("목동")
        let mokdong = app.buttons.matching(NSPredicate(format: "label CONTAINS '목동아이스링크'")).firstMatch
        XCTAssertTrue(mokdong.waitForExistence(timeout: 3), "목동아이스링크 제안이 없다"); mokdong.tap(); sleep(1)
        XCTAssertTrue(tapButton("저장"))
        // 펼쳐서 직접 고른 장소는 묻지 않는다.
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5), "첫 기록이 묻지 않고 저장돼야 한다")
        tapButton("닫기")

        tab("홈")
        XCTAssertTrue(newRecord("자유 연습"))
        XCTAssertTrue(tapButton("저장"))
        let ask = app.alerts["어디서 탔어요?"]
        XCTAssertTrue(ask.waitForExistence(timeout: 3), "지난 장소로 짐작해 채웠는데 저장 전에 묻지 않는다")
        snap("save-ask-rink")
        // 저장된 이름은 제안을 눌렀는지에 따라 '목동' 또는 '목동아이스링크'다. 그 장소로 고르는 버튼을 찾는다.
        let pick = ask.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", "목동", "에서 탔어요")).firstMatch
        XCTAssertTrue(ask.buttons["다른 장소 직접 적기"].exists, "직접 적기로 돌아갈 길이 없다")
        XCTAssertTrue(ask.buttons["장소는 안 적을게요"].exists, "장소를 비우고 넘어갈 길이 없다")
        XCTAssertTrue(pick.exists, "자주 간 링크장 버튼이 없다"); pick.tap()
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5), "고른 뒤 저장되지 않았다")
    }

    // MARK: 같은 시간 기록 두 개: 저장할 때 묻고, 그래도 저장하면 기록 탭에서 비교해 하나를 남긴다
    // 테스트 계층: E2E — 수업을 두 번 저장 → 묻는 창 → 기록 탭 안내 → 비교 → 하나 남기기.

    func test_duplicate_record_compare_and_keep_one() {
        XCTAssertTrue(newRecord("수업 기록"))
        typeInto("오늘의 배움 한 줄", "남길 메모")
        XCTAssertTrue(tapButton("저장"))
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5)); tapButton("닫기")
        XCTAssertTrue(newRecord("수업 기록"))
        typeInto("오늘의 배움 한 줄", "지울 메모")
        XCTAssertTrue(tapButton("저장"))
        let ask = app.alerts["이 시간에 남긴 기록이 이미 있어요"]
        XCTAssertTrue(ask.waitForExistence(timeout: 5), "같은 시간에 또 저장하는데 묻지 않는다")
        ask.buttons["그래도 저장"].tap()
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 8)); tapButton("닫기")

        tab("기록")
        XCTAssertTrue(tapText("비교하고 하나 남기기"), "기록 탭에 중복 안내가 없다")
        let kept = app.staticTexts["남길 메모"].firstMatch
        XCTAssertTrue(kept.waitForExistence(timeout: 5), "비교 화면에 메모가 없다")
        snap("duplicate-compare")
        // 메모가 있는 쪽은 먼저 저장한 위쪽 기록이다.
        let keep = app.buttons["keep-first"]
        for _ in 0..<4 where !keep.isHittable { app.swipeUp() }
        keep.tap()
        let confirm = app.alerts.buttons["하나 지우기"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "지우기 전에 묻지 않는다"); confirm.tap()
        sleep(2)
        XCTAssertNil(find("비교하고 하나 남기기", swipes: 2), "하나를 남겼는데 안내가 그대로다")
        tab("기록")
        XCTAssertTrue(tapText("수업"), "남긴 기록이 없다")
        XCTAssertNotNil(find("남길 메모"), "남기려던 기록이 지워졌다")
        XCTAssertFalse(app.staticTexts["지울 메모"].exists, "지우려던 기록이 남았다")
    }

    // MARK: 장비 정리: 기록 상세에서 '날 물기 닦기'를 체크하면 남고, 다시 열어도 체크돼 있다
    // 테스트 계층: E2E — 기록을 저장하고 상세에서 체크 → 뒤로 갔다 다시 열어 저장됐는지 본다.

    func test_gear_care_check_persists() {
        XCTAssertTrue(newRecord("자유 연습"))
        XCTAssertTrue(tapButton("저장"))
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5))
        tapButton("닫기")
        tab("기록")
        XCTAssertTrue(tapText("자유 연습"), "기록 탭에 자유 연습이 없다")
        guard let check = find("날 물기 닦기 체크", swipes: 8) else { XCTFail("상세에 장비 정리 체크가 없다"); return }
        check.tap(); sleep(1)
        XCTAssertNotNil(find("날 물기 닦기 했어요", swipes: 0), "눌렀는데 체크가 안 된다")
        snap("gear-care-checked")
        back()
        tab("기록")
        XCTAssertTrue(tapText("자유 연습"))
        XCTAssertNotNil(find("날 물기 닦기 했어요", swipes: 8), "다시 열었더니 체크가 사라졌다")
        XCTAssertNotNil(find("최근 1번 중 1번", swipes: 1), "최근 횟수가 안 보인다")
    }

    // MARK: 슛 개수: 훈련 탭에서 오늘 쏜 슛을 종류별로 적으면 이번 주 합계에 잡힌다
    // 테스트 계층: E2E — 리스트 샷 20개를 적고 저장 → 카드에 '이번 주 20개'.

    func test_shot_practice_counts_show_on_card() {
        tab("훈련"); branch("드릴")
        guard let open = find("오늘 쏜 슛 적기", swipes: 8) else { XCTFail("슛 개수 카드가 없다"); return }
        open.tap(); sleep(1)
        let inc = app.steppers.matching(NSPredicate(format: "label BEGINSWITH '리스트 샷'")).firstMatch.buttons.element(boundBy: 1)
        XCTAssertTrue(inc.waitForExistence(timeout: 3), "리스트 샷 개수 칸이 없다")
        for n in [10, 20] {
            inc.tap()
            let shown = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "\(n)개")).firstMatch
            XCTAssertTrue(shown.waitForExistence(timeout: 3), "리스트 샷이 \(n)개가 안 됐다")
        }
        snap("shot-practice-log")
        XCTAssertTrue(tapButton("저장"))
        sleep(1)
        XCTAssertNotNil(find("이번 주 20개", swipes: 8), "저장했는데 이번 주 합계에 안 잡혔다")
        XCTAssertNotNil(find("리스트 샷 20", swipes: 1), "종류별 개수가 안 보인다")
    }

    // MARK: 잴 수 있는 목표: 훈련 탭에서 정하고, 기록에서 체크하면 진척이 오른다
    // 테스트 계층: E2E — '엣지 연습 10분' 3주 9번을 정하고 → 자유 연습 기록에서 목표 체크 → 카드가 '9번 중 1번'.

    func test_goal_plan_counts_checked_record() {
        tab("훈련"); branch("드릴")
        XCTAssertTrue(tapText("목표 정하기"), "훈련 탭에 목표 정하기가 없다")
        XCTAssertTrue(tapButton("엣지 연습 10분"), "목표 예시 버튼이 없다")
        XCTAssertTrue(tapButton("정하기"))
        sleep(1)
        XCTAssertNotNil(find("9번 중 0번", swipes: 2), "목표를 정했는데 카드에 진척이 없다")
        snap("goal-created")

        tab("홈")
        XCTAssertTrue(newRecord("자유 연습"))
        let toggle = app.switches["goal-check"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 3), "진행 중인 목표가 있는데 기록에 목표 체크가 없다")
        // 줄 가운데(글자)를 누르면 스위치가 안 켜진다. 오른쪽 끝 스위치를 누르고 켜졌는지 본다.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1", "목표 체크 스위치가 안 켜졌다")
        XCTAssertTrue(tapButton("저장"))
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5))
        tapButton("닫기")

        tab("훈련"); branch("드릴")
        XCTAssertNotNil(find("9번 중 1번", swipes: 2), "목표를 체크한 기록이 진척에 안 잡혔다")
        snap("goal-progress")
    }

    // MARK: 시간 재기: 성장 탭에서 8자 크로스오버 시간을 적으면 최고·최근이 보인다
    // 테스트 계층: E2E — 기록 하나를 남겨(빈 성장 탭은 예시 카드뿐) → 시간 재기에 12.4초 직접 입력 → 카드에 '최고 12.4초'.

    func test_time_trial_manual_entry_shows_best() {
        XCTAssertTrue(newRecord("자유 연습"))
        XCTAssertTrue(tapButton("저장"))
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5))
        tapButton("닫기")
        tab("성장")
        guard let measure = find("8자 크로스오버 재기", swipes: 12) else { XCTFail("성장 탭에 시간 재기가 없다"); return }
        measure.tap(); sleep(1)
        guard let field = formField("잰 시간(초), 예: 12.4") else { XCTFail("직접 적기 칸이 없다"); return }
        field.tap(); field.typeText("12.4")
        XCTAssertTrue(tapButton("저장"))
        sleep(1)
        XCTAssertNotNil(find("최고 12.4초", swipes: 4), "잰 시간이 카드에 안 보인다")
        snap("time-trial-best")
    }

    // MARK: 알림함: 오른쪽 위 종에 새 알림 수 → 열면 기록 안 한 가민 운동 → 누르면 시간 채운 기록 화면, 숫자는 사라진다
    // 테스트 계층: E2E — -demoUnloggedWorkout(어제 저녁 가민 하키 80분)으로.

    func test_inbox_bell_shows_unlogged_workout() {
        relaunch(with: "-demoUnloggedWorkout")
        let bell = app.buttons["inbox-bell"].firstMatch
        XCTAssertTrue(bell.waitForExistence(timeout: 5), "오른쪽 위에 알림 종이 없다")
        let counted = NSPredicate(format: "label CONTAINS %@", "새 알림")
        expectation(for: counted, evaluatedWith: bell)
        waitForExpectations(timeout: 10)
        snap("inbox-bell-badge")
        bell.tap()
        XCTAssertTrue(app.navigationBars["알림"].waitForExistence(timeout: 5), "알림 목록이 안 열린다")
        guard let item = find("기록할까요?", swipes: 1) else { XCTFail("알림 목록에 기록 안 한 운동이 없다"); return }
        snap("inbox-list")
        item.tap()
        XCTAssertTrue(app.buttons["저장"].waitForExistence(timeout: 5), "알림을 눌렀는데 기록 화면이 안 열린다")
        tapButton("닫기"); sleep(1)
        XCTAssertFalse(app.buttons["inbox-bell"].firstMatch.label.contains("새 알림"), "열어 본 뒤에도 새 알림 수가 남아 있다")
    }

    // 테스트 계층: E2E — 평소 타는 날 기록 알림(일정 없음)을 누르면 홈으로만 가서 무시된 듯했다(빌드 152 제보).
    // 누르면 그날 기록 화면이 바로 열려야 한다.
    func test_inbox_usual_reminder_opens_record() {
        relaunch(with: "-demoUsualReminder")
        let bell = app.buttons["inbox-bell"].firstMatch
        XCTAssertTrue(bell.waitForExistence(timeout: 5))
        expectation(for: NSPredicate(format: "label CONTAINS %@", "새 알림"), evaluatedWith: bell)
        waitForExpectations(timeout: 10)
        snap("inbox-bell-badge-usual")
        bell.tap()
        guard let item = find("오늘 하키 했어요?", swipes: 1) else { XCTFail("알림 목록에 기록 알림이 없다"); return }
        item.tap()
        XCTAssertTrue(app.buttons["저장"].waitForExistence(timeout: 5), "기록 알림을 눌렀는데 기록 화면이 안 열린다")
        XCTAssertFalse(app.navigationBars["알림"].exists, "알림함이 그대로 남아 있다")
        snap("inbox-usual-to-record")
    }

    // 테스트 계층: E2E — 알림함을 열기만 해서는 읽음이 아니다. 눌러 본 알림만 읽음이 되고, 안 누른 건 종 숫자에 남는다.
    func test_inbox_read_only_when_tapped() {
        relaunch(with: "-demoUnloggedWorkout")
        let bell = app.buttons["inbox-bell"].firstMatch
        XCTAssertTrue(bell.waitForExistence(timeout: 5))
        expectation(for: NSPredicate(format: "label CONTAINS %@", "새 알림"), evaluatedWith: bell)
        waitForExpectations(timeout: 10)
        bell.tap()
        XCTAssertTrue(app.navigationBars["알림"].waitForExistence(timeout: 5))
        XCTAssertNotNil(find("안 읽음", swipes: 0), "안 누른 알림에 '안 읽음' 표시가 없다")
        snap("inbox-unread")
        XCTAssertTrue(tapButton("닫기")); sleep(1)
        XCTAssertTrue(bell.label.contains("새 알림"), "열기만 했는데 읽음이 되어 종 숫자가 사라졌다")
        bell.tap()
        guard let item = find("기록할까요?", swipes: 1) else { XCTFail("알림 목록에 운동이 없다"); return }
        item.tap()
        XCTAssertTrue(app.buttons["저장"].waitForExistence(timeout: 5))
        XCTAssertTrue(tapButton("닫기")); sleep(1)
        XCTAssertFalse(bell.label.contains("새 알림"), "눌러 본 알림인데 종 숫자가 남아 있다")
    }

    // 테스트 계층: E2E — 알림함에서 이미 기록한 운동을 누르면 아무 반응이 없었다(빌드 139 사용자 제보).
    // 기록한 운동은 '기록' 탭으로 데려가 남긴 기록을 보게 한다. 누름이 조용히 버려지면 안 된다.
    func test_inbox_logged_workout_still_responds() {
        relaunch(with: "-demoUnloggedWorkout")
        let bell = app.buttons["inbox-bell"].firstMatch
        XCTAssertTrue(bell.waitForExistence(timeout: 5))
        bell.tap()
        guard let item = find("기록할까요?", swipes: 1) else { XCTFail("알림 목록에 기록 안 한 운동이 없다"); return }
        item.tap()
        XCTAssertTrue(app.buttons["저장"].waitForExistence(timeout: 5), "알림을 눌렀는데 기록 화면이 안 열린다")
        XCTAssertTrue(tapButton("저장"))
        // 짐작해 채운 칸은 저장 전에 묻는다(SaveAsk). 고르고 넘어간 뒤 완료 화면을 닫는다.
        for _ in 0..<4 {
            let ask = app.alerts.firstMatch
            guard ask.waitForExistence(timeout: 2) else { break }
            ask.buttons.firstMatch.tap(); sleep(1)
        }
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5), "저장 완료 화면이 안 나왔다")
        tapButton("닫기"); sleep(1)
        bell.tap()
        guard let again = find("기록할까요?", swipes: 1) else { XCTFail("기록한 뒤 알림함에서 운동 줄이 사라졌다"); return }
        XCTAssertNotNil(find("기록했어요", swipes: 0), "기록한 운동인데 '기록했어요' 표시가 없다")
        snap("inbox-logged")
        again.tap()
        // 탭 화면은 숨은 채로도 살아 있어(겹쳐 둔 스택) '있다'만 보면 언제나 참이다. 실제로 보이는지(hittable)를 본다.
        let header = app.staticTexts["달력, 일기, 컨디션을 한눈에."].firstMatch
        expectation(for: NSPredicate(format: "exists == true AND hittable == true"), evaluatedWith: header)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(app.navigationBars["알림"].exists, "기록한 운동을 눌렀는데 알림함이 그대로다(아무 반응 없음)")
        // 오늘이 아니라 운동한 날(어제)이 골라져 있어야 '이날의 기록'에 그 운동이 바로 보인다.
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        // 시험 쪽 지역 설정은 앱(ko_KR)과 다를 수 있어 날짜 글은 직접 만든다. 앱 라벨은 "12월 3일, 하키 1개".
        let c = Calendar.current.dateComponents([.month, .day], from: yesterday)
        let dayCell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(c.month!)월 \(c.day!)일,")).firstMatch
        XCTAssertTrue(dayCell.waitForExistence(timeout: 3), "달력에 어제 칸이 없다")
        XCTAssertTrue(dayCell.isSelected, "기록한 운동을 눌렀는데 운동한 날이 아니라 다른 날이 골라져 있다")
        snap("inbox-logged-to-record")
    }

    // MARK: 드릴: 고르기 → 세기 → 끝내고 저장 → 최근 드릴에 남음

    func test_drill_run_is_logged() {
        tab("훈련"); branch("드릴")
        XCTAssertTrue(tapText("드릴 고르기"))
        XCTAssertTrue(tapText("라인 스톱"), "드릴 목록에 라인 스톱이 없다")
        let plus = app.buttons["횟수 하나 더하기"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 5), "횟수 하나 더하기(+1) 버튼이 없다")
        for _ in 0..<3 { plus.tap() }
        XCTAssertTrue(tapText("끝내고 저장"), "끝내고 저장 버튼이 없다")
        XCTAssertTrue(app.staticTexts["오늘 훈련 끝!"].waitForExistence(timeout: 5), "훈련 끝 화면이 안 나왔다")
        XCTAssertNotNil(find("라인 스톱 3번", swipes: 0), "저장한 드릴 수가 다르다")
        tapButton("닫기")
        tab("훈련"); branch("드릴")
        XCTAssertNotNil(find("라인 스톱"), "최근 드릴에 라인 스톱이 없다")
        XCTAssertNil(find("아직 드릴 기록이 없어요", swipes: 1), "드릴을 저장했는데 빈 안내가 남아 있다")
    }

    // MARK: 드릴: 세다가 그만하기 → 센 만큼 최근 드릴에 남음

    func test_drill_stop_keeps_count() {
        // 테스트 계층: E2E — 드릴 도중 '그만하기'를 눌러도 지금까지 센 횟수가 기록으로 남는다(예전엔 그냥 닫혀 사라졌다).
        tab("훈련"); branch("드릴")
        XCTAssertTrue(tapText("드릴 고르기"))
        XCTAssertTrue(tapText("라인 스톱"), "드릴 목록에 라인 스톱이 없다")
        let plus = app.buttons["횟수 하나 더하기"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 5), "횟수 하나 더하기(+1) 버튼이 없다")
        for _ in 0..<2 { plus.tap() }
        XCTAssertTrue(tapButton("그만하기"), "그만하기 버튼이 없다")
        sleep(1)
        XCTAssertNil(find("아직 드릴 기록이 없어요", swipes: 1), "그만하기로 닫았더니 센 횟수가 남지 않았다")
        XCTAssertNotNil(find("라인 스톱"), "최근 드릴에 라인 스톱이 없다")
    }

    // MARK: 하키 수업 날 기본 루틴: 쉬는 시간은 타이머만, 연습 기록에는 안 남는다

    func test_class_day_routine_break_is_not_recorded() {
        // 테스트 계층: E2E — 기본 루틴 맨 앞이 '하키 수업 날'이고, 쉬는 시간 타이머를 돌린 뒤 그만해도 드릴 기록이 생기지 않는다.
        tab("훈련"); branch("드릴")
        XCTAssertNotNil(find("드릴 4개 · 쉬는 시간 2번 · 약 80분", swipes: 1), "수업 날 루틴 줄(드릴·쉬는 시간 수)이 없다")
        snap("classday-1-my-routines")
        XCTAssertTrue(tapButton("하키 수업 날 (80분) 시작"), "하키 수업 날 루틴 시작 버튼이 없다")
        XCTAssertTrue(app.staticTexts["수업 전 스트레칭"].waitForExistence(timeout: 5), "첫 단계가 스트레칭이 아니다")
        XCTAssertTrue(tapButton("건너뛰기")); sleep(1)
        XCTAssertTrue(app.staticTexts["스케이팅 수업"].waitForExistence(timeout: 3), "둘째 단계가 스케이팅 수업이 아니다")
        XCTAssertTrue(tapButton("건너뛰기")); sleep(1)
        XCTAssertTrue(app.staticTexts["잠깐 쉬어요"].waitForExistence(timeout: 3), "셋째 단계가 쉬는 시간 카드가 아니다")
        XCTAssertTrue(tapButton("시작"), "쉬는 시간 타이머 시작 버튼이 없다")
        sleep(17) // 15초 넘게 돌아야 1분으로 기록되는 규칙 — 쉬는 시간은 그래도 안 남아야 한다.
        snap("classday-2-break-timer")
        XCTAssertTrue(tapButton("그만하기"), "그만하기 버튼이 없다")
        sleep(1)
        // 드릴 탭 카드(슛 연습 등)가 늘어 빈 기록 안내가 더 아래에 있다. 끝까지 내려 찾는다(빌드 136 전체 시험에서 탭 막대 밑에 가려 실패).
        XCTAssertNotNil(find("아직 드릴 기록이 없어요"), "쉬는 시간이 연습 기록으로 남았다")
    }

    // MARK: 팀 탭 → 만들기 화면이 바로 보인다 / 뭐할까 탭 → 드릴 카드의 '지금 시작'이 러너를 띄운다

    func test_team_tab_and_whatNow_drill() {
        openTeam()
        XCTAssertTrue(app.staticTexts["우리 팀 만들기"].waitForExistence(timeout: 5), "팀 탭에 만들기 화면이 없다")

        openWhatNow()
        XCTAssertNotNil(find("지금 할 것", swipes: 0), "뭐할까 첫 묶음 제목이 없다")
        // 빈 저장소: 몸 상태 카드가 먼저, 드릴 카드는 집에서 하는 첫 드릴이어야 한다.
        XCTAssertNotNil(find("오늘 몸 상태 남기기", swipes: 0), "몸 상태 카드가 없다")
        let start = app.buttons["whatnow-drill"].firstMatch
        // 버튼이 하단 바에 걸쳐 있으면 '누를 수 있음'으로 나오지만 누르면 탭이 대신 눌린다. 바 위로 올라올 때까지 내린다.
        func ready() -> Bool { start.exists && start.isHittable && start.frame.maxY <= barTop }
        for _ in 0..<8 where !ready() { nudgeUp() }
        XCTAssertTrue(ready(), "드릴 카드의 지금 시작 버튼이 없다")
        start.tap(); sleep(2)
        XCTAssertTrue(app.staticTexts["스틱핸들링 볼 (집)"].waitForExistence(timeout: 5), "드릴 러너가 추천 드릴로 안 열렸다")
        tapButton("그만하기"); sleep(1)
        if let confirm = [app.sheets.buttons["그만두기"].firstMatch, app.sheets.buttons["그만"].firstMatch].first(where: { $0.exists }) { confirm.tap() }
    }

    // MARK: 오늘 몸 상태: 누르면 선택되고 퀘스트가 1/3로 오른다

    func test_body_check_updates_quest() {
        let three = app.buttons["몸 상태 보통"].firstMatch
        XCTAssertTrue(three.waitForExistence(timeout: 5), "몸 상태 버튼이 없다")
        three.tap(); sleep(1)
        XCTAssertTrue(three.isSelected, "몸 상태가 선택 상태로 안 바뀐다")
        // 주간 퀘스트는 주마다 다섯 가지 중 셋이 돌아가며 나온다. 몸 상태 퀘스트가 있는 주에만 진행을 확인한다.
        if find("몸 상태 3일 체크하기") != nil {
            XCTAssertNotNil(find("1/3일"), "몸 상태 퀘스트가 1/3로 오르지 않았다")
        }
    }

    // 테스트 계층: E2E — 홈 '오늘 몸 상태' 카드의 이번 주 컨디션 한 줄이 컨디션 흐름과 같은 등급을 보이고, 누르면 그 화면으로 간다.
    func test_home_shows_condition_grade_and_opens_condition() {
        guard let line = find("이번 주 컨디션") else { XCTFail("홈에 이번 주 컨디션 줄이 없다"); return }
        let row = app.descendants(matching: .any)["home-condition-grade"].firstMatch
        XCTAssertTrue(row.exists, "이번 주 컨디션 줄에 식별자가 없다")
        XCTAssertTrue(row.label.contains("아직 몰라요") || line.label.contains("아직 몰라요") || find("아직 몰라요", swipes: 0) != nil,
                      "기록이 없는데 홈이 등급을 말했다: \(row.label)")
        snap("home-condition-grade")
        line.tap()
        let grade = app.descendants(matching: .any)["condition-grade"]
        XCTAssertTrue(grade.waitForExistence(timeout: 10), "이번 주 컨디션을 눌러도 컨디션 흐름이 안 열린다")
        XCTAssertTrue(grade.label.contains("아직 몰라요"), "홈과 컨디션 흐름의 등급이 다르다: \(grade.label)")
    }

    // MARK: 락커: 스케이트 등록 → 목록에 보임 → 락커 칸이 1켤레

    func test_skate_register() {
        tab("락커")
        // 락커 화면에서 끌면 문이 열리는 제스처로 먹힌다. 끌지 않고 문을 열어 안쪽 '스케이트' 칸을 바로 누른다.
        XCTAssertTrue(tapButton("문 열기"), "문 열기 버튼이 없다"); sleep(2)
        let zone = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "스케이트,")).firstMatch
        XCTAssertTrue(zone.waitForExistence(timeout: 5), "락커 안 스케이트 칸이 없다"); zone.tap()
        XCTAssertTrue(app.navigationBars["스케이트"].waitForExistence(timeout: 5), "스케이트 목록이 안 열렸다")
        XCTAssertTrue(tapButton("스케이트 추가"), "스케이트 추가 버튼이 없다")
        guard let brand = formField("브랜드 (예: Bauer)") else { XCTFail("브랜드 칸이 없다"); return }
        brand.tap(); brand.typeText("Bauer")
        if let model = formField("모델명") { model.tap(); model.typeText("Vapor") }
        XCTAssertTrue(tapButton("저장"))
        sleep(1)
        XCTAssertNotNil(find("Bauer"), "스케이트 목록에 등록한 스케이트가 없다")
        snap("gear-sticker-skates")
        back()
        let one = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "스케이트 1켤레")).firstMatch
        XCTAssertTrue(one.waitForExistence(timeout: 5), "락커 안 스케이트 칸이 1켤레로 안 바뀐다")
        sleep(1); snap("locker-open-skate-filled")   // 빈 윤곽 대신 스케이트 그림이 올라와야 한다
    }

    // MARK: 락커: 스틱을 등록하면 오른쪽 세로 칸에 그림이 올라온다(빌드 123 피드백: 너무 작아 안 보였다 — 세로 그림 받는 중)
    // 테스트 계층: E2E — 스틱 등록 → 락커 칸이 '1개' → 캡처로 그림 확인.

    func test_stick_register_shows_standing_stick() {
        tab("락커")
        XCTAssertTrue(tapButton("문 열기"), "문 열기 버튼이 없다"); sleep(2)
        let zone = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "스틱 · 테이프")).firstMatch
        XCTAssertTrue(zone.waitForExistence(timeout: 5), "락커 안 스틱 칸이 없다"); zone.tap()
        XCTAssertTrue(tapButton("스틱 추가"), "스틱 추가 버튼이 없다")
        guard let brand = formField("브랜드") else { XCTFail("브랜드 칸이 없다"); return }
        brand.tap(); brand.typeText("CCM")
        XCTAssertTrue(tapButton("저장"))
        sleep(1)
        back()
        let one = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "스틱 · 테이프 1개")).firstMatch
        XCTAssertTrue(one.waitForExistence(timeout: 5), "락커 스틱 칸이 1개로 안 바뀐다")
        sleep(1); snap("locker-standing-stick")
    }

    // MARK: 락커: 칸마다 하나씩 등록해도 장비 그림이 칸 이름표를 덮지 않는다(빌드 129 피드백)
    // 테스트 계층: E2E — 장갑·스케이트·스틱을 하나씩 등록 → 락커 캡처로 이름표가 보이는지 본다.

    func test_locker_gear_art_keeps_labels_visible() {
        tab("락커")
        XCTAssertTrue(tapButton("문 열기"), "문 열기 버튼이 없다"); sleep(2)
        func add(zone label: String, button: String, brand: String) {
            let z = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
            XCTAssertTrue(z.waitForExistence(timeout: 5), "\(label) 칸이 없다"); z.tap()
            XCTAssertTrue(tapButton(button), "\(button) 버튼이 없다")
            guard let f = formField("브랜드") else { XCTFail("브랜드 칸이 없다"); return }
            f.tap(); f.typeText(brand)
            XCTAssertTrue(tapButton("저장")); sleep(1)
            back(); sleep(1)
        }
        add(zone: "장갑 · 넥가드", button: "장갑 추가", brand: "Bauer")
        // 장갑만 등록했으면 헬멧 칸은 비어 있어야 한다(같은 목록을 열지만 개수는 칸마다).
        XCTAssertTrue(app.buttons["헬멧, 아직 비어 있어요"].waitForExistence(timeout: 3), "장갑을 등록했는데 헬멧 칸 개수가 올라갔다")
        XCTAssertTrue(app.buttons["장갑 · 넥가드 1개"].exists, "장갑 칸이 1개로 안 바뀐다")
        // 헬멧 칸을 열면 헬멧 목록만(목 보호대·장갑이 같이 나오지 않는다).
        app.buttons["헬멧, 아직 비어 있어요"].tap()
        XCTAssertTrue(app.navigationBars["헬멧"].waitForExistence(timeout: 5), "헬멧 칸 목록 제목이 '헬멧'이 아니다")
        XCTAssertNotNil(find("헬멧 추가", swipes: 1), "헬멧 추가가 없다")
        XCTAssertNil(find("장갑 추가", swipes: 2), "헬멧 칸 목록에 장갑이 같이 나온다")
        XCTAssertNil(find("목 보호대 추가", swipes: 0), "헬멧 칸 목록에 목 보호대가 같이 나온다")
        snap("locker-helmet-list-only")
        back(); sleep(1)
        add(zone: "스틱 · 테이프", button: "스틱 추가", brand: "CCM")
        add(zone: "헬멧", button: "헬멧 추가", brand: "Bauer")
        XCTAssertTrue(app.buttons["헬멧 1개"].waitForExistence(timeout: 3), "헬멧 칸이 1개로 안 바뀐다")
        let skate = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "스케이트,")).firstMatch
        XCTAssertTrue(skate.waitForExistence(timeout: 5)); skate.tap()
        XCTAssertTrue(tapButton("스케이트 추가"))
        if let b = formField("브랜드 (예: Bauer)") { b.tap(); b.typeText("Bauer") }
        XCTAssertTrue(tapButton("저장")); sleep(1)
        back(); sleep(2)
        snap("locker-all-gear-labels")
    }

    // MARK: 팀: 만들기 → 팀원 추가 → 명단에 보임

    func test_team_create_and_member() {
        XCTAssertTrue(tapText("우리 팀"), "홈에 우리 팀 카드가 없다")
        guard let name = formField("팀 이름 (예: 목동 펭귄스)") else { XCTFail("팀 이름 칸이 없다"); return }
        name.tap(); name.typeText("테스트 펭귄스")
        XCTAssertTrue(tapButton("만들기"))
        // 제목은 '팀'으로 고정이고 팀 이름은 화면 안 이름표에 보인다.
        XCTAssertNotNil(find("테스트 펭귄스"), "팀 화면 이름표에 팀 이름이 없다")
        XCTAssertFalse(app.navigationBars["테스트 펭귄스"].exists, "팀 이름이 화면 제목으로 올라가 있다")
        XCTAssertTrue(tapText("팀원 추가"))
        guard let member = formField("이름 또는 별명") else { XCTFail("팀원 이름 칸이 없다"); return }
        member.tap(); member.typeText("김하키")
        XCTAssertTrue(tapButton("저장"))
        sleep(1)
        XCTAssertNotNil(find("김하키"), "명단에 추가한 팀원이 없다")
    }

    // MARK: 팀 일정으로 만든 기록을 기록 탭에서 지움 → 팀 탭이 빈 화면이 아니라 일정으로 돌아옴

    func test_deleting_event_record_elsewhere_does_not_blank_team_tab() {
        openTeam()
        guard let name = formField("팀 이름 (예: 목동 펭귄스)") else { XCTFail("팀 이름 칸이 없다"); return }
        name.tap(); name.typeText("테스트 펭귄스")
        XCTAssertTrue(tapButton("만들기"))
        XCTAssertTrue(tapText("일정 추가"), "일정 추가 버튼이 없다")
        XCTAssertTrue(tapButton("저장"), "일정 저장 버튼이 없다")
        sleep(1)
        // 줄 한가운데(제목 오른쪽 빈 자리)를 누른다. 글자만 눌리던 때는 여기서 화면이 안 열렸다.
        XCTAssertTrue(tapText("정규게임"), "만든 일정이 목록에 없다")
        XCTAssertTrue(app.navigationBars["일정"].waitForExistence(timeout: 5), "일정 화면이 안 열렸다")
        // 열었다 그냥 닫으면 기록이 생기지 않는다(예전엔 누르자마자 빈 기록이 저장됐다).
        XCTAssertTrue(tapText("이 일정으로 기록 만들기"), "기록 만들기 버튼이 없다")
        XCTAssertNotNil(find("팀 일정", swipes: 0), "일정 값으로 채운 쓰기 화면이 안 열렸다")
        XCTAssertTrue(tapButton("닫기")); sleep(1)
        XCTAssertNotNil(find("이 일정으로 기록 만들기"), "쓰지 않고 닫았는데 기록이 생겼다")
        // 이번엔 저장한다 → 일정과 이어진다.
        XCTAssertTrue(tapText("이 일정으로 기록 만들기"))
        XCTAssertTrue(tapButton("저장"), "저장 버튼이 없다")
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5), "저장 완료 화면이 안 나왔다")
        tapButton("닫기"); sleep(1)
        XCTAssertTrue(tapText("기록 보기"), "저장 뒤 일정에 기록 보기가 없다")
        snap("link-1-team-record-open")
        XCTAssertNotNil(find("이 기록 지우기"), "팀 탭에 기록 상세가 안 열렸다")

        // 팀 탭에 상세를 열어 둔 채로 기록 탭에서 같은 기록을 지운다.
        tab("기록")
        XCTAssertTrue(tapText("정규게임"), "기록 탭에 일정으로 만든 기록이 없다")
        XCTAssertTrue(tapText("이 기록 지우기"), "지우기 버튼이 없다")
        let confirm = app.sheets.buttons["지우기"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "지우기 확인창이 없다"); snap("link-2-delete-in-record-tab"); confirm.tap()
        sleep(2)
        snap("link-3-record-tab-after-delete")

        // 한 번만 누른다(두 번 누르면 탭이 처음 화면으로 돌아가 버려 증상이 가려진다).
        app.buttons["tab-홈"].tap(); sleep(2)
        snap("link-4-team-tab-after-delete")
        XCTAssertNotNil(find("이 일정으로 기록 만들기"), "팀 탭이 일정 화면으로 돌아오지 않았다(빈 화면)")
        snap("link-5-event-button-back")
    }

    // MARK: 팀 여러 개: 두 번째 팀 추가 → 팀마다 자기 일정만 보임 → 팀 지우면 남은 팀으로

    func test_two_teams_switch_and_delete() {
        openTeam()
        guard let name = formField("팀 이름 (예: 목동 펭귄스)") else { XCTFail("팀 이름 칸이 없다"); return }
        name.tap(); name.typeText("펭귄스")
        XCTAssertTrue(tapButton("만들기"))
        XCTAssertTrue(tapText("일정 추가"), "일정 추가 버튼이 없다")
        XCTAssertTrue(tapButton("저장"), "일정 저장 버튼이 없다")
        sleep(1)
        XCTAssertNotNil(find("정규게임", swipes: 0), "첫 팀에 만든 일정이 없다")

        // 두 번째 팀: 만들면 그 팀으로 바뀌고, 첫 팀의 일정은 안 보인다.
        XCTAssertTrue(tapButton("팀 추가"), "팀 추가 버튼이 없다")
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3), "새 팀 이름 칸이 없다")
        field.typeText("베어스")
        app.alerts.buttons["만들기"].tap(); sleep(1)
        snap("teams-1-second-team")
        XCTAssertTrue(app.buttons["팀 베어스"].isSelected, "새 팀이 골라지지 않았다")
        XCTAssertNil(find("정규게임", swipes: 0), "두 번째 팀에 첫 팀의 일정이 보인다")

        // 첫 팀으로 돌아가면 일정이 다시 보인다.
        XCTAssertTrue(tapButton("팀 펭귄스"), "팀 고르기에 첫 팀이 없다")
        sleep(1)
        snap("teams-2-back-to-first")
        XCTAssertNotNil(find("정규게임", swipes: 0), "첫 팀으로 돌아왔는데 일정이 없다")

        // 첫 팀을 지우면 남은 팀이 보이고, 지운 팀은 고르기에서 사라진다.
        XCTAssertTrue(tapText("이 팀 지우기"), "팀 지우기 버튼이 없다")
        let confirm = app.sheets.buttons["지우기"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "팀 지우기 확인창이 없다"); confirm.tap()
        sleep(2)
        snap("teams-3-after-delete")
        XCTAssertTrue(app.buttons["팀 베어스"].waitForExistence(timeout: 3), "남은 팀이 안 보인다")
        XCTAssertFalse(app.buttons["팀 펭귄스"].exists, "지운 팀이 고르기에 남아 있다")
    }

    // MARK: 설정: 짧은 줄로 보이고, 자세한 안내는 '자세히'를 눌러야 나온다

    func test_settings_short_rows_and_details() {
        XCTAssertTrue(tapButton("설정"), "홈에 설정 버튼이 없다")
        sleep(1)
        snap("settings-1-top")
        XCTAssertNotNil(find("이 아이폰에만 저장"), "보관 안내 첫 줄이 없다")
        snap("settings-2-storage")
        XCTAssertNil(find("링크장 검색어", swipes: 0), "자세한 안내가 처음부터 펼쳐져 있다")
        XCTAssertTrue(tapText("자세히"), "자세히 줄이 없다")
        XCTAssertNotNil(find("링크장 검색어"), "자세히를 눌러도 안내가 안 나온다")
        snap("settings-3-details")
    }

    // MARK: 백업 파일: 설정에서 실제 저장소로 백업 파일을 만들면 저장하기 버튼이 나온다

    func test_settings_backup_file_is_made_from_real_store() {
        // 다른 시험은 메모리 저장소라 저장소 파일이 없다. 이 시험만 실제 파일 저장소로 띄운다.
        app.terminate()
        app.launchArguments.removeAll { $0 == "-inMemoryStore" }
        app.launch()
        XCTAssertTrue(app.buttons["tab-홈"].waitForExistence(timeout: 15), "홈 탭이 보여야 한다")
        XCTAssertTrue(tapButton("설정"), "홈에 설정 버튼이 없다")
        guard find("기록 백업 파일 만들기") != nil else { XCTFail("설정에 백업 파일 만들기 줄이 없다"); return }
        // 줄이 화면 맨 아래에 반쯤 걸린 채 누르면, 그 아래 생기는 저장하기 줄이 화면 밖이라 만들어지지 않는다(List 는 보이는 줄만 만든다).
        // 저장하기 줄이 들어갈 자리가 남을 때까지 올린 뒤 줄 자체(버튼)를 누른다(12-07 화면 시험 실패).
        let make = app.buttons["backup-make"]
        for _ in 0..<4 where make.frame.maxY > barTop - 160 { nudgeUp() }
        snap("backup-1-rows")
        make.tap()
        let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "백업 파일 저장하기")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 15), "백업 파일을 만들어도 저장하기 버튼이 안 나온다")
        XCTAssertTrue(saved.label.contains("활동"), "저장하기 버튼에 무엇이 들었는지(개수)가 없다: \(saved.label)")
        XCTAssertFalse(app.staticTexts["backup-error"].exists, "백업 파일 만들기가 실패했다: \(app.staticTexts["backup-error"].label)")
        XCTAssertNotNil(find("백업 파일에서 기록 불러오기", swipes: 2), "불러오기 줄이 없다")
        snap("backup-2-made")
    }

    // MARK: 컨디션 등급: 기록이 없으면 '평소대로'라 하지 않는다

    // 테스트 계층: E2E — 빈 메모리 저장소로 성장 › 컨디션 흐름을 열어 등급 카드를 본다.
    func test_condition_grade_is_unknown_without_records() {
        tab("성장"); for _ in 0..<3 { app.swipeDown() }
        XCTAssertTrue(tapText("컨디션 흐름"), "성장에 컨디션 흐름이 없다")
        let grade = app.descendants(matching: .any)["condition-grade"]
        XCTAssertTrue(grade.waitForExistence(timeout: 10), "컨디션 화면에 등급 카드가 없다")
        XCTAssertTrue(grade.label.contains("아직 몰라요"), "기록이 없는데 등급을 말했다: \(grade.label)")
        snap("condition-grade-unknown")

        // 빌드 144 피드백: 한 가지만 모여도 무엇이 모였고 몇 가지가 더 필요한지 말한다.
        // 홈 탭의 같은 줄도 살아 있어 이름이 두 개 잡힌다. 지금 화면에 보이는 것을 누른다.
        XCTAssertTrue(app.buttons["몸 상태 좋음"].firstMatch.waitForExistence(timeout: 5), "오늘 몸 상태 버튼이 없다")
        guard let good = app.buttons.matching(identifier: "몸 상태 좋음").allElementsBoundByIndex.first(where: { $0.isHittable }) else {
            XCTFail("보이는 오늘 몸 상태 버튼이 없다"); return
        }
        good.tap()
        let progress = app.staticTexts["condition-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 10), "몸 상태를 남겨도 모으는 중 안내가 없다")
        XCTAssertTrue(progress.label.contains("오늘 몸 상태 한 가지"), "안내가 모인 것을 말하지 않는다: \(progress.label)")
        XCTAssertTrue(grade.label.contains("아직 몰라요"), "한 가지로 등급을 말했다: \(grade.label)")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "두 가지 이상이 필요해요")).firstMatch.exists,
                       "모으는 중 안내와 일반 안내가 같은 말을 두 번 한다")
        // 등급은 화면 요약이라 흐름 차트보다 위에 있어야 한다.
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "몸 상태 1일 기록")).firstMatch
        if chart.waitForExistence(timeout: 5) {
            XCTAssertLessThan(grade.frame.minY, chart.frame.minY, "등급 카드가 차트 아래에 있다")
        } else { XCTFail("몸 상태를 남겨도 흐름 차트가 없다") }
        snap("condition-grade-progress")
        good.tap()   // 다음 시험을 위해 지운다(같은 값을 다시 누르면 지워진다)
    }

    // MARK: 닉네임: 설정에서 적으면 홈 인사말에 나온다

    func test_nickname_shows_in_home_greeting() {
        // 설정값은 테스트 사이에 남는다. 앞뒤로 칸을 비운다.
        let wipe = String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12)
        XCTAssertTrue(tapButton("설정"), "홈에 설정 버튼이 없다")
        guard let field = formField("닉네임") else { XCTFail("닉네임 칸이 없다"); return }
        field.tap(); field.typeText(wipe + "하키왕")
        snap("nickname-1-settings")
        XCTAssertTrue(tapButton("닫기"))
        sleep(1)
        snap("nickname-2-home")
        XCTAssertTrue(app.buttons["닉네임 하키왕, 고치기"].waitForExistence(timeout: 3), "홈 인사말에 닉네임이 없다")

        XCTAssertTrue(tapButton("설정"))
        guard let again = formField("닉네임") else { XCTFail("닉네임 칸이 없다"); return }
        again.tap(); again.typeText(wipe)
        XCTAssertTrue(tapButton("닫기"))
        sleep(1)
        XCTAssertTrue(app.buttons["닉네임 정하기"].waitForExistence(timeout: 3), "닉네임을 지우면 '닉네임 정하기'가 보여야 한다")

        // 홈에서 바로 고치기: 꼬불 밑줄 닉네임을 누르면 입력창이 뜬다.
        app.buttons["닉네임 정하기"].tap()
        let input = app.alerts.textFields.firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 3), "닉네임을 눌러도 입력창이 안 뜬다")
        input.typeText("빙판요정")
        app.alerts.buttons["저장"].tap()
        XCTAssertTrue(app.buttons["닉네임 빙판요정, 고치기"].waitForExistence(timeout: 3), "홈에서 고친 닉네임이 안 보인다")
        snap("nickname-3-home-edit")
    }

    // MARK: 루틴 템플릿: 가져오면 내 루틴에 생긴다

    func test_routine_template_import() {
        tab("훈련"); branch("드릴")
        XCTAssertTrue(tapText("템플릿에서 가져오기"), "템플릿에서 가져오기 버튼이 없다")
        // 테스트 계층: E2E — 템플릿은 '내 루틴'처럼 한 줄씩, 누르면 드릴이 펼쳐지고, 가져오면 내 루틴에 생긴다.
        snap("template-1-routine-picker")
        XCTAssertNotNil(find("드릴 3개 · 약", swipes: 0), "템플릿 줄(드릴 수·시간)이 안 보인다")
        guard let row = find("슈팅 집중, 드릴", swipes: 2) else { XCTFail("슈팅 집중 템플릿 줄이 없다"); return }
        row.tap(); sleep(1)
        XCTAssertNotNil(find("리스트 샷 네 모서리", swipes: 1), "줄을 눌러도 드릴 목록이 안 펼쳐진다")
        snap("template-1b-shooting-card")
        guard let imp = find("슈팅 집중 가져오기") else { XCTFail("슈팅 집중 가져오기 버튼이 없다"); return }
        imp.tap()
        sleep(1)
        XCTAssertNotNil(find("슈팅 집중"), "가져온 루틴이 내 루틴에 없다")
        snap("template-2-routine-imported")
    }

    // MARK: 기록 템플릿: 기록에서 저장 → 새 기록에서 골라 채움

    func test_record_template_save_and_apply() {
        XCTAssertTrue(newRecord("수업 기록"))
        // 내용이 하나는 있어야 저장된다.
        guard let memo = formField("오늘의 배움 한 줄") else { XCTFail("오늘의 배움 칸이 없다"); return }
        memo.tap(); memo.typeText("템플릿 테스트")
        XCTAssertTrue(tapButton("저장"), "저장 버튼이 없다")
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5), "저장 완료 화면이 안 나왔다")
        tapButton("닫기")
        tab("기록")
        XCTAssertTrue(tapText("수업"), "수업 기록을 못 눌렀다")
        XCTAssertTrue(tapText("템플릿으로 저장"), "템플릿으로 저장 버튼이 없다")
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3), "템플릿 이름 칸이 없다")
        field.typeText(" 화요일")
        snap("template-3-record-name")
        app.alerts.buttons["저장"].tap(); sleep(1)

        // 새 기록(정규게임)을 열어 템플릿을 고르면 종류가 수업으로 바뀐다. (+) 버튼은 탭 첫 화면에만 있다.
        tab("홈")
        XCTAssertTrue(newRecord("정규게임 리뷰"))
        XCTAssertTrue(tapText("템플릿으로 채우기"), "새 기록에 템플릿 줄이 없다")
        snap("template-4-record-menu")
        let item = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "화요일")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3), "메뉴에 만든 템플릿이 없다"); item.tap(); sleep(1)
        snap("template-5-record-filled")
        XCTAssertNotNil(find("템플릿으로 채웠어요"), "템플릿으로 채웠다는 안내가 없다")
        XCTAssertTrue(app.navigationBars["수업 기록"].exists, "종류가 템플릿의 수업으로 바뀌지 않았다")
        tapButton("닫기")
    }

    // MARK: 화면 손질: 가민 안내는 단계로, 루틴 줄에만 고치기, 스크롤한 홈 캡처

    // 테스트 계층: E2E — 설정 › 연결 › Apple 건강에서 가민 안내 단계, 드릴 루틴 줄, 스크롤한 홈을 본다.
    func test_ux_health_steps_and_routine_header() {
        XCTAssertTrue(tapButton("설정"), "홈에 설정 버튼이 없다")
        // 줄의 이름은 "제목, 설명"이다. 쉼표까지 넣어야 '보이는 칸'의 "Apple 건강을 연결하면…" 안내 글을 집지 않는다(4aa4ace 이후 실패).
        XCTAssertTrue(tapText("Apple 건강,"), "설정에 Apple 건강 줄이 없다")
        XCTAssertNotNil(find("Apple Health", swipes: 0), "건강 화면에 Apple Health라는 이름이 없다")
        XCTAssertNotNil(find("Garmin Connect 앱 열기"), "가민 안내가 단계로 안 나온다")
        snap("ux-1-health")
        back()
        XCTAssertTrue(tapButton("닫기"), "설정으로 돌아오지 못했다")

        tab("훈련"); branch("드릴")
        XCTAssertNotNil(find("내 루틴"), "내 루틴 제목이 없다")
        XCTAssertFalse(app.buttons["루틴 편집"].exists, "첫 루틴만 여는 '루틴 편집' 버튼이 남아 있다")

        // 스크롤한 홈: 내용이 시계·위쪽 버튼과 겹치지 않는지 캡처로 본다.
        tab("홈")
        for _ in 0..<3 { nudgeUp() }
        snap("ux-2-home-scrolled")
    }

    // MARK: 기록 길이: 빠른 기록은 운동 후 기분만, 상세 기록은 운동 전 기분도 묻는다

    func test_record_quick_and_detailed_switch() {
        snap("redesign-1-home-top")
        // 빠른 기록(처음 값): 아래까지 내려 봐도 운동 전 기분은 없다.
        XCTAssertTrue(newRecord("수업 기록"))
        snap("redesign-2-record-quick")
        XCTAssertNotNil(find("운동 후 기분"), "빠른 기록에 운동 후 기분이 없다")
        XCTAssertNil(find("운동 전 기분", swipes: 0), "빠른 기록인데 운동 전 기분을 묻는다")
        XCTAssertTrue(tapButton("닫기"))
        sleep(1)

        // 상세 기록으로 바꾸면 운동 전 기분도 묻는다. 전환 버튼은 화면 맨 위에 있다.
        XCTAssertTrue(newRecord("수업 기록"))
        branch("상세 기록")
        XCTAssertNotNil(find("운동 전 기분"), "상세 기록으로 바꿔도 운동 전 기분이 안 나온다")
        snap("redesign-3-record-detailed")
        tapButton("닫기")
    }

    // MARK: 뭐할까: 남은 시간을 고르면 그 안에 끝나는 것을 권한다

    func test_whatnow_free_time() {
        openWhatNow()
        XCTAssertNotNil(find("시간이 얼마나 있어요?"), "시간 고르기 카드가 없다")
        XCTAssertTrue(tapButton("시간 5분"), "5분 버튼이 없다")
        sleep(1)
        XCTAssertNotNil(find("5분 안에 끝나요"), "5분을 골라도 추천이 안 바뀐다")
        snap("whatnow-1-five-minutes")
    }

    // MARK: 참석: 답 없는 사람 한꺼번에 채우고 상태별로 본다

    func test_attendance_fill_and_filter() {
        openTeam()
        guard let name = formField("팀 이름 (예: 목동 펭귄스)") else { XCTFail("팀 이름 칸이 없다"); return }
        name.tap(); name.typeText("펭귄스")
        XCTAssertTrue(tapButton("만들기"))
        for who in ["김하키", "박수비"] {
            XCTAssertTrue(tapText("팀원 추가"))
            guard let member = formField("이름 또는 별명") else { XCTFail("팀원 이름 칸이 없다"); return }
            member.tap(); member.typeText(who)
            XCTAssertTrue(tapButton("저장")); sleep(1)
        }
        for _ in 0..<3 { app.swipeDown() }
        XCTAssertTrue(tapText("일정 추가"), "일정 추가 버튼이 없다")
        XCTAssertTrue(tapButton("저장"), "일정 저장 버튼이 없다")
        sleep(1)
        XCTAssertTrue(tapText("정규게임"), "만든 일정이 목록에 없다")
        XCTAssertTrue(app.buttons["답 없음 2명 보기"].waitForExistence(timeout: 5), "답 없음 2명이 안 보인다")
        XCTAssertTrue(tapText("답 없는 사람 한꺼번에 처리"), "한꺼번에 메뉴가 없다")
        let all = app.buttons["답 없는 2명 모두 참석으로"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 3), "모두 참석 항목이 없다"); all.tap(); sleep(1)
        snap("attendance-1-filled")
        XCTAssertTrue(app.buttons["참석 2명 보기"].exists, "두 명이 참석으로 안 바뀌었다")
        XCTAssertTrue(tapButton("불참 0명 보기"), "불참 보기 버튼이 없다")
        XCTAssertNil(find("김하키", swipes: 0), "불참만 보는데 참석한 사람이 보인다")
    }

    // MARK: 하단 메뉴는 다섯 개: 팀·뭐할까는 메뉴에 없고 홈에서 열린다

    func test_five_tabs_and_home_shortcuts() {
        for name in ["기록", "훈련", "홈", "성장", "락커"] {
            XCTAssertTrue(app.buttons["tab-\(name)"].exists, "하단 메뉴에 \(name)이 없다")
        }
        XCTAssertFalse(app.buttons["tab-팀"].exists, "팀이 하단 메뉴에 남아 있다")
        XCTAssertFalse(app.buttons["tab-뭐할까"].exists, "뭐할까가 하단 메뉴에 남아 있다")
        snap("tabs-1-home")
        openWhatNow()
        XCTAssertNotNil(find("지금 할 것", swipes: 0), "홈에서 뭐할까가 안 열린다")
        snap("tabs-2-whatnow")
        openTeam()
        XCTAssertTrue(app.staticTexts["우리 팀 만들기"].waitForExistence(timeout: 5), "홈에서 팀 화면이 안 열린다")
    }

    // MARK: 기록 안 된 가민 운동: 홈 카드 → 기록하기 → 시간이 채워짐 → 저장하면 카드가 사라짐
    // 건강 앱은 시뮬레이터 밖이라 -demoUnloggedWorkout(어제 20:10 가민 하키 80분)으로 대신한다.
    // 판정 규칙 자체는 HockeyCore WorkoutNudgeTests(Unit)가, 여기서는 화면 흐름만 본다.

    func test_unlogged_garmin_workout_card_records_it() {
        relaunch(with: "-demoUnloggedWorkout")
        XCTAssertNotNil(find("하키, 기록할까요?", swipes: 0), "홈 맨 위에 기록 안 된 운동 카드가 없다")
        XCTAssertNotNil(find("어제", swipes: 0), "카드에 언제 한 운동인지가 없다")
        snap("nudge-1-home-card")
        XCTAssertTrue(tapButton("기록하기"), "기록하기 버튼이 없다")
        XCTAssertNotNil(find("운동 시간으로 채웠어요", swipes: 0), "가민 운동으로 채웠다는 안내가 없다")
        XCTAssertNotNil(find("1시간 20분", swipes: 2), "활동 시간이 운동 시간(80분)으로 안 채워졌다")
        snap("nudge-2-editor")
        XCTAssertTrue(tapButton("저장"), "저장 버튼이 없다")
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5), "저장 완료 화면이 안 나왔다")
        tapButton("닫기")
        sleep(1)
        XCTAssertNil(find("하키, 기록할까요?", swipes: 0), "기록했는데도 카드가 남아 있다")
    }

    // MARK: 홈 카드가 많아도 팀·뭐할까가 스크롤 없이 첫 화면에 보인다(빌드 80: 뭐할까 어디 갔음?)

    func test_whatnow_visible_without_scrolling() {
        // 예시 데이터(-ui-demo)에는 다음 경기·오늘 할 일 카드가 있다. (가짜 가민 운동은 예시 기록과 시간이 겹쳐 카드가 안 뜬다.)
        relaunch(with: "-ui-demo")
        // (다음 경기 카드는 카드 전체가 버튼이라 안쪽 글자로는 못 찾는다. 예시 데이터에 늘 있으니 따로 확인하지 않는다.)
        XCTAssertNotNil(find("뭐 할까", swipes: 0), "홈 첫 화면에 뭐할까가 없다")
        XCTAssertNotNil(find("일정·참석·라인업", swipes: 0), "홈 첫 화면에 팀이 없다")
        snap("home-shortcuts-on-top")
    }

    func test_unlogged_workout_skip_hides_card() {
        relaunch(with: "-demoUnloggedWorkout")
        XCTAssertNotNil(find("하키, 기록할까요?", swipes: 0), "카드가 없다")
        XCTAssertTrue(tapButton("이 운동은 넘기기"), "이 운동은 넘기기 버튼이 없다")
        sleep(1)
        XCTAssertNil(find("하키, 기록할까요?", swipes: 0), "넘겼는데 카드가 남아 있다")
    }

    // MARK: 기록 화면 안내의 '설정 열기'를 누르면 설정이 열린다(버그: 눌러도 반응 없음)
    // 안내는 입력 방식이 '보통'이 아닐 때만 나와서 '간단'으로 띄운다.

    func test_editor_open_settings_link() {
        relaunch(with: "-record.mode", "simple")
        XCTAssertTrue(newRecord("수업 기록"))
        XCTAssertTrue(app.navigationBars["수업 기록"].waitForExistence(timeout: 5), "수업 기록 화면이 안 열렸다")
        XCTAssertTrue(tapButton("입력 방식 설정 열기"), "기록 화면에 입력 방식 설정 열기가 없다")
        XCTAssertTrue(app.navigationBars["설정"].waitForExistence(timeout: 5), "설정 열기를 눌러도 설정이 안 열린다")
        snap("editor-open-settings")
        // 설정을 닫으면 쓰던 기록 화면으로 돌아온다(예전엔 기록 화면이 닫혀 쓴 게 사라졌다).
        // '간단' 입력에서는 메모 칸에 키보드가 안 붙어 글자로 확인하지 않고, 기록 화면이 남았는지로 본다.
        app.navigationBars["설정"].buttons["닫기"].tap()
        XCTAssertTrue(app.navigationBars["수업 기록"].waitForExistence(timeout: 5), "설정을 다녀오니 기록 화면이 닫혔다")
    }

    // MARK: 간단 홈: 기록 방식이 '간단'이면 홈 꾸미기 카드가 빠지고, 어디서 바꾸는지 알려 준다

    // 테스트 계층: E2E — 홈 카드가 너무 많았다(12-08). 보통 홈 위 '간단'을 누르면 그 자리에서 한 화면 요약판이 된다:
    // 스크롤 없이 바로 기록하기·몸 상태·이번 주 하키가 하단 탭 막대 위에 다 보이고, 퀘스트·홈 꾸미기는 없다.
    // '보통'을 누르면 원래 홈으로 돌아온다(설정에 들어가지 않고 홈에서 바꾼다).
    func test_simple_record_mode_simplifies_home() {
        // -record.mode 실행 인자는 저장값보다 앞서 읽혀 탭으로 못 바꾼다. 중급의 기본(레벨에 맞춤 = 보통)에서 시작한다.
        relaunch(with: "-player.level", "growing")
        XCTAssertNotNil(find("이달의 퀘스트"), "보통 홈에 퀘스트가 없다")
        for _ in 0..<4 { app.swipeDown() }
        let simple = app.buttons["home-view-simple"]
        XCTAssertTrue(simple.waitForExistence(timeout: 5), "보통 홈 위에 간단 전환이 없다")
        simple.tap(); sleep(2)
        let week = app.buttons["dash-week"]
        XCTAssertTrue(week.waitForExistence(timeout: 5), "간단을 눌러도 요약판이 안 된다")
        // 스크롤하지 않고 본다: 맨 아래 바로 기록하기 버튼까지 하단 탭 막대 위에 있어야 한 화면이다.
        let quick = app.buttons.matching(NSPredicate(format: "label CONTAINS '드릴 시작'")).firstMatch
        XCTAssertTrue(quick.exists, "간단 요약판에 바로 기록하기가 없다")
        XCTAssertLessThanOrEqual(quick.frame.maxY, barTop, "바로 기록하기가 첫 화면 밖이다(스크롤해야 보인다): \(quick.frame.maxY) > \(barTop)")
        XCTAssertNotNil(find("오늘 몸 상태", swipes: 0), "간단 요약판에 몸 상태가 없다")
        XCTAssertNil(find("이달의 퀘스트", swipes: 0), "간단 홈인데 퀘스트가 보인다")
        XCTAssertNil(find("중급 추천", swipes: 0), "간단 요약판에 레벨 추천 카드가 남아 있다")
        XCTAssertFalse(app.buttons["홈 꾸미기"].exists, "간단 홈인데 홈 꾸미기가 남아 있다")
        snap("home-simple")
        let normal = app.buttons["home-view-normal"]
        XCTAssertTrue(normal.exists, "요약판에 보통 전환이 없다")
        normal.tap(); sleep(2)
        XCTAssertFalse(app.buttons["dash-week"].exists, "보통을 눌러도 요약판 그대로다")
        XCTAssertNotNil(find("이달의 퀘스트"), "보통으로 돌아왔는데 퀘스트가 없다")
    }

    // MARK: 저장할 수 없을 때 저장을 누르면 이유가 뜬다(예전엔 회색 버튼이라 눌러도 반응이 없었다)

    func test_save_explains_why_it_cannot_save() {
        XCTAssertTrue(newRecord("수업 기록"))
        XCTAssertTrue(tapButton("저장"), "저장 버튼이 없다")
        let alert = app.alerts["아직 저장할 수 없어요"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3), "저장할 수 없는 이유가 안 뜬다")
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS '메모를 한 줄'")).firstMatch.exists, "이유 문구가 없다")
        alert.buttons["확인"].tap()
        XCTAssertFalse(app.staticTexts["저장했어요"].exists, "빈 수업 기록이 저장됐다")
        // 안내를 닫으면 채울 칸(오늘의 배움 한 줄)으로 옮겨 바로 쓸 수 있게 한다(빌드 135 피드백 "포커스 이동시켜줘").
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "안내를 닫았는데 메모 칸에 초점이 안 간다")
        app.typeText("크로스오버")
        XCTAssertNotNil(find("크로스오버", swipes: 0), "초점이 간 칸이 오늘의 배움 칸이 아니다")
        snap("save-hint-focus-memo")
    }

    // MARK: 기술 고르기: 검색 창이 처음부터 보이고, 초성으로 찾고, 없는 기술은 검색어로 바로 추가

    func test_skill_picker_search() {
        XCTAssertTrue(newRecord("수업 기록"))
        if app.buttons["상세 기록"].exists { app.buttons["상세 기록"].tap() }
        guard let open = find("오늘 배운 기술 고르기") else { XCTFail("기술 고르기 버튼이 없다"); return }
        open.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5) && field.isHittable, "검색 창이 당기지 않아도 보여야 한다")
        field.tap(); field.typeText("ㅋㄹㅅ")
        XCTAssertNotNil(find("크로스오버", swipes: 0), "초성 ㅋㄹㅅ로 크로스오버가 안 찾아진다")
        XCTAssertFalse(app.buttons["'ㅋㄹㅅ' 새 기술로 추가"].exists, "초성 검색어를 새 기술로 추가하라고 한다")
        snap("skill-search-1-initials")
        field.buttons.firstMatch.tap() // 지우기(x)
        field.typeText("토드래그연습")
        XCTAssertTrue(tapButton("'토드래그연습' 새 기술로 추가"), "없는 기술을 검색어로 추가하는 버튼이 없다")
        XCTAssertNotNil(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '완료 1'")).firstMatch.waitForExistence(timeout: 3) ? true : nil,
                        "추가한 기술이 선택되지 않았다")
        snap("skill-search-2-added")
    }

    // MARK: 기록 탭 전체·하키·일기: 고르면 이날 카드가 눈에 띄게 바뀐다(예전엔 눌러도 같아 보였다)

    func test_diary_filter_changes_day_card() {
        let body = "필터 확인용 일기"
        XCTAssertTrue(newRecord("하루 일기"))
        guard let field = formField("오늘 하루 어땠어요?") else { XCTFail("일기 칸이 없다"); return }
        field.tap(); field.typeText(body)
        XCTAssertTrue(tapButton("저장"))
        sleep(1)
        tab("기록")
        XCTAssertTrue(app.buttons["일기 1"].waitForExistence(timeout: 5), "필터에 이번 달 일기 개수가 없다")
        XCTAssertTrue(tapButton("하키 0"), "하키 필터가 없다")
        XCTAssertNotNil(find("이날은 하키 기록이 없어요", swipes: 3), "하키만 볼 때 안내가 안 바뀐다")
        XCTAssertNil(find(body, swipes: 0), "하키만 볼 때도 일기가 보인다")
        snap("diary-filter-hockey")
        // 안내를 찾느라 내려간 화면을 필터가 보이는 위로 되돌린다.
        let journalChip = app.buttons["일기 1"]
        for _ in 0..<4 where !journalChip.isHittable { app.swipeDown() }
        XCTAssertTrue(journalChip.isHittable, "일기 필터가 화면에 없다")
        journalChip.tap()
        XCTAssertNotNil(find(body, swipes: 3), "일기만 볼 때 일기가 안 보인다")
    }

    // MARK: 드릴 찾기도 초성으로 찾는다(빌드 77 피드백: 'ㅋㄹㅅ'에 맞는 드릴이 없어요)

    func test_drill_search_initials() {
        tab("훈련"); branch("드릴")
        XCTAssertTrue(tapText("드릴 고르기"))
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "드릴 검색 창이 없다")
        field.tap(); field.typeText("ㅋㄹㅅ")
        XCTAssertNotNil(find("서클 크로스오버", swipes: 0), "드릴 찾기에서 초성 ㅋㄹㅅ로 크로스오버 드릴이 안 나온다")
        XCTAssertNil(find("맞는 드릴이 없어요", swipes: 0), "초성 검색에 '없어요'가 뜬다")
        snap("drill-search-initials")
    }

    // MARK: 경기 점수판: 누르면 +1, 길게 누르면 −1, 닫았다 열어도 이어지고, 끝내면 경기 리뷰가 채워진다

    func test_scoreboard_to_game_review() {
        XCTAssertTrue(newRecord("경기 점수판"))
        guard let opp = formField("상대 팀") else { XCTFail("상대 팀 칸이 없다"); return }
        opp.tap(); opp.typeText("베어스")
        XCTAssertTrue(tapButton("경기 시작"), "경기 시작 버튼이 없다")
        // 점수 칸은 버튼 특성이 붙어 있어 종류를 가리지 않고 찾는다.
        let us = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '우리 '")).firstMatch
        let them = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '상대 '")).firstMatch
        XCTAssertTrue(us.waitForExistence(timeout: 5), "우리 점수 칸이 없다")
        XCTAssertTrue(us.isHittable && them.isHittable, "점수 칸을 누를 수 없다")
        us.tap()
        let mine = app.buttons["내가 넣음"]
        XCTAssertTrue(mine.waitForExistence(timeout: 3), "누가 넣었는지 묻지 않는다"); mine.tap()
        us.tap()
        // 묻는 줄이 떠 있어도 상대 칸이 바로 눌려야 한다(예전엔 창을 닫는 데 한 번이 쓰였다).
        them.tap(); them.tap()
        them.press(forDuration: 1.0)   // 잘못 누른 것 되돌리기
        XCTAssertTrue(app.staticTexts["score-us"].label == "2" || us.label.contains("2점"), "우리 점수가 2가 아니다: \(us.label)")
        XCTAssertTrue(them.label.contains("1점"), "길게 눌러도 상대 점수가 안 줄었다: \(them.label)")
        // 두 번째 우리 골은 '다른 사람'으로 답한다. 묻는 줄이 닫히면 내 골 합계가 보인다.
        if app.buttons["다른 사람"].exists { app.buttons["다른 사람"].tap() }
        XCTAssertNotNil(find("내 골 1", swipes: 0), "내 골이 안 세어졌다")
        snap("score-1-board")

        // 닫았다 다시 열어도 이어진다(벤치에서 폰을 잠갔다 켜는 경우).
        tapButton("닫기"); sleep(1)
        XCTAssertTrue(newRecord("경기 점수판 (진행 중)"), "진행 중인 점수판이 메뉴에 없다")
        XCTAssertTrue(us.waitForExistence(timeout: 5) && us.label.contains("2점"), "다시 열었더니 점수가 사라졌다")

        XCTAssertTrue(tapButton("끝내고 기록하기"))
        let confirm = app.buttons["네, 끝내기"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "끝낼지 묻지 않는다"); confirm.tap()
        sleep(1)
        XCTAssertNotNil(find("점수판으로 채웠어요(2 : 1)", swipes: 0), "경기 리뷰에 점수판 값이 안 채워졌다")
        snap("score-2-review")
    }

    // MARK: 경기 점수판: 기본 가로 화면에서도 기록하지 않고 끝낼 수 있다

    // 테스트 계층: E2E — 버리기가 위 막대 메뉴에만 있어 가로(기본) 화면에선 닿지 않았다. 끝내지 못한 점수판 카드가
    // 잠금 화면·워치에 계속 남았다(12-08). 끝내기 확인 창에서 '기록하지 않고 끝내기'로 진행 중 점수판이 사라져야 한다.
    func test_scoreboard_end_without_record_from_landscape() {
        XCTAssertTrue(newRecord("경기 점수판"))
        guard let opp = formField("상대 팀") else { XCTFail("상대 팀 칸이 없다"); return }
        opp.tap(); opp.typeText("베어스")
        XCTAssertTrue(tapButton("경기 시작"), "경기 시작 버튼이 없다")
        let us = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '우리 '")).firstMatch
        XCTAssertTrue(us.waitForExistence(timeout: 5), "우리 점수 칸이 없다")
        XCTAssertTrue(app.buttons["세로로 보기"].exists, "기본이 가로 점수판이 아니다")
        XCTAssertTrue(tapButton("끝내고 기록하기"), "가로 점수판에 끝내기 버튼이 없다")
        let skip = app.buttons["기록하지 않고 끝내기"]
        XCTAssertTrue(skip.waitForExistence(timeout: 3), "끝내기 확인 창에 기록하지 않고 끝내기가 없다")
        snap("score-end-without-record")
        skip.tap(); sleep(1)
        XCTAssertTrue(newRecord("경기 점수판"), "기록하지 않고 끝냈는데 진행 중 점수판이 남았다")
        XCTAssertNotNil(formField("상대 팀"), "새 점수판 시작 화면이 아니다")
    }

    /// 점수판을 시작해 우리 골을 n번(모두 '다른 사람') 넣고 끝내기까지. 경기 리뷰가 열린 상태로 돌아온다.
    private func playScoreboard(kind: String? = nil, goals: Int) {
        XCTAssertTrue(newRecord("경기 점수판"))
        if let kind { app.buttons[kind].firstMatch.tap() }
        XCTAssertTrue(tapButton("경기 시작"), "경기 시작 버튼이 없다")
        let us = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '우리 '")).firstMatch
        XCTAssertTrue(us.waitForExistence(timeout: 5), "우리 점수 칸이 없다")
        for _ in 0..<goals {
            us.tap()
            let other = app.buttons["다른 사람"]
            if other.waitForExistence(timeout: 2) { other.tap() }
        }
        XCTAssertTrue(tapButton("끝내고 기록하기"))
        let confirm = app.buttons["네, 끝내기"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "끝낼지 묻지 않는다"); confirm.tap()
        sleep(1)
    }

    // MARK: 점수판을 끝낸 뒤 경기 리뷰를 실수로 닫아도 경기가 사라지지 않는다(쓸어 내림은 막고, 닫기는 묻는다)
    // 테스트 계층: E2E — 끝내기 → 리뷰 시트 쓸어 내림/닫기 → 리뷰가 남아 있거나 확인을 묻는다.

    func test_scoreboard_review_is_not_lost_on_close() {
        playScoreboard(goals: 1)
        XCTAssertNotNil(find("점수판으로 채웠어요(1 : 0)", swipes: 0), "경기 리뷰가 안 열렸다")
        app.navigationBars.firstMatch.swipeDown(velocity: .fast); sleep(1)
        XCTAssertNotNil(find("점수판으로 채웠어요(1 : 0)", swipes: 0), "리뷰를 쓸어 내리자 점수판 경기가 통째로 사라졌다")
        XCTAssertTrue(tapButton("닫기"))
        XCTAssertTrue(app.alerts.buttons["기록하지 않고 닫기"].waitForExistence(timeout: 3), "닫기를 눌러도 점수가 사라진다고 묻지 않는다")
        snap("score-review-close-confirm")
        let keep = app.alerts.buttons["계속 기록하기"]
        XCTAssertTrue(keep.exists, "닫기 확인창에 계속 기록하기가 없다"); keep.tap(); sleep(1)
        XCTAssertNotNil(find("점수판으로 채웠어요(1 : 0)", swipes: 0), "계속 기록하기를 눌렀는데 리뷰가 닫혔다")
    }

    // MARK: 미니게임 점수판 결과도 저장된다(예전엔 '채웠어요'라고 보여 주고 저장 때 버렸다)
    // 테스트 계층: E2E — 미니게임 점수판 2:0 → 저장 → 기록 상세에 스코어가 보인다.

    func test_minigame_scoreboard_keeps_score() {
        playScoreboard(kind: "미니게임", goals: 2)
        XCTAssertNotNil(find("점수판으로 채웠어요(2 : 0)", swipes: 0), "미니게임 리뷰에 점수판 값이 안 채워졌다")
        XCTAssertTrue(tapButton("저장"))
        XCTAssertTrue(app.staticTexts["저장했어요"].waitForExistence(timeout: 5), "저장 완료 화면이 안 떴다")
        XCTAssertTrue(tapButton("닫기"))
        sleep(1)
        tab("기록")
        guard let row = find("미니게임", swipes: 3) else { XCTFail("기록 탭에 미니게임 기록이 없다"); return }
        row.tap(); sleep(1)
        XCTAssertNotNil(find("스코어 2 : 0", swipes: 3), "미니게임 기록에 점수판 스코어가 저장되지 않았다")
        snap("minigame-score-detail")
    }

    // MARK: 가로로 보기: 점수판만 돌려 그린다. 캡처로 화면 전체가 그려지는지 보고, 돌린 화면에서도 누르면 오른다.

    func test_scoreboard_landscape_view() {
        XCTAssertTrue(newRecord("경기 점수판"))
        XCTAssertTrue(tapButton("경기 시작"), "경기 시작 버튼이 없다")
        sleep(1)
        // 기본이 가로: 위 막대 없이 돌린 화면에 '세로로'가 있다.
        XCTAssertTrue(app.buttons["세로로 보기"].waitForExistence(timeout: 3), "시작하자마자 가로로 보이지 않는다")
        let them = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '상대 '")).firstMatch
        XCTAssertTrue(them.waitForExistence(timeout: 3) && them.isHittable, "가로에서 상대 칸을 누를 수 없다")
        them.tap()
        XCTAssertTrue(them.label.contains("1점"), "가로에서 눌렀는데 상대 점수가 안 올랐다: \(them.label)")
        snap("score-landscape-view")
        XCTAssertTrue(tapButton("세로로 보기"), "세로로 돌아가는 버튼이 없다")
        XCTAssertTrue(app.navigationBars["점수판"].waitForExistence(timeout: 3), "세로로 돌아오지 않았다")
        // 세로에서 다시 가로로: 메뉴가 아니라 위쪽 폰 돌리기 아이콘
        XCTAssertTrue(tapButton("가로로 보기"), "가로로 돌리는 아이콘이 없다")
        snap("score-portrait-rotate-icon")
        XCTAssertTrue(app.buttons["세로로 보기"].waitForExistence(timeout: 3), "다시 가로로 바뀌지 않았다")
    }

    // MARK: 잠금 화면·다이내믹 아일랜드를 누른 것과 같은 주소(mahada://scoreboard)로 점수판이 바로 열린다

    func test_scoreboard_deep_link() {
        tab("기록")   // 다른 화면에 있다가
        app.open(URL(string: "mahada://scoreboard")!)
        XCTAssertTrue(app.navigationBars["점수판"].waitForExistence(timeout: 8), "주소로 열었는데 점수판이 안 뜬다")
        snap("score-deeplink")
    }

    // MARK: AI 돌아보기: 요약 중일 때 움직이는 표시(빌드 90 피드백: 번쩍번쩍 효과)

    func test_ai_thinking_state_is_visible() {
        relaunch(with: "-demoAIThinking")
        tab("성장")
        XCTAssertTrue(tapText("AI로 돌아보기"), "성장에 AI 돌아보기가 없다")
        XCTAssertTrue(app.descendants(matching: .any)["요약하는 중"].waitForExistence(timeout: 5), "요약 중 표시가 없다")
        sleep(1); snap("ai-thinking")
    }

    // 테스트 계층: E2E — AI 돌아보기는 분석·느낀점·리액션·공감·기술적 피드백 다섯 칸을 모두 보인다(12-09 요청).
    // 시뮬레이터엔 Apple Intelligence가 없어 -demoAIReflection으로 답을 넣고 화면 구성을 본다.
    private let reflectionTitles = ["분석", "느낀점", "리액션", "공감", "기술적 피드백"]

    func test_ai_summary_shows_five_sections() {
        relaunch(with: "-demoAIReflection")
        tab("성장")
        XCTAssertTrue(tapText("AI로 돌아보기"), "성장에 AI 돌아보기가 없다")
        for t in reflectionTitles {
            XCTAssertNotNil(find(t, swipes: 3), "AI 돌아보기에 '\(t)' 칸이 없다")
        }
        app.swipeDown(); sleep(1); snap("ai-summary-five")
    }

    // 테스트 계층: E2E — 지난 돌아보기를 눌러도 아무 반응이 없었다(빌드 154 제보). 누르면 내 글과 AI 답 다섯 칸이 열린다.
    func test_past_review_opens_with_ai_reply() {
        relaunch(with: "-ui-demo", "-demoPastReview", "-demoAIReflection")
        tab("성장")
        // 예시 데이터가 있으면 성장 탭 카드가 많아 지난 돌아보기가 아래쪽에 있다.
        guard let row = find("예시 돌아보기 글", swipes: 20) else { snap("past-review-missing"); XCTFail("성장 탭에 지난 돌아보기가 없다"); return }
        row.tap()
        XCTAssertTrue(app.navigationBars["주간 돌아보기"].waitForExistence(timeout: 5), "지난 돌아보기를 눌렀는데 열리지 않는다")
        XCTAssertNotNil(find("예시 돌아보기 글", swipes: 0), "열린 화면에 내가 쓴 글이 없다")
        for t in reflectionTitles {
            XCTAssertNotNil(find(t, swipes: 3), "돌아보기 AI 답에 '\(t)' 칸이 없다")
        }
        app.swipeDown(); sleep(1); snap("past-review-detail")
    }

    // 테스트 계층: E2E — AI 돌아보기를 켜지 않았으면 지난 돌아보기를 열어도 AI 답을 만들거나 버튼을 보이지 않는다(개인정보처리방침 5항).
    // 고치기 전엔 열자마자 AI를 돌리고, 못 쓰는 기기에선 오류와 'AI 답 받기' 버튼이 떴다.
    func test_past_review_without_ai_shows_no_ai() {
        relaunch(with: "-ui-demo", "-demoPastReview")
        tab("성장")
        guard let row = find("예시 돌아보기 글", swipes: 20) else { snap("past-review-missing"); XCTFail("성장 탭에 지난 돌아보기가 없다"); return }
        row.tap()
        XCTAssertTrue(app.navigationBars["주간 돌아보기"].waitForExistence(timeout: 5), "지난 돌아보기가 열리지 않는다")
        sleep(2)
        snap("past-review-ai-off")
        XCTAssertFalse(app.buttons["review-ai-reply"].exists, "AI를 켜지 않았는데 'AI 답 받기'가 보인다")
        XCTAssertFalse(app.staticTexts["reflection-분석"].exists || app.otherElements["reflection-분석"].exists, "AI를 켜지 않았는데 AI 답이 만들어졌다")
    }

    // 테스트 계층: E2E — 활동 시간을 5분씩 누르는 대신 휠로 돌려 고른다(빌드 154 제보: '그 스크롤로 해줘').
    func test_activity_time_wheel() {
        XCTAssertTrue(newRecord("수업 기록"))
        guard let row = find("활동 시간") else { XCTFail("활동 시간 줄이 없다"); return }
        row.tap(); sleep(1)
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.element(boundBy: 0).waitForExistence(timeout: 3), "활동 시간을 눌렀는데 휠이 안 펼쳐진다")
        // 시작 시각 DatePicker는 접힌 채라 휠은 활동 시간 것뿐이다(시간·분 두 개).
        XCTAssertEqual(wheels.count, 2, "시간·분 휠 두 개여야 한다")
        wheels.element(boundBy: 0).adjust(toPickerWheelValue: "2시간")
        wheels.element(boundBy: 1).adjust(toPickerWheelValue: "15분")
        sleep(1)
        XCTAssertTrue(app.buttons["duration-활동 시간"].label.contains("2시간 15분"), "휠로 고른 시간이 반영되지 않았다: \(app.buttons["duration-활동 시간"].label)")
        snap("activity-time-wheel")
    }

    // MARK: 처음 시작한 사람의 하루(탐색용). 빈 앱으로 첫 화면부터 처음 쓰는 사람처럼 눌러 보고 단계마다 찍는다.
    // 단언은 최소한으로: 막히는 곳을 찾는 게 목적이라, 실패해도 다음 단계로 넘어가 끝까지 찍는다.

    func test_beginner_first_day_walkthrough() {
        snap("B01-first-launch-home")
        XCTAssertNotNil(find("마하다를 어떻게 쓸까요?", swipes: 0), "처음 온 사람에게 쓰는 방식·실력 질문이 첫 화면에 없다")
        app.swipeUp(); snap("B02-home-scrolled"); app.swipeDown(); app.swipeDown()

        // 실력 질문: 초급
        if let lv = find("실력 초급") { lv.tap(); sleep(1) }
        snap("B03-level-picked")

        // 첫 수업 기록
        if newRecord("수업 기록") {
            snap("B04-lesson-editor")
            // 기술 고르기는 따로 시험한다(test_skill_picker_search). 여기선 메모만 적고 저장해 하루 흐름을 끝까지 본다.
            // 간단 입력은 화면이 짧아 메모 칸이 맨 아래에 반쯤 걸친다. 올려서 누른다(사람도 그렇게 한다).
            app.swipeUp(); sleep(1)
            if let line = formField("오늘의 배움 한 줄") { line.tap(); sleep(1); line.typeText("처음으로 스톱 연습. 넘어지지 않음!") }
            snap("B07-lesson-filled")
            _ = tapButton("저장"); sleep(2)
            snap("B08-saved")
            _ = tapButton("닫기"); sleep(1)
        }

        // 기록 탭
        tab("기록"); sleep(1); snap("B09-diary")

        // 훈련 → 드릴
        tab("훈련"); sleep(1); snap("B10-training")
        branch("드릴"); sleep(1); snap("B11-drills")
        if tapText("드릴 고르기") {
            sleep(1); snap("B12-drill-picker")
            XCTAssertNotNil(find("입문 추천", swipes: 0), "초급인데 드릴 고르기 맨 위에 '입문 추천'이 없다")
            if let first = app.cells.firstMatch as XCUIElement?, first.exists { first.tap(); sleep(1); snap("B13-drill-run") }
            _ = tapButton("그만하기"); sleep(1)
            if app.buttons["닫기"].exists { app.buttons["닫기"].tap() }
        }

        // 홈 → 뭐할까
        tab("홈"); sleep(1)
        if let what = find("뭐 할까", swipes: 0) { what.tap(); sleep(1); snap("B14-whatnow"); app.swipeUp(); snap("B15-whatnow-bottom"); back() }

        // 성장
        tab("성장"); sleep(1); snap("B16-growth"); app.swipeUp(); snap("B17-growth-bottom")

        // 락커: 문 열고 첫 스케이트
        tab("락커"); sleep(1); snap("B18-locker")
        if tapButton("문 열기") {
            sleep(2); snap("B19-locker-open")
            let zone = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "스케이트")).firstMatch
            if zone.waitForExistence(timeout: 3) {
                // 스케이트 칸은 락커 맨 아래라 하단 탭 막대에 반쯤 가린다. 가운데를 누르면 막대가 받는다(빌드 136 전체 시험).
                for _ in 0..<4 where zone.frame.maxY > barTop { nudgeUp() }
                zone.tap(); sleep(1); snap("B20-skates-empty")
                if tapButton("스케이트 추가") {
                    sleep(1); snap("B21-skate-editor")
                    if let brand = formField("브랜드 (예: Bauer)") { brand.tap(); brand.typeText("CCM") }
                    _ = tapButton("저장"); sleep(1); snap("B22-skate-saved")
                }
                back()
            }
        }

        // 하키 아카데미: 규칙 처음 읽기
        tab("훈련"); branch("드릴"); sleep(1)
        app.swipeUp(); snap("B23-academy")
        if tapText("규칙·전술") { sleep(1); snap("B24-rules"); if tapText("자주 나오는 반칙") { sleep(1); snap("B25-fouls") } }
    }

    // MARK: 오래 한 사람·여러 곳에서 훈련(탐색용). 고급으로 시작해 링크장을 바꿔 가며 기록하고, 링크장별로 보이는지 본다.

    func test_veteran_multi_rink_walkthrough() {
        snap("V01-first-launch")
        if let lv = find("실력 고급") { lv.tap(); sleep(1) }
        if let name = find("이름 정하기", swipes: 0) {
            name.tap()
            let input = app.alerts.textFields.firstMatch
            if input.waitForExistence(timeout: 3) { input.typeText("베테랑"); app.alerts.buttons["저장"].tap() }
        }
        snap("V02-home-after-setup")

        // 1) A 링크장 수업(고급이라 상세로 열린다)
        if newRecord("수업 기록") {
            snap("V03-lesson-editor-veteran")
            // 상세 기록에선 메모가 '어디서 탔어요?'보다 위에 있다. 메모부터 쓰고 내려간다.
            typeInto("오늘의 배움 한 줄", "크로스오버 바깥 발")
            typeInto("코치 메모", "상체 세우기")
            dismissKeyboard()
            _ = tapText("실내 링크"); sleep(1)
            if let rink = formField("링크장 이름") { rink.tap(); rink.typeText("목동"); sleep(2); snap("V04-rink-suggest-mokdong") }
            // 앱에 든 링크장 목록이 지도 검색(도로 이름)보다 먼저 나와야 한다.
            let mokdong = app.buttons.matching(NSPredicate(format: "label CONTAINS '목동아이스링크'")).firstMatch
            XCTAssertTrue(mokdong.waitForExistence(timeout: 3), "'목동'을 쳤는데 목동아이스링크가 제안되지 않는다")
            if mokdong.exists { mokdong.tap(); sleep(1) }
            dismissKeyboard()
            snap("V05-lesson-filled")
            _ = tapButton("저장"); sleep(2); _ = tapButton("닫기"); sleep(1)
        }

        // 2) B 링크장 경기
        tab("홈")
        if newRecord("정규게임 리뷰") {
            _ = tapText("실내 링크"); sleep(1)
            if let rink = formField("링크장 이름") {
                rink.tap(); sleep(1); snap("V06-rink-field-focused-recent")   // 비워 둔 채 눌렀을 때 최근 링크장이 나오나
                rink.typeText("태릉"); sleep(2); snap("V07-rink-suggest-taereung")
            }
            let taereung = app.buttons.matching(NSPredicate(format: "label CONTAINS '태릉국제스케이트장'")).firstMatch
            if taereung.waitForExistence(timeout: 3) { taereung.tap(); sleep(1) }
            dismissKeyboard()
            snap("V08-game-filled")
            _ = tapButton("저장"); sleep(2)
            if app.alerts.firstMatch.exists { snap("V08b-save-blocked"); app.alerts.buttons.firstMatch.tap() }
            _ = tapButton("닫기"); sleep(1)
        }

        // 3) 세 번째: 자유 연습. 지난 링크장이 미리 채워지나, 바꾸기 쉬운가
        tab("홈")
        if newRecord("자유 연습") {
            snap("V09-free-prefilled-rink")
            app.swipeUp(); snap("V10-free-place-section")
            _ = tapButton("닫기"); sleep(1)
        }

        // 4) 성장: 어디서 탔어요?
        tab("성장"); sleep(1)
        for _ in 0..<3 { app.swipeUp() }
        snap("V11-growth-where")
        for _ in 0..<2 { app.swipeUp() }
        snap("V12-growth-where-more")

        // 5) 기록 검색: 링크장 이름
        tab("기록"); sleep(1)
        app.swipeDown()
        let field = app.searchFields.firstMatch
        if field.waitForExistence(timeout: 3) { field.tap(); sleep(1); if app.keyboards.firstMatch.exists { field.typeText("태릉") }; sleep(1); snap("V13-diary-search-rink") }

        // 6) 링크장 찾기: 내 링크장 목록
        tab("훈련"); sleep(1)
        if tapText("링크장 찾기") { sleep(2); snap("V14-rink-finder"); if tapText("목동아이스링크") { sleep(1); snap("V15-rink-detail") } }
    }

    /// 키보드가 떠 있으면 닫는다(다른 칸을 눌러도 먼저 칸이 키보드를 붙들고 있으면 글자가 안 들어간다).
    private func dismissKeyboard() {
        let kb = app.keyboards.firstMatch
        guard kb.exists else { return }
        // 키 이름으로 찾는다. 위치(마지막 키)로 찾으면 한글 키보드에선 마이크를 눌러 안 닫혔다.
        // 앱이 키보드 위에 두는 '키보드 닫기'를 먼저 누른다(기록 화면). 없으면 키보드 키 이름으로.
        let close = app.buttons["키보드 닫기"]
        if close.exists && close.isHittable { close.tap(); sleep(1) }
        let names = ["완료", "Done", "done", "확인", "return", "Return", "리턴", "이동", "다음"]
        let key = kb.buttons.matching(NSPredicate(format: "label IN %@ OR identifier IN %@", names, names)).firstMatch
        if kb.exists && key.exists { key.tap(); sleep(1) }
        // 그래도 남아 있으면(여러 줄 칸의 리턴은 줄바꿈만 한다) 키보드 위쪽 빈 곳을 아래로 끌어 내린다.
        if kb.exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
            sleep(1)
        }
        XCTAssertFalse(kb.exists, "키보드를 닫지 못했다")
    }

    /// 칸을 찾아 누르고, 키보드가 붙은 걸 확인한 뒤 쓴다.
    private func typeInto(_ placeholder: String, _ text: String) {
        // 다른 칸의 키보드(와 그 위 '키보드 닫기' 줄)가 이 칸을 가리면 누른 게 그 줄에 떨어진다. 먼저 닫는다.
        if app.keyboards.firstMatch.exists { dismissKeyboard() }
        // 칸을 못 찾으면 조용히 넘어가지 않는다(예전엔 그냥 return 해서 안 쓴 채로 다음 단계로 갔다).
        guard let f = formField(placeholder) else { XCTFail("'\(placeholder)' 칸이 없다"); return }
        f.tap()
        guard app.keyboards.firstMatch.waitForExistence(timeout: 2) else { XCTFail("'\(placeholder)' 칸을 눌러도 키보드가 안 뜬다"); return }
        f.typeText(text)
    }

    // MARK: 코치·감독: 명단 붙여 넣기 → 매주 반복 일정 → 지난 경기 라인업 가져오기

    // 테스트 계층: E2E — 코치: 명단에서 팀원마다 지난 일정 출석이 보인다(예시 데이터: 지난 경기 3번, 도윤은 2번 불참).
    func test_coach_attendance_rate() {
        relaunch(with: "-ui-demo")
        openTeam()
        XCTAssertNotNil(find("출석 3/3"), "명단에 출석률이 안 보인다")
        let minsu = app.buttons.matching(NSPredicate(format: "label CONTAINS '민수' AND label CONTAINS '출석 3/3'")).firstMatch
        XCTAssertTrue(minsu.exists, "민수 줄에 출석 3/3 이 없다")
        let doyun = app.buttons.matching(NSPredicate(format: "label CONTAINS '도윤' AND label CONTAINS '출석 1/3'")).firstMatch
        if !doyun.exists { _ = find("도윤") }
        XCTAssertTrue(doyun.exists, "도윤 줄에 출석 1/3 이 없다")
        snap("coach-attendance")
    }

    // 테스트 계층: E2E — 코치: 팀 일정에서 연 점수판은 득점자를 명단에서 고르고, 끝내면 일정에 골이 남는다.
    func test_scoreboard_pick_scorer_from_roster() {
        relaunch(with: "-ui-demo")
        openTeam()
        guard let ev = find("강남 베어스") else { XCTFail("예시 일정이 없다"); return }
        ev.tap(); sleep(1)
        guard let open = find("점수판 열기") else { XCTFail("일정에 점수판 열기가 없다"); return }
        open.tap()
        XCTAssertTrue(tapButton("경기 시작"), "경기 시작 버튼이 없다"); sleep(1)
        let us = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '우리 '")).firstMatch
        XCTAssertTrue(us.waitForExistence(timeout: 5) && us.isHittable, "우리 점수 칸을 누를 수 없다")
        us.tap()
        let minsu = app.buttons["득점 민수"]
        XCTAssertTrue(minsu.waitForExistence(timeout: 3), "가로에서 명단으로 득점자를 고를 수 없다")
        snap("scorer-1-landscape-pick")
        minsu.tap()
        us.tap()
        let jihun = app.buttons["득점 지훈"]
        XCTAssertTrue(jihun.waitForExistence(timeout: 3), "두 번째 골에서도 명단이 안 뜬다")
        jihun.tap()
        us.tap()
        XCTAssertTrue(app.buttons["득점 민수"].waitForExistence(timeout: 3)); app.buttons["득점 민수"].tap()
        XCTAssertTrue(tapButton("세로로 보기"))
        XCTAssertNotNil(find("득점 민수 2 · 지훈 1", swipes: 0), "세로 점수판에 득점자 합계가 없다")
        snap("scorer-2-portrait")

        XCTAssertTrue(tapButton("끝내고 기록하기"))
        let confirm = app.buttons["네, 끝내기"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3)); confirm.tap(); sleep(2)
        // 경기 리뷰는 저장하지 않고 닫아도 골은 일정에 남는다.
        tapButton("닫기"); sleep(1)
        for t in ["기록하지 않고 닫기", "나가기", "저장하지 않고 닫기", "버리기"] where app.buttons[t].exists { app.buttons[t].tap(); break }
        sleep(1)
        XCTAssertNotNil(find("민수 2골"), "일정 화면에 득점자가 안 남았다")
        snap("scorer-3-event")
    }

    func test_coach_roster_repeat_lineup() {
        openTeam()
        guard let name = formField("팀 이름 (예: 목동 펭귄스)") else { XCTFail("팀 이름 칸이 없다"); return }
        name.tap(); name.typeText("코치 팀")
        XCTAssertTrue(tapButton("만들기"))

        // 1) 명단 붙여 넣기(4명, 번호·포지션)
        XCTAssertTrue(tapText("명단 붙여 넣기"), "명단 붙여 넣기 버튼이 없다")
        let box = app.textViews["명단 칸"].exists ? app.textViews["명단 칸"] : app.textFields["명단 칸"]
        XCTAssertTrue(box.waitForExistence(timeout: 3), "명단 칸이 없다")
        box.tap(); box.typeText("9 민수\n17 지훈 D\n30 골리킴 G\n현우")
        snap("coach-1-roster-paste")
        let add = app.buttons["4명 추가"]
        XCTAssertTrue(add.waitForExistence(timeout: 3), "4명을 읽지 못했다")
        add.tap(); sleep(1)
        XCTAssertNotNil(find("골리킴"), "붙여 넣은 명단이 팀에 없다")

        // 2) 4주 동안 매주 반복 일정
        XCTAssertTrue(tapText("일정 추가"), "일정 추가 버튼이 없다")
        let inc = app.steppers.matching(NSPredicate(format: "label CONTAINS '반복'")).firstMatch.buttons.element(boundBy: 1)
        XCTAssertTrue(inc.waitForExistence(timeout: 3), "반복 칸이 없다")
        for _ in 0..<3 { inc.tap() }
        XCTAssertNotNil(find("4주 동안 매주 반복", swipes: 0), "반복 주 수가 안 바뀐다")
        snap("coach-2-repeat")
        XCTAssertTrue(tapButton("저장")); sleep(1)
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS '정규게임'"))
        XCTAssertGreaterThanOrEqual(rows.count, 4, "4주 반복했는데 일정이 \(rows.count)개다")
        snap("coach-3-events")

        // 3) 첫 일정 라인업에 한 명 넣고, 둘째 일정에서 '지난 경기 라인업 가져오기'
        rows.element(boundBy: 0).tap(); sleep(1)
        XCTAssertTrue(tapText("라인업 짜기"), "라인업 짜기 버튼이 없다")
        XCTAssertTrue(tapText("비어 있음"), "라인업 칸이 없다")
        XCTAssertTrue(tapText("민수"), "라인업에 고를 팀원이 없다")
        XCTAssertTrue(tapButton("저장")); sleep(1)
        back(); sleep(1)
        rows.element(boundBy: 1).tap(); sleep(1)
        XCTAssertTrue(tapText("라인업 짜기"))
        XCTAssertTrue(tapText("지난 경기 라인업 가져오기"), "둘째 일정에 지난 라인업 가져오기가 없다")
        // 민수는 포워드 1라인(화면 맨 위)에 들어간다. 버튼은 맨 아래라 위로 올려서 본다.
        for _ in 0..<3 { app.swipeDown() }
        XCTAssertNotNil(find("민수", swipes: 0), "가져온 라인업에 민수가 없다")
        snap("coach-4-lineup-carried")
    }

    // MARK: 시작 화면: 켜자마자 로딩 그림이 보이고, 안 눌러도 잠시 뒤 홈으로, 누르면 바로 홈으로
    // 테스트 계층: E2E — 실제 앱을 시작 화면부터 띄워 '기다리면 넘어감, 누르면 바로 넘어감'을 본다.
    // 심사 2.1(a)(빌드 159): 누를 때까지 멈춰 있던 시작 화면을 '시작 후 더 진행되지 않음'으로 봤다.

    func test_splash_moves_on_by_itself() {
        // 실제는 3초. 시험은 앱이 뜨는 데만 3초 넘게 걸려 시작 화면을 보기도 전에 넘어가므로 10초로 늘려 본다.
        launchWithSplash(seconds: 10)
        let splash = app.descendants(matching: .any)["splash"]
        XCTAssertTrue(splash.waitForExistence(timeout: 5), "시작 화면이 안 보인다")
        XCTAssertTrue(splash.waitForNonExistence(timeout: 15), "안 누르면 시작 화면에서 넘어가지 않는다")
        XCTAssertTrue(tapButton("설정"), "시작 화면이 사라진 뒤 홈을 누를 수 없다")
    }

    func test_splash_then_home() {
        launchWithSplash(seconds: 60)
        let splash = app.descendants(matching: .any)["splash"]
        XCTAssertTrue(splash.waitForExistence(timeout: 5), "시작 화면이 안 보인다")
        snap("splash-1-start")
        splash.tap()
        XCTAssertTrue(splash.waitForNonExistence(timeout: 1.5), "시작 화면을 눌러도 안 넘어간다")
        snap("splash-2-home")
        XCTAssertTrue(tapButton("설정"), "시작 화면이 사라진 뒤 홈을 누를 수 없다")
    }

    // MARK: 오른쪽 위 버튼 묶음: 다섯 탭에서 크기가 같아야 한다(아이콘마다 폭이 달라 들쭉날쭉했다)

    func test_top_right_bar_same_size_on_every_tab() {
        var widths: [String: CGFloat] = [:]
        for t in ["기록", "훈련", "홈", "성장", "락커"] {
            tab(t); sleep(1)
            let plus = app.buttons["새 기록"].firstMatch
            XCTAssertTrue(plus.waitForExistence(timeout: 3), "\(t) 탭에 (+)가 없다")
            // 묶음 = (+)와 그 오른쪽 버튼(탭마다 다른 것). (+) 왼쪽 끝부터 가장 오른쪽 버튼 끝까지가 묶음 폭.
            // (처음엔 (+) 왼쪽을 찾아 늘 (+) 폭만 재서, 고치기 전에도 통과했다.)
            let right = app.navigationBars.buttons.allElementsBoundByIndex
                .filter { $0.frame.minX >= plus.frame.maxX - 1 }
                .max { $0.frame.maxX < $1.frame.maxX }
            XCTAssertNotNil(right, "\(t) 탭에 (+) 오른쪽 버튼이 없다")
            let w = (right?.frame.maxX ?? plus.frame.maxX) - plus.frame.minX
            widths[t] = w
            snap("bar-\(t)")
        }
        print("bar widths", widths)
        let ws = widths.values
        XCTAssertLessThanOrEqual((ws.max() ?? 0) - (ws.min() ?? 0), 2, "탭마다 오른쪽 위 묶음 폭이 다르다: \(widths)")
    }

    // MARK: 훈련 > 연습의 '다음 목표' 카드에서 '드릴로 가기' → 드릴 갈래가 열린다

    // 테스트 계층: E2E — 같은 탭 안에서 갈래 바꾸기 요청이 사라지지 않는지(버그 재현)
    func test_practice_go_to_drill_button() {
        relaunch(with: "-ui-demo")
        tab("훈련"); branch("연습")
        guard let go = find("드릴로 가기") else { XCTFail("다음 목표 카드의 드릴로 가기가 없다"); return }
        go.tap(); sleep(2)
        let seg = app.segmentedControls.buttons["드릴"]
        XCTAssertTrue(seg.isSelected, "드릴로 가기를 눌러도 드릴 갈래가 안 열린다")
        XCTAssertNotNil(find("내 루틴", swipes: 2), "드릴 갈래 내용(내 루틴)이 안 보인다")
        snap("practice-go-drill")
    }

    // MARK: 입문 전(하린이) 따라가기: 아직 얼음에 서 본 적 없는 사람이 처음 깔고 둘러본다

    // 테스트 계층: E2E — 화면 캡처로 첫인상·흐름을 보는 둘러보기(판정은 사람이 캡처로)
    // 테스트 계층: E2E — '하키 배워 보고 싶어요' → 홈이 첫 빙판까지로 바뀌고, 단계·장비·뭐할까·락커가 이어진다
    // 테스트 계층: E2E — 입문: '처음 탄 날 남기기'는 첫날 질문만 있는 기록을 열고, 저장하면 입문 안내가 끝나고 기록에 '처음 탄 날'이 남는다.
    func test_prestarter_first_skate_record() {
        guard let pick = find("하키 배워 보고 싶어요", swipes: 2) else { XCTFail("입문 전 선택지가 없다"); return }
        pick.tap(); sleep(1)
        guard let row = find("처음 탄 날 남기기, 기록하기", swipes: 4) else { XCTFail("처음 탄 날 단계가 없다"); return }
        row.tap(); sleep(1)
        XCTAssertNotNil(find("오늘 해 본 것", swipes: 0), "첫날 기록 화면이 아니다(일반 기록 화면이 열렸다)")
        XCTAssertNil(find("상대 팀", swipes: 0), "첫날 기록에 경기 칸이 있다")
        guard let glide = find("앞으로 밀고 가기, 아직", swipes: 2) else { XCTFail("해 본 것 체크가 없다"); return }
        glide.tap()
        XCTAssertNotNil(find("앞으로 밀고 가기, 해 봤어요", swipes: 0), "해 본 것 체크가 안 된다")
        let inc = app.steppers.matching(NSPredicate(format: "label CONTAINS '넘어진'")).firstMatch.buttons.element(boundBy: 1)
        if !inc.exists { _ = find("넘어진", swipes: 3) }
        XCTAssertTrue(inc.waitForExistence(timeout: 3), "넘어진 횟수 칸이 없다")
        // 바로 이어 두 번 누르면 두 번째가 씹혀 1로 저장될 때가 있었다(앱은 보인 값대로 저장). 한 번씩 확인하며 누른다.
        for n in 1...2 {
            inc.tap()
            let shown = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "넘어진 횟수 \(n)")).firstMatch
            XCTAssertTrue(shown.waitForExistence(timeout: 3), "넘어진 횟수가 \(n)이 안 됐다")
        }
        snap("FS1-first-skate-editor")
        XCTAssertTrue(tapButton("저장"))
        sleep(2)
        app.swipeDown(); app.swipeDown()
        XCTAssertNil(find("첫 빙판까지", swipes: 0), "처음 탄 날을 저장했는데 입문 안내가 그대로다")
        snap("FS2-home-after")
        tab("기록")
        // (예전엔 '2번 넘어졌어요' ?? '처음 탄 날' 이라 제목만 있으면 통과했다. 넘어진 횟수는 상세에서 꼭 본다.)
        guard let rec = find("처음 탄 날", swipes: 3) else { XCTFail("기록 탭에 처음 탄 날 기록이 없다"); return }
        rec.tap(); sleep(1)
        XCTAssertTrue(app.navigationBars["처음 탄 날"].waitForExistence(timeout: 3), "기록 화면 제목이 '처음 탄 날'이 아니다")
        XCTAssertNotNil(find("2번 넘어졌어요", swipes: 3), "넘어진 횟수(2번)가 기록에 안 남았다")
        XCTAssertNotNil(find("넘어졌다 혼자 일어나기", swipes: 3), "다음 목표가 못 해 본 것으로 안 채워졌다")
        snap("FS3-detail")
    }

    // 테스트 계층: E2E — 기록이 하나도 없을 때 성장 탭: 빈 카드 대신 '예시' 표가 달린 미리보기, 입문 전이면 처음 탄 날로 바로 간다.
    func test_growth_empty_preview() {
        guard let pick = find("하키 배워 보고 싶어요", swipes: 2) else { XCTFail("입문 전 선택지가 없다"); return }
        pick.tap(); sleep(1)
        tab("성장")
        XCTAssertNotNil(find("기록이 쌓이면 이렇게 보여요", swipes: 0), "빈 성장 탭에 미리보기가 없다")
        XCTAssertNotNil(find("예시", swipes: 0), "미리보기에 '예시' 표가 없다")
        XCTAssertNil(find("하키 활동, 늘고 있어요?", swipes: 0), "기록이 없는데 빈 추세 카드가 보인다")
        snap("G1-growth-preview")
        guard let go = find("처음 탄 날 남기러 가기", swipes: 2) else { XCTFail("입문 전 미리보기에 처음 탄 날 버튼이 없다"); return }
        go.tap(); sleep(1)
        XCTAssertNotNil(find("오늘 해 본 것", swipes: 0), "미리보기 버튼이 처음 탄 날 기록을 열지 않는다")
    }

    func test_prestarter_first_ice_mode() {
        guard let pick = find("하키 배워 보고 싶어요", swipes: 2) else { XCTFail("입문 전 선택지가 없다"); return }
        pick.tap(); sleep(1)
        app.swipeDown(); app.swipeDown()
        XCTAssertNotNil(find("첫 빙판까지", swipes: 1), "홈에 첫 빙판까지 카드가 없다")
        XCTAssertNotNil(find("하키, 같이 시작해요", swipes: 0), "입문 전 인사말이 아니다")
        snap("F01-home-intro")
        XCTAssertNil(find("이번 주 하키", swipes: 4), "입문 전인데 이번 주 하키 0회 카드가 보인다")
        XCTAssertNil(find("이달의 퀘스트", swipes: 0), "입문 전인데 퀘스트가 보인다")
        XCTAssertNil(find("바로 기록하기", swipes: 0), "입문 전인데 바로 기록하기(경기 리뷰 등)가 보인다")
        app.swipeDown(); app.swipeDown(); app.swipeDown(); app.swipeDown()
        // 장비 알아보기 → 처음 장비
        guard let gearRow = find("장비 알아보기, 처음 장비 보기", swipes: 2) else { XCTFail("장비 단계가 없다"); return }
        gearRow.tap(); sleep(1)
        XCTAssertNotNil(find("먼저 사면 좋아요", swipes: 0), "처음 장비 화면이 안 열렸다")
        snap("F02-starter-gear")
        XCTAssertNotNil(find("하키 장갑, 아직", swipes: 0)); find("하키 장갑, 아직", swipes: 0)?.tap()
        XCTAssertNotNil(find("하키 장갑, 준비됨", swipes: 0), "장비 준비 체크가 안 된다")
        back(); sleep(1)
        XCTAssertNotNil(find("1/5", swipes: 2), "가 본 단계가 체크되지 않았다")
        // 뭐할까: 집 드릴이 먼저, 몸 상태는 없다
        app.swipeDown(); app.swipeDown()
        if let what = find("뭐 할까", swipes: 0) {
            what.tap(); sleep(1)
            XCTAssertNotNil(find("드릴 하나: 스틱핸들링 볼 (집)", swipes: 0), "입문 전 뭐할까 첫 카드가 집 드릴이 아니다")
            XCTAssertNil(find("시간이 얼마나 있어요?", swipes: 0), "입문 전인데 시간 고르기 카드가 있다")
            XCTAssertNil(find("오늘 몸 상태 남기기", swipes: 3), "입문 전인데 몸 상태 카드가 있다")
            snap("F03-whatnow")
            back()
        } else { XCTFail("뭐할까 바로 가기가 없다") }
        // 락커: 처음 장비 카드
        tab("락커")
        XCTAssertNotNil(find("처음 장비, 뭐부터?", swipes: 0), "락커에 처음 장비 카드가 없다")
        snap("F04-locker")
    }

    func test_prestarter_walkthrough() {
        guard let pick = find("하키 배워 보고 싶어요", swipes: 2) else { XCTFail("홈에 '하키 배워 보고 싶어요'가 없다"); return }
        pick.tap(); sleep(1); app.swipeDown(); app.swipeDown()
        XCTAssertNotNil(find("첫 빙판까지", swipes: 2), "입문 준비를 골랐는데 첫 빙판까지 안내가 없다")
        snap("P01-home")
        app.swipeUp(); snap("P02-home-2"); app.swipeUp(); snap("P03-home-3")
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        if let what = find("뭐 할까", swipes: 0) { what.tap(); sleep(1); snap("P04-whatnow"); app.swipeUp(); snap("P05-whatnow-2"); back() }
        tab("훈련"); snap("P06-training-practice")
        branch("경기"); snap("P07-training-game")
        branch("드릴"); snap("P08-training-drill"); app.swipeUp(); snap("P09-training-drill-2")
        if tapText("기술 도감") { sleep(1); snap("P10-skill-guide"); app.swipeUp(); snap("P11-skill-guide-2"); back() }
        if let rules = find("규칙·전술") { rules.tap(); sleep(1); snap("P12-rules"); app.swipeUp(); snap("P13-rules-2"); back() }
        if let rinks = find("링크장 찾기") { rinks.tap(); sleep(2); snap("P14-rink-finder"); back() }
        tab("성장"); snap("P15-growth")
        tab("락커"); snap("P16-locker")
        if tapButton("문 열기") { sleep(2); snap("P17-locker-open") }
        tab("기록"); snap("P18-diary")
        tab("홈")
        if app.buttons["새 기록"].exists { app.buttons["새 기록"].tap(); sleep(1); snap("P19-plus-menu") }
    }

    // MARK: 데일리 기록 모드: 하키 없이 일기·컨디션으로 쓰다가 언제든 하키 일기로 돌아온다

    // 테스트 계층: E2E — 빈 앱에서 홈 첫 질문의 '일기·컨디션으로 쓸래요'를 고르면 하단 탭이 컨디션·나로 바뀌고(훈련·락커 없음),
    // (+) 메뉴엔 하루 일기만 있고 경기 점수판은 없다. 나 탭에서 '하키 일기'로 되돌리면 훈련 탭이 돌아온다.
    func test_daily_mode_switch() {
        guard let pick = find("일기·컨디션으로 쓸래요", swipes: 2) else { XCTFail("홈 첫 질문에 데일리 기록 선택지가 없다"); return }
        pick.tap(); sleep(1)
        XCTAssertTrue(app.buttons["tab-컨디션"].waitForExistence(timeout: 5), "데일리 기록인데 컨디션 탭이 없다")
        XCTAssertTrue(app.buttons["tab-나"].waitForExistence(timeout: 5), "데일리 기록인데 나 탭이 없다")
        XCTAssertFalse(app.buttons["tab-훈련"].exists, "데일리 기록인데 훈련 탭이 남아 있다")
        XCTAssertFalse(app.buttons["tab-락커"].exists, "데일리 기록인데 락커 탭이 남아 있다")
        XCTAssertNil(find("마하다를 어떻게 쓸까요?", swipes: 0), "데일리 기록을 골랐는데 첫 질문이 또 나온다")
        XCTAssertNotNil(find("오늘 하루 어땠어요?", swipes: 0), "데일리 기록 인사말이 아니다")
        snap("D01-daily-home")

        XCTAssertTrue(tapVisible("새 기록"), "새 기록 버튼이 없다"); sleep(1)
        XCTAssertTrue(app.buttons["하루 일기"].waitForExistence(timeout: 3), "(+) 메뉴에 하루 일기가 없다")
        XCTAssertFalse(app.buttons["경기 점수판"].exists, "데일리 기록인데 (+) 메뉴에 경기 점수판이 있다")
        XCTAssertFalse(app.buttons["수업 기록"].exists, "데일리 기록인데 (+) 메뉴에 수업 기록이 있다")
        snap("D02-daily-plus-menu")
        if !tapButton("취소") { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap() }
        sleep(1)

        // 민트(몸과 하루) 색이 칠해진 컨디션 탭: 몸 상태 하나 고르고 캡처.
        tab("컨디션")
        if let three = find("몸 상태 보통", swipes: 2) { three.tap(); sleep(1) }
        snap("D02b-daily-condition")
        app.swipeUp(); snap("D02c-daily-condition-2")

        tab("나")
        guard let hockey = find("하키 일기", swipes: 3) else { XCTFail("나 탭에 쓰는 방식 고르기가 없다"); return }
        snap("D03-me-tab")
        hockey.tap(); sleep(1)
        XCTAssertTrue(app.buttons["tab-훈련"].waitForExistence(timeout: 5), "하키 일기로 돌렸는데 훈련 탭이 안 돌아왔다")
        XCTAssertTrue(app.buttons["tab-락커"].exists, "하키 일기로 돌렸는데 락커 탭이 안 돌아왔다")
        XCTAssertFalse(app.buttons["tab-나"].exists, "하키 일기로 돌렸는데 나 탭이 남아 있다")
        tab("훈련")
        snap("D04-back-to-hockey")
    }

    // MARK: 첫 화면 질문: 시작 화면 → 쓰는 방식 → 언제 시작 · 얼마나 자주 · 실력 → 홈, 답은 설정에 남는다

    /// 첫 화면 질문을 끄지 않고 다시 띄운다(splash: 시작 화면도 거칠지).
    private func launchWithOnboarding(splash: Bool) {
        app.terminate()
        app.launchArguments.removeAll { $0 == "-skipOnboarding" || (splash && $0 == "-skipSplash") }
        // 시작 화면을 거치는 시험은 저절로 넘어가기 전에 누를 수 있게 시간을 늘린다.
        if splash { app.launchArguments += ["-splashSeconds", "60"] }
        app.launch()
    }

    /// 시작 화면부터 띄운다. seconds: 저절로 넘어가기까지(실제 앱은 3초).
    private func launchWithSplash(seconds: Int) {
        app.terminate()
        app.launchArguments.removeAll { $0 == "-skipSplash" }
        app.launchArguments += ["-splashSeconds", "\(seconds)"]
        app.launch()
    }

    /// 첫 화면의 고르는 버튼. 접근성 이름이 "제목, 설명"이라 앞부분으로 찾는다.
    /// 뒤에 깔린 홈 첫 카드에 같은 이름 버튼이 있어 첫 화면 표시(onboarding-option)가 붙은 것만 고른다.
    private func pickOnboarding(_ title: String) -> Bool {
        let b = app.buttons.matching(NSPredicate(format: "identifier == 'onboarding-option' AND label BEGINSWITH %@", title)).firstMatch
        guard b.waitForExistence(timeout: 5) else { return false }
        b.tap(); sleep(1); return true
    }

    /// 마지막 안내(Apple 건강 앱)를 닫고 홈으로 간다.
    private func startMahada() {
        let b = app.buttons["onboarding-done"]
        XCTAssertTrue(b.waitForExistence(timeout: 5), "마하다 시작하기 버튼이 없다")
        b.tap(); sleep(1)
    }

    // 테스트 계층: E2E — 시작 화면을 누르면 첫 질문이 나오고, 하키를 고르면 세 질문(시작·횟수·실력)을 버튼으로 받는다.
    // 마지막으로 생리 주기 칸을 보일지 묻는다(성별은 묻지 않는다). 숨기기를 고르면 설정의 '생리 주기 칸 보이기'가 꺼져 있다.
    // 끝나면 홈의 첫 질문 카드는 안 나오고, 설정에 고른 횟수·구력·실력이 보인다.
    func test_onboarding_hockey_answers_show_in_settings() {
        launchWithOnboarding(splash: true)
        let splash = app.descendants(matching: .any)["splash"]
        XCTAssertTrue(splash.waitForExistence(timeout: 5), "시작 화면이 안 보인다")
        splash.tap()
        XCTAssertTrue(app.staticTexts["onboarding-question"].waitForExistence(timeout: 5), "시작 화면 다음에 첫 질문이 안 나온다")
        XCTAssertEqual(app.staticTexts["onboarding-question"].label, "마하다를 어떻게 쓸까요?")
        snap("onboarding-1-mode")
        XCTAssertTrue(pickOnboarding("하키 하고 있어요"), "하키 하고 있어요 버튼이 없다")
        XCTAssertTrue(app.staticTexts["하키는 언제 처음 시작했나요?"].waitForExistence(timeout: 3), "언제 시작 질문이 없다")
        snap("onboarding-2-start")
        XCTAssertTrue(pickOnboarding("1~2년 전에 시작했어요"))
        XCTAssertTrue(app.staticTexts["하키를 얼마나 자주 하나요?"].waitForExistence(timeout: 3), "횟수 질문이 없다")
        snap("onboarding-3-frequency")
        XCTAssertTrue(pickOnboarding("일주일에 1~2번"))
        XCTAssertTrue(app.staticTexts["스스로 보기에 실력은 어느 정도예요?"].waitForExistence(timeout: 3), "실력 질문이 없다")
        snap("onboarding-4-level")
        XCTAssertTrue(pickOnboarding("중급"))
        XCTAssertTrue(app.staticTexts["생리 주기 칸을 보여 드릴까요?"].waitForExistence(timeout: 3), "실력 다음에 생리 주기 질문이 없다")
        snap("onboarding-4b-cycle")
        XCTAssertTrue(pickOnboarding("생리 주기 칸 숨기기"), "생리 주기 칸 숨기기 버튼이 없다")
        // 심사 2.5.1(12-17): 건강 앱을 쓴다는 것이 첫 화면에서 보여야 한다. 한글을 모르는 사람도 알게 영어 이름을 같이 적는다.
        XCTAssertTrue(app.staticTexts["onboarding-question"].waitForExistence(timeout: 3), "마지막 안내가 없다")
        XCTAssertTrue(app.staticTexts["onboarding-question"].label.contains("Apple Health"), "첫 화면에 Apple 건강 앱 안내가 없다")
        for item in ["수면", "심박수", "운동"] { XCTAssertTrue(app.staticTexts[item].exists, "건강 앱에서 읽는 \(item) 안내가 없다") }
        snap("onboarding-4c-health")
        startMahada()
        XCTAssertTrue(app.staticTexts["onboarding-question"].waitForNonExistence(timeout: 3), "다 골랐는데 첫 화면이 안 닫힌다")
        XCTAssertNil(find("마하다를 어떻게 쓸까요?", swipes: 1), "다 답했는데 홈에 첫 질문 카드가 또 나온다")
        XCTAssertTrue(tapButton("설정"), "홈에 설정 버튼이 없다")
        XCTAssertNotNil(find("일주일에 1~2번", swipes: 3), "설정에 고른 횟수가 없다")
        XCTAssertNotNil(find("구력 약 1년", swipes: 2), "설정에 구력이 없다")
        XCTAssertNotNil(find("중급", swipes: 2), "설정에 고른 실력이 없다")
        snap("onboarding-5-settings")
        // 처음에 숨기기를 골랐으니 꺼져 있다. 설정에서 다시 켤 수 있다.
        let cycle = app.switches["cycle-feature"].firstMatch
        for _ in 0..<6 where !(cycle.exists && cycle.isHittable) { app.swipeDown() }
        XCTAssertTrue(cycle.waitForExistence(timeout: 3), "설정에 생리 주기 칸 보이기 스위치가 없다")
        XCTAssertEqual(cycle.value as? String, "0", "처음에 숨기기를 골랐는데 설정 스위치가 켜져 있다")
        cycle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); sleep(1)
        XCTAssertEqual(cycle.value as? String, "1", "설정에서 생리 주기 칸을 다시 켤 수 없다")
        // 켠 자리에서 다음 할 일이 보여야 한다(빌드 141: 켜도 아무것도 안 보여 반영이 안 된 줄 알았다).
        // 시뮬레이터는 Apple 건강 연결 전이라 연결 안내가 나온다.
        XCTAssertNotNil(find("Apple 건강을 연결하면", swipes: 2), "생리 주기 칸을 켰는데 다음에 무엇을 하면 보이는지 안내가 없다")
        snap("onboarding-6-cycle-setting")
    }

    // 테스트 계층: E2E — 고른 실력에 따라 홈이 눈에 띄게 달라진다(레벨 표시·추천 카드·바로 기록하기 순서).
    // 예전엔 레벨을 바꿔도 홈이 똑같았다. 고수와 초급으로 각각 들어가 서로 다른 것이 보이는지 본다.
    func test_level_changes_home() {
        func onboard(_ level: String) {
            launchWithOnboarding(splash: false)
            XCTAssertTrue(pickOnboarding("하키 하고 있어요"))
            XCTAssertTrue(pickOnboarding("5년도 더 전에 시작했어요"))
            XCTAssertTrue(pickOnboarding("일주일에 3번 이상"))
            XCTAssertTrue(pickOnboarding(level), "\(level) 버튼이 없다")
            XCTAssertTrue(pickOnboarding("생리 주기 칸 숨기기"), "실력 다음에 생리 주기 질문이 없다")
            startMahada()
            XCTAssertTrue(app.staticTexts["onboarding-question"].waitForNonExistence(timeout: 3))
        }
        onboard("고수")
        let badge = app.buttons["home-level-badge"]
        XCTAssertTrue(badge.waitForExistence(timeout: 5), "홈 인사말 아래 레벨 표시가 없다")
        XCTAssertTrue(badge.label.contains("고수"), "레벨 표시에 고수가 없다: \(badge.label)")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS '점수판'")).firstMatch.exists, "고수인데 바로 기록하기에 점수판이 없다")
        XCTAssertNotNil(find("고수 추천"), "고수 추천 카드가 없다")
        XCTAssertNotNil(find("경기당 포인트", swipes: 1), "고수 추천 카드에 경기 기록 요약이 없다")
        snap("level-home-expert")

        // 초급은 기록 방식 '레벨에 맞춤'이 간단이라 홈이 한 화면 요약판이 된다(12-08). 레벨은 위 알약에 보이고,
        // 레벨 추천 카드는 요약판에 없다(훈련 탭에 있다). 바로 기록하기 순서는 레벨을 따른다.
        onboard("초급")
        XCTAssertTrue(app.buttons["dash-week"].waitForExistence(timeout: 5), "초급 홈이 간단 요약판이 아니다")
        let starterBadge = app.buttons["home-level-badge"]
        XCTAssertTrue(starterBadge.exists && starterBadge.label.contains("초급"), "요약판에 레벨 표시가 없다")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS '점수판'")).firstMatch.exists, "초급인데 점수판이 앞에 있다")
        XCTAssertNil(find("초급 추천", swipes: 0), "간단 요약판에 레벨 추천 카드가 남아 있다")
        snap("level-home-starter")
    }

    // 테스트 계층: E2E — 일기·컨디션을 고르면 하키 질문 없이 생리 주기 질문만 하고 데일리 기록 홈. '나중에 할게요'는 홈 첫 카드로 다시 묻는다.
    func test_onboarding_daily_skips_hockey_questions() {
        launchWithOnboarding(splash: false)
        XCTAssertTrue(pickOnboarding("일기·컨디션으로 쓸래요"), "일기·컨디션 버튼이 없다")
        XCTAssertFalse(app.staticTexts["하키는 언제 처음 시작했나요?"].exists, "데일리 기록인데 하키 질문을 한다")
        XCTAssertTrue(app.staticTexts["생리 주기 칸을 보여 드릴까요?"].waitForExistence(timeout: 3), "데일리 기록인데 생리 주기 질문이 없다")
        XCTAssertTrue(pickOnboarding("생리 주기 칸 보이기"), "생리 주기 칸 보이기 버튼이 없다")
        startMahada()
        XCTAssertTrue(app.buttons["tab-컨디션"].waitForExistence(timeout: 5), "데일리 기록인데 컨디션 탭이 없다")
        XCTAssertFalse(app.buttons["tab-훈련"].exists, "데일리 기록인데 훈련 탭이 남아 있다")

        launchWithOnboarding(splash: false)   // 시뮬레이터 시험은 띄울 때마다 설정이 처음으로 돌아간다
        let later = app.buttons["onboarding-later"]
        XCTAssertTrue(later.waitForExistence(timeout: 5), "나중에 할게요 버튼이 없다"); later.tap(); sleep(1)
        XCTAssertNotNil(find("하키를 하고 있다면 실력을 골라 주세요", swipes: 2), "건너뛰었는데 홈 첫 카드가 다시 묻지 않는다")
    }

    private func relaunch(with args: String...) {
        app.terminate()
        app.launchArguments += args
        app.launch()
        XCTAssertTrue(app.buttons["tab-홈"].waitForExistence(timeout: 15), "홈 탭이 보여야 한다")
    }

    // MARK: - 도우미 (ScreenTourTests와 같은 규칙)

    private func snap(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// 하단 바가 보일 때만 그 윗선 아래를 버린다(바 뒤를 누르면 탭이 대신 눌린다). 시트 안에서는 화면 끝까지 본다.
    private var barTop: CGFloat {
        let bar = app.buttons["tab-홈"]
        return bar.exists && bar.isHittable ? bar.frame.minY - 4 : app.frame.maxY
    }

    /// 글자가 들어간 보이는 요소를 찾는다. 안 보이면 조금씩 내려서 찾는다.
    private func find(_ text: String, swipes: Int = 8) -> XCUIElement? {
        let pred = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)
        for i in 0...swipes {
            for q in [app.buttons, app.cells, app.staticTexts, app.textFields, app.textViews] {
                let m = q.matching(pred)
                for j in 0..<min(m.count, 12) {
                    let e = m.element(boundBy: j)
                    if e.exists && e.isHittable && e.frame.maxY <= barTop { return e }
                }
            }
            if i < swipes { nudgeUp() }
        }
        return nil
    }

    @discardableResult
    private func tapText(_ text: String) -> Bool {
        guard let e = find(text) else { return false }
        e.tap(); sleep(1); return true
    }

    /// Form 안의 글칸. 화면 밖 칸은 늦게 만들어지므로 보일 때까지 내린다.
    /// 숨은 탭 스택에 같은 칸이 하나 더 있을 수 있어(팀 탭의 팀 이름 칸) firstMatch 대신 보이는 것을 고른다.
    private func formField(_ placeholder: String) -> XCUIElement? {
        for _ in 0..<8 {
            for q in [app.textFields, app.textViews] {
                let all = q.matching(NSPredicate(format: "placeholderValue == %@ OR label == %@ OR identifier == %@", placeholder, placeholder, placeholder))
                for i in 0..<min(all.count, 6) {
                    let f = all.element(boundBy: i)
                    if f.exists && f.isHittable { return f }
                }
            }
            nudgeUp()
        }
        return nil
    }

    private func nudgeUp() {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    @discardableResult
    private func newRecord(_ label: String) -> Bool {
        guard tapVisible("새 기록") else { return false }
        sleep(1)
        guard tapVisible(label) else { return false }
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

    /// 팀과 뭐할까는 하단 메뉴가 아니라 홈의 바로가기로 들어간다. 홈을 첫 화면으로 되돌린 뒤 누른다.
    private func openTeam() {
        tab("홈")
        XCTAssertTrue(tapButton("home-팀"), "홈에 팀 바로가기가 없다"); sleep(1)
    }

    private func openWhatNow() {
        tab("홈")
        XCTAssertTrue(tapButton("home-뭐할까"), "홈에 뭐할까 바로가기가 없다"); sleep(1)
    }

    private func tab(_ name: String) {
        let b = app.buttons["tab-\(name)"]
        XCTAssertTrue(b.waitForExistence(timeout: 5), "탭 \(name)이 없다")
        b.tap(); usleep(300_000); b.tap(); sleep(1)
    }

    private func branch(_ name: String) {
        let all = app.segmentedControls.buttons.matching(NSPredicate(format: "label == %@", name))
        _ = all.firstMatch.waitForExistence(timeout: 3)
        for attempt in 0..<3 {
            for i in 0..<min(all.count, 10) {
                let s = all.element(boundBy: i)
                if s.exists && s.isHittable { s.tap(); sleep(1); return }
            }
            // 훈련 탭이 전에 내려 둔 자리에 있으면 갈래 버튼이 화면 위로 숨는다. 위로 올려서 다시 찾는다.
            if attempt < 2 { app.swipeDown(); app.swipeDown() }
        }
        XCTFail("훈련 갈래 \(name)이 없다")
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

    /// 같은 라벨의 버튼이 숨은 탭 스택에도 있을 수 있다(팀 탭의 '만들기'). 보이는 것을 누른다.
    @discardableResult
    private func tapButton(_ label: String) -> Bool {
        let all = app.buttons.matching(NSPredicate(format: "label == %@ OR identifier == %@", label, label))
        _ = all.firstMatch.waitForExistence(timeout: 3)
        for i in 0..<min(all.count, 10) {
            let b = all.element(boundBy: i)
            if b.exists && b.isHittable { b.tap(); return true }
        }
        return false
    }
}
