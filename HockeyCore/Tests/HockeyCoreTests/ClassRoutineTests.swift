// 테스트 계층: Unit — 하키 수업 날 기본 루틴(스트레칭 5·스케이팅 수업 20·쉬기 5·퍽 컨트롤 수업 20·쉬기 10·미니게임 20)의 구성과 블록 규칙.
import XCTest
@testable import HockeyCore

final class ClassRoutineTests: XCTestCase {
    private var classDay: StarterRoutine? { StarterRoutine.templates.first { $0.name == StarterRoutine.classDayName } }

    func testClassDayIsTheFirstDefaultRoutineInOrder() throws {
        let r = try XCTUnwrap(classDay)
        XCTAssertEqual(StarterRoutine.all.first?.name, r.name, "기본 루틴이라 처음 넣어 주는 루틴 맨 앞")
        XCTAssertEqual(StarterRoutine.templates.first?.name, r.name, "템플릿 목록에서도 맨 앞")
        let steps = r.items.compactMap { it in DrillCatalog.drill(it.drillKey).map { ($0.title, it.target) } }
        XCTAssertEqual(steps.map(\.0), ["수업 전 스트레칭", "스케이팅 수업", "쉬는 시간", "퍽 컨트롤 수업", "쉬는 시간", "미니게임"])
        XCTAssertEqual(steps.map(\.1), [5, 20, 5, 20, 10, 20])
        XCTAssertEqual(StarterRoutine.estimatedMinutes(r.items), 80)
        XCTAssertEqual(StarterRoutine.summary(r.items), "드릴 4개 · 쉬는 시간 2번 · 약 80분", "쉬는 시간은 드릴로 세지 않는다")
        XCTAssertEqual(StarterRoutine.summary([RoutineItem(drillKey: "wrist-target", target: 25)]), "드릴 1개 · 약 3분")
    }

    func testBlocksAreMinutesAndOnlyBreaksAreNotRecorded() throws {
        let r = try XCTUnwrap(classDay)
        let drills = r.items.compactMap { DrillCatalog.drill($0.drillKey) }
        XCTAssertEqual(drills.count, r.items.count, "모든 단계가 사전에 있어야")
        XCTAssertTrue(drills.allSatisfy { $0.unit == .minutes }, "수업 블록은 모두 분 단위 타이머")
        XCTAssertEqual(drills.filter { !$0.recorded }.map(\.title), ["쉬는 시간", "쉬는 시간"], "쉬는 시간만 연습 기록에 안 남는다")
    }

    func testClassBlocksStayOutOfDrillRecommendations() {
        // 뭐할까 추천·드릴 사전(all)은 기술 드릴만. 수업·쉬는 시간이 '지금 할 드릴'로 추천되면 안 된다.
        for b in DrillCatalog.classBlocks {
            XCTAssertFalse(DrillCatalog.all.contains { $0.key == b.key }, b.key)
            XCTAssertNotNil(DrillCatalog.drill(b.key), "키로는 찾을 수 있어야(루틴 실행용)")
        }
        XCTAssertEqual(Set((DrillCatalog.all + DrillCatalog.classBlocks).map(\.key)).count,
                       DrillCatalog.all.count + DrillCatalog.classBlocks.count, "키 중복 없음")
    }
}
