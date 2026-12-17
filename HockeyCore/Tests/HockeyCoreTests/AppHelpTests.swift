// 테스트 계층: Unit — 앱 사용법이 지금 있는 기능을 빠뜨리지 않는지. 기능을 넣고 사용법을 안 고치면 여기서 잡는다.
import XCTest
@testable import HockeyCore

final class AppHelpTests: XCTestCase {
    private var all: String { AppHelp.sections.flatMap { [$0.title] + $0.items.flatMap { [$0.title, $0.body] } }.joined(separator: "\n") }

    func testCoversEveryFeatureAddedRecently() {
        for word in ["오늘 잘한 것 하나", "장비 정리", "슛 개수", "목표", "시간 재기", "돌아보기",
                     "저장 전에 묻기", "기록 알림", "알림함", "Garmin Connect", "고수", "엘리트", "추천", "생리 기간 보기", "챙김 알림", "지상 운동", "날씨", "영어 이름", "초성", "Apple Health", "같은 시간 기록"] {
            XCTAssertTrue(all.contains(word), "사용법에 '\(word)'가 없다")
        }
    }

    func testCoversEveryTab() {
        let titles = AppHelp.sections.map(\.title)
        for tab in ["홈", "훈련", "성장", "기록 탭", "락커"] { XCTAssertTrue(titles.contains(tab), "사용법에 \(tab) 칸이 없다") }
    }

    func testNoEmptyItemsAndLevelNamesMatch() {
        for s in AppHelp.sections {
            XCTAssertFalse(s.items.isEmpty, "\(s.title)가 비었다")
            for i in s.items { XCTAssertFalse(i.body.isEmpty) }
        }
        // 레벨 이름을 바꾸면 사용법도 같이 바뀌어야 한다.
        XCTAssertTrue(all.contains(PlayerLevel.allCases.map(\.title).joined(separator: "·")))
    }
}
