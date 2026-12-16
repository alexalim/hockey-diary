import Foundation

/// 드릴을 세는 단위.
public enum DrillUnit: String, Codable, CaseIterable, Sendable {
    case reps, minutes

    public var title: String { self == .reps ? "번" : "분" }
}

/// 연습 드릴 하나. skillName은 SkillGuide의 기술 이름과 같아서 연습량이 기술 성장에 붙는다.
public struct Drill: Equatable, Sendable, Identifiable {
    public let key: String
    public let title: String
    public let skillName: String
    public let unit: DrillUnit
    public let defaultTarget: Int
    public let howTo: String
    public let offIce: Bool
    /// 끝내면 연습 기록(DrillLog)에 남기는지. 쉬는 시간처럼 타이머만 쓰는 블록은 false.
    public var recorded: Bool = true
    /// 기술 사전에 없는 블록(수업·스트레칭)의 갈래. 색 점에만 쓴다. 기술 드릴은 nil(기술 사전에서 찾는다).
    public var category: String? = nil
    /// 밖에서 하는 것인지. 밤에는 권하지 않는다.
    public var outdoor: Bool = false

    public var id: String { key }

    public func targetText(_ n: Int? = nil) -> String {
        let v = n ?? defaultTarget
        return unit == .reps ? "\(v)번" : "\(v)분"
    }
}

/// 드릴 사전(마하다 자체 구성). 정답 횟수는 없고, 처음 해볼 만한 양만 적어둔다.
public enum DrillCatalog {
    public static let all: [Drill] = [
        // 스케이팅
        Drill(key: "crossover-circle", title: "서클 크로스오버", skillName: "크로스오버", unit: .reps, defaultTarget: 10,
              howTo: "페이스오프 서클을 따라 돌아요. 한 방향 5바퀴, 반대 방향 5바퀴. 바깥 발이 안쪽 발 앞을 완전히 넘어가게 해요.", offIce: false),
        Drill(key: "edge-slalom", title: "엣지 슬라럼", skillName: "엣지 턴", unit: .minutes, defaultTarget: 3,
              howTo: "콘이나 퍽 네다섯 개를 한 줄로 놓고 S자로 지나가요. 한 발 엣지로만 돌아 보고, 무릎은 계속 굽혀요.", offIce: false),
        Drill(key: "stop-lines", title: "라인 스톱", skillName: "하키 스톱", unit: .reps, defaultTarget: 10,
              howTo: "블루라인에서 출발해 레드라인에서 멈춰요. 멈추는 쪽을 왼쪽·오른쪽 번갈아요. 얼음이 긁히는 소리가 나야 해요.", offIce: false),
        Drill(key: "backward-c", title: "백워드 C컷 왕복", skillName: "백워드 스케이팅", unit: .reps, defaultTarget: 6,
              howTo: "골라인에서 블루라인까지 뒤로 타요. 발로 C자를 그리며 밀고, 고개는 들어서 앞을 봐요.", offIce: false),
        Drill(key: "pivot-line", title: "피벗 왕복", skillName: "피벗", unit: .reps, defaultTarget: 6,
              howTo: "앞으로 타다가 레드라인에서 뒤로 돌아서고, 블루라인에서 다시 앞으로. 속도를 잃지 않는 게 목표예요.", offIce: false),
        // 퍽 컨트롤
        Drill(key: "stickhandle-8", title: "8자 드리블", skillName: "퍽 드리블", unit: .minutes, defaultTarget: 2,
              howTo: "퍽 두 개를 한 스틱 거리로 놓고 그 사이로 8자를 그려요. 고개를 들고, 퍽은 보지 말고 손으로 느껴요.", offIce: false),
        Drill(key: "stickhandle-wide", title: "넓게·좁게 드리블", skillName: "퍽 드리블", unit: .minutes, defaultTarget: 2,
              howTo: "제자리에서 퍽을 최대한 넓게 10번, 좁고 빠르게 10번. 번갈아 반복해요.", offIce: false),
        Drill(key: "wall-pass-fh", title: "포핸드 벽 패스", skillName: "포핸드 패스", unit: .reps, defaultTarget: 50,
              howTo: "보드에 패스하고 돌아오는 퍽을 받아요. 받을 때 블레이드를 살짝 눕혀 퍽이 튀지 않게 해요.", offIce: false),
        Drill(key: "wall-pass-bh", title: "백핸드 벽 패스", skillName: "백핸드 패스", unit: .reps, defaultTarget: 30,
              howTo: "같은 벽 패스를 백핸드로. 처음엔 가까이서, 익숙해지면 조금씩 멀리.", offIce: false),
        // 슈팅
        Drill(key: "wrist-target", title: "리스트 샷 네 모서리", skillName: "리스트 샷", unit: .reps, defaultTarget: 25,
              howTo: "골대 네 모서리를 차례로 노려요. 들어갔는지보다 노린 곳에 갔는지를 봐요.", offIce: false),
        Drill(key: "snap-quick", title: "받자마자 스냅 샷", skillName: "스냅 샷", unit: .reps, defaultTarget: 20,
              howTo: "벽이나 친구에게 패스 받자마자 멈추지 말고 바로 쏴요. 준비 동작을 줄이는 연습이에요.", offIce: false),
        Drill(key: "slap-form", title: "슬랩 샷 폼", skillName: "슬랩 샷", unit: .reps, defaultTarget: 15,
              howTo: "세게 치기보다 퍽 바로 뒤 얼음을 먼저 치는 감각에 집중해요. 스틱이 휘었다 펴지는 느낌을 찾아요.", offIce: false),
        // 게임 운영
        Drill(key: "faceoff-reps", title: "페이스오프 드롭", skillName: "페이스오프", unit: .reps, defaultTarget: 15,
              howTo: "친구가 퍽을 떨어뜨려 주면 뒤로 빼 오기. 스틱을 먼저 얼음에 대고, 떨어지는 순간만 봐요.", offIce: false),
        // 오프아이스(집·공원)
        Drill(key: "office-ball", title: "스틱핸들링 볼 (집)", skillName: "퍽 드리블", unit: .minutes, defaultTarget: 5,
              howTo: "바닥에서 스틱핸들링 볼로 앞·옆·8자. TV 보면서 해도 돼요. 고개 들기가 핵심이에요.", offIce: true),
        Drill(key: "office-shoot", title: "슈팅 패드 슛 (집)", skillName: "리스트 샷", unit: .reps, defaultTarget: 30,
              howTo: "슈팅 패드 위에서 리스트 샷. 손목을 감아 올리는 마지막 동작에 집중해요. 층간 소음이 걱정되면 타깃에 담요를 걸어 두세요.", offIce: true),
        Drill(key: "office-balance", title: "한 발 균형 (집)", skillName: "엣지 턴", unit: .minutes, defaultTarget: 3,
              howTo: "한 발로 서서 무릎을 굽히고 30초. 발 바꿔서 30초. 엣지 턴에 필요한 발목 힘이 늘어요.", offIce: true),
    ]

    /// 수업 날 루틴에 넣는 블록. 그날 내용이 바뀌는 수업과 쉬는 시간이라 기술 드릴(all)과 따로 둔다 —
    /// all 에 넣으면 '뭐할까'가 쉬는 시간을 지금 할 드릴로 추천한다.
    public static let classBlocks: [Drill] = [
        Drill(key: "class-stretch", title: "수업 전 스트레칭", skillName: "스트레칭", unit: .minutes, defaultTarget: 5,
              howTo: "다리·허리·어깨를 천천히 풀어요. 사타구니와 허벅지 안쪽을 특히 길게 늘려 두면 스케이팅이 편해요.", offIce: false,
              category: "몸풀기"),
        Drill(key: "class-skating", title: "스케이팅 수업", skillName: "스케이팅 수업", unit: .minutes, defaultTarget: 20,
              howTo: "그날 코치님이 정한 스케이팅 내용을 따라가요. 수업마다 내용이 달라요. 시간이 다르면 루틴에서 시간(분)을 바꿔 두세요.", offIce: false,
              category: "스케이팅"),
        Drill(key: "class-break", title: "쉬는 시간", skillName: "쉬는 시간", unit: .minutes, defaultTarget: 5,
              howTo: "물 마시고 숨을 골라요. 장비가 풀린 데는 없는지 한 번 봐요. 쉬는 시간은 연습 기록에 남기지 않아요.", offIce: false,
              recorded: false),
        Drill(key: "class-puck", title: "퍽 컨트롤 수업", skillName: "퍽 컨트롤 수업", unit: .minutes, defaultTarget: 20,
              howTo: "그날 코치님이 정한 드리블·패스 내용을 따라가요. 수업마다 내용이 달라요. 시간이 다르면 루틴에서 시간(분)을 바꿔 두세요.", offIce: false,
              category: "퍽 컨트롤"),
        Drill(key: "class-minigame", title: "미니게임", skillName: "미니게임", unit: .minutes, defaultTarget: 20,
              howTo: "배운 걸 경기처럼 써 봐요. 고개를 들고 빈 곳을 찾아 패스해요.", offIce: false,
              category: "게임 운영"),
    ]

    /// 지상 운동(체력). 하키 기술 연습이 아니라서 기술 드릴(all)과 따로 둔다 — all 에 넣으면 달리기가 기술 성장에 섞인다.
    public static let ground: [Drill] = [
        Drill(key: "ground-run", title: "가볍게 달리기", skillName: "달리기", unit: .minutes, defaultTarget: 20,
              howTo: "처음 5분은 빠르게 걷고, 그다음은 옆 사람과 말할 수 있을 만큼만 달려요. 마지막 3분은 다시 걸어요.", offIce: true,
              category: "지상 운동", outdoor: true),
        Drill(key: "ground-stairs", title: "계단 오르기", skillName: "계단", unit: .minutes, defaultTarget: 10,
              howTo: "발바닥 전체로 딛고 무릎을 펴며 올라가요. 내려올 땐 천천히 걸어요. 숨이 차면 쉬었다 해요.", offIce: true,
              category: "지상 운동", outdoor: true),
        Drill(key: "ground-lunge", title: "옆으로 런지 (집)", skillName: "런지", unit: .reps, defaultTarget: 20,
              howTo: "한 발을 옆으로 크게 딛고 엉덩이를 뒤로 빼며 앉아요. 좌우 번갈아요. 스케이팅에서 옆으로 미는 힘과 이어져요.", offIce: true,
              category: "지상 운동"),
        Drill(key: "ground-inline", title: "인라인 타기", skillName: "인라인", unit: .minutes, defaultTarget: 20,
              howTo: "차 없는 평평한 곳에서 헬멧과 보호대를 하고 타요. 얼음처럼 옆으로 멈추면 넘어지니, 멈추는 법부터 익혀요.", offIce: true,
              category: "지상 운동", outdoor: true),
    ]

    /// 며칠 안 탄 날 '뭐할까'가 돌아가며 권하는 것. 따로 장비가 필요한 인라인·슈팅 패드는 뺀다.
    static let careKeys = ["office-balance", "ground-run", "office-ball", "ground-lunge", "ground-stairs"]
    public static var careDrills: [Drill] { careKeys.compactMap(drill) }

    public static func drill(_ key: String) -> Drill? { (all + classBlocks + ground).first { $0.key == key } }

    /// 막 시작한 사람(초급)에게 먼저 보여 줄 드릴. 서기·멈추기·균형·기본 퍽 다루기부터.
    /// 드릴에 난이도 칸이 없어 따로 고른다. 크로스오버·피벗·엣지처럼 어려운 건 넣지 않는다.
    public static let starterKeys = ["stop-lines", "office-balance", "office-ball", "stickhandle-8", "wall-pass-fh"]
    public static var starters: [Drill] { starterKeys.compactMap(drill) }

    public static var onIce: [Drill] { all.filter { !$0.offIce } }
    public static var offIce: [Drill] { all.filter(\.offIce) }
}

/// 루틴 안의 드릴 하나와 목표량.
public struct RoutineItem: Codable, Equatable, Sendable {
    public var drillKey: String
    public var target: Int

    public init(drillKey: String, target: Int) {
        self.drillKey = drillKey
        self.target = max(1, target)
    }

    public static func encode(_ items: [RoutineItem]) -> String {
        (try? String(data: JSONEncoder().encode(items), encoding: .utf8)) ?? "[]"
    }

    public static func decode(_ json: String) -> [RoutineItem] {
        (try? JSONDecoder().decode([RoutineItem].self, from: Data(json.utf8))) ?? []
    }
}

/// 처음 쓰라고 넣어둔 루틴.
public struct StarterRoutine: Sendable {
    public let name: String
    public let items: [RoutineItem]

    public static let classDayName = "하키 수업 날 (80분)"

    public static let all: [StarterRoutine] = [
        // 기본 루틴: 수업 전 스트레칭 → 스케이팅 수업 → 쉬기 → 퍽 컨트롤 수업 → 쉬기 → 미니게임.
        StarterRoutine(name: classDayName, items: [
            RoutineItem(drillKey: "class-stretch", target: 5),
            RoutineItem(drillKey: "class-skating", target: 20),
            RoutineItem(drillKey: "class-break", target: 5),
            RoutineItem(drillKey: "class-puck", target: 20),
            RoutineItem(drillKey: "class-break", target: 10),
            RoutineItem(drillKey: "class-minigame", target: 20),
        ]),
        StarterRoutine(name: "링크 가기 전 10분 (집에서)", items: [
            RoutineItem(drillKey: "office-ball", target: 5),
            RoutineItem(drillKey: "office-balance", target: 3),
            RoutineItem(drillKey: "office-shoot", target: 20),
        ]),
        StarterRoutine(name: "자유 연습 기본", items: [
            RoutineItem(drillKey: "stop-lines", target: 10),
            RoutineItem(drillKey: "crossover-circle", target: 10),
            RoutineItem(drillKey: "stickhandle-8", target: 3),
            RoutineItem(drillKey: "wall-pass-fh", target: 50),
            RoutineItem(drillKey: "wrist-target", target: 25),
        ]),
    ]

    /// 골라서 내 루틴으로 가져오는 템플릿. 처음 넣어 주는 루틴(all)도 다시 가져올 수 있게 포함한다.
    public static let templates: [StarterRoutine] = all + [
        StarterRoutine(name: "스케이팅 기본기", items: [
            RoutineItem(drillKey: "stop-lines", target: 10),
            RoutineItem(drillKey: "crossover-circle", target: 10),
            RoutineItem(drillKey: "edge-slalom", target: 3),
            RoutineItem(drillKey: "backward-c", target: 6),
            RoutineItem(drillKey: "pivot-line", target: 6),
        ]),
        StarterRoutine(name: "퍽 컨트롤·패스", items: [
            RoutineItem(drillKey: "stickhandle-8", target: 2),
            RoutineItem(drillKey: "stickhandle-wide", target: 2),
            RoutineItem(drillKey: "wall-pass-fh", target: 50),
            RoutineItem(drillKey: "wall-pass-bh", target: 30),
        ]),
        StarterRoutine(name: "슈팅 집중", items: [
            RoutineItem(drillKey: "wrist-target", target: 25),
            RoutineItem(drillKey: "snap-quick", target: 20),
            RoutineItem(drillKey: "slap-form", target: 15),
        ]),
        StarterRoutine(name: "경기 전 몸풀기", items: [
            RoutineItem(drillKey: "crossover-circle", target: 6),
            RoutineItem(drillKey: "stop-lines", target: 6),
            RoutineItem(drillKey: "stickhandle-8", target: 2),
            RoutineItem(drillKey: "wrist-target", target: 10),
        ]),
    ]

    /// 루틴 한 줄 요약. 쉬는 시간은 드릴 수에서 빼고 따로 센다(예: "드릴 4개 · 쉬는 시간 2번 · 약 80분").
    public static func summary(_ items: [RoutineItem]) -> String {
        let blocks = items.compactMap { DrillCatalog.drill($0.drillKey) }
        let rests = blocks.filter { !$0.recorded }.count
        let drills = "드릴 \(blocks.count - rests)개" + (rests > 0 ? " · 쉬는 시간 \(rests)번" : "")
        return drills + " · 약 \(estimatedMinutes(items))분"
    }

    /// 루틴에 걸리는 시간(분). 횟수 드릴은 1번당 약 6초로 어림한다.
    public static func estimatedMinutes(_ items: [RoutineItem]) -> Int {
        items.reduce(0) { sum, it in
            guard let d = DrillCatalog.drill(it.drillKey) else { return sum }
            return sum + (d.unit == .minutes ? it.target : max(1, Int((Double(it.target) * 6 / 60).rounded(.up))))
        }
    }
}

/// 연습 기록 통계.
public enum DrillStats {
    public struct Entry: Sendable {
        public let skillName: String
        public let at: Date
        public let amount: Int
        public let unit: DrillUnit
        public init(skillName: String, at: Date, amount: Int, unit: DrillUnit) {
            self.skillName = skillName; self.at = at; self.amount = amount; self.unit = unit
        }
    }

    public struct SkillLine: Equatable, Sendable {
        public var sessions: Int = 0
        public var reps: Int = 0
        public var minutes: Int = 0

        public var text: String {
            var parts: [String] = []
            if minutes > 0 { parts.append("\(minutes)분") }
            if reps > 0 { parts.append("\(reps)번") }
            return parts.isEmpty ? "\(sessions)회" : "\(sessions)회 · " + parts.joined(separator: " · ")
        }
    }

    /// 기술별 연습 횟수·양.
    public static func bySkill(_ entries: [Entry]) -> [String: SkillLine] {
        var out: [String: SkillLine] = [:]
        for e in entries {
            out[e.skillName, default: SkillLine()].sessions += 1
            if e.unit == .reps { out[e.skillName, default: SkillLine()].reps += e.amount }
            else { out[e.skillName, default: SkillLine()].minutes += e.amount }
        }
        return out
    }

    /// 날짜 기준 연습한 날 수(같은 날 여러 드릴은 하루).
    public static func practiceDays(_ entries: [Entry], calendar: Calendar = .current) -> Int {
        Set(entries.map { calendar.startOfDay(for: $0.at) }).count
    }
}
