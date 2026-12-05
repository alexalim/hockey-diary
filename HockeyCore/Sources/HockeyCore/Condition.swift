import Foundation

/// 하루치 컨디션. 모르는 값은 nil(빈칸은 나쁜 날이 아니다).
public struct ConditionDay: Equatable, Sendable {
    public var day: Date
    public var sleepMinutes: Int?
    public var restingHR: Double?
    public var hrv: Double?
    public var mood: Int?
    public var fatigue: Int?
    /// 하키 안 탄 날도 남기는 '오늘 몸 상태' 1~5.
    public var body: Int?
    public var skated: Bool
    public var period: Bool

    public init(day: Date, sleepMinutes: Int? = nil, restingHR: Double? = nil, hrv: Double? = nil,
                mood: Int? = nil, fatigue: Int? = nil, body: Int? = nil, skated: Bool = false, period: Bool = false) {
        self.day = day; self.sleepMinutes = sleepMinutes; self.restingHR = restingHR; self.hrv = hrv
        self.mood = mood; self.fatigue = fatigue; self.body = body; self.skated = skated; self.period = period
    }
}

public enum ConditionMetric: String, CaseIterable, Sendable {
    case sleep, restingHR, hrv, mood, fatigue, body

    public var title: String {
        switch self {
        case .sleep: return "수면 시간"
        case .restingHR: return "안정 심박"
        case .hrv: return "심박 변이도"
        case .mood: return "기분"
        case .fatigue: return "피로도"
        case .body: return "몸 상태"
        }
    }

    /// 무엇을 재는지 한 줄 풀이.
    public var help: String {
        switch self {
        case .sleep: return "그날 아침까지 잔 시간이에요. 낮잠도 합쳐요."
        case .restingHR: return "가만히 있을 때 심박. Apple Watch가 하루 한 번 재요."
        case .hrv: return "심박 사이 간격이 얼마나 흔들리는지. 보통 쉬면 오르고 지치면 내려가요. 사람마다 크게 달라서 평소의 나하고만 비교해요."
        case .mood: return "기록과 일기에 남긴 기분 1~5."
        case .fatigue: return "기록에 남긴 '얼마나 힘들었어요?' 1~5."
        case .body: return "홈에서 남긴 '오늘 몸 상태' 1~5."
        }
    }

    public func value(_ d: ConditionDay) -> Double? {
        switch self {
        case .sleep: return d.sleepMinutes.map(Double.init)
        case .restingHR: return d.restingHR
        case .hrv: return d.hrv
        case .mood: return d.mood.map(Double.init)
        case .fatigue: return d.fatigue.map(Double.init)
        case .body: return d.body.map(Double.init)
        }
    }

    public func text(_ v: Double) -> String {
        switch self {
        case .sleep:
            let m = Int(v.rounded()); return m % 60 == 0 ? "\(m / 60)시간" : "\(m / 60)시간 \(m % 60)분"
        case .restingHR: return "\(Int(v.rounded()))bpm"
        case .hrv: return "\(Int(v.rounded()))ms"
        default: return String(format: "%.1f", v)
        }
    }
}

/// 최근 7일 컨디션 등급. 점수를 지어내지 않고 '평소와 다른 점' 신호 개수로 정한다.
public enum ConditionGrade: String, Sendable {
    /// 잴 수 있는 것이 두 가지 미만이라 말하지 않는다.
    case unknown
    case usual
    case slightlyTired
    case rest

    public var title: String {
        switch self {
        case .unknown: return "아직 몰라요"
        case .usual: return "평소대로"
        case .slightlyTired: return "조금 지친 편"
        case .rest: return "쉬어 가는 주"
        }
    }
}

/// 등급과 그 이유(평소와 다른 점 문장).
public struct ConditionReading: Equatable, Sendable {
    public var grade: ConditionGrade
    public var reasons: [String]
    /// 아직 몰라요일 때 무엇이 모였고 몇 가지가 더 필요한지. 견줄 수 있는 게 하나도 없거나 등급이 나오면 nil.
    public var progress: String?
    public init(grade: ConditionGrade, reasons: [String], progress: String? = nil) {
        self.grade = grade; self.reasons = reasons; self.progress = progress
    }
}

public enum ConditionTrack {
    /// 최근 7일 등급. 신호 2개 이상 → 쉬어 가는 주. 그 밖엔 잴 수 있는 것(평소·최근 자료가 다 있는 항목)이
    /// 두 가지 미만이면 아직 몰라요 — 빈칸을 '괜찮은 주'로 읽지 않는다. 신호 1개 → 조금 지친 편, 0개 → 평소대로.
    /// 이유는 '평소와 다른 점' 문장 + 오늘 몸 상태가 2 이하면 그 한 줄.
    public static func reading(_ days: [ConditionDay], now: Date, calendar: Calendar = .current) -> ConditionReading {
        var (reasons, measured) = compare(days, now: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        if let body = days.first(where: { calendar.isDate($0.day, inSameDayAs: today) })?.body {
            measured.append("오늘 몸 상태")
            if body <= 2 { reasons.append("오늘 몸 상태를 \(body)로 남겼어요.") }
        }
        let grade: ConditionGrade
        if reasons.count >= 2 { grade = .rest }
        else if measured.count < 2 { grade = .unknown }
        else { grade = reasons.isEmpty ? .usual : .slightlyTired }
        let progress = grade == .unknown && measured.count == 1
            ? "지금 견줄 수 있는 건 \(measured[0]) 한 가지예요. 한 가지 더 모이면 등급이 나와요." : nil
        return ConditionReading(grade: grade, reasons: reasons, progress: progress)
    }

    /// 잠든 구간을 '깬 날' 기준으로 하루씩 합친다. 2시간 안에 이어지면 한 번의 잠, 겹치는 기록은 한 번만 센다.
    public static func sleepByWakeDay(_ segments: [SleepSegment], calendar: Calendar = .current) -> [Date: Int] {
        let sorted = segments.sorted { $0.start < $1.start }
        var clusters: [[SleepSegment]] = []
        for seg in sorted {
            if let lastEnd = clusters.last?.map(\.end).max(), seg.start <= lastEnd.addingTimeInterval(2 * 3600) {
                clusters[clusters.count - 1].append(seg)
            } else {
                clusters.append([seg])
            }
        }
        var out: [Date: Int] = [:]
        for c in clusters {
            let day = calendar.startOfDay(for: c.map(\.end).max()!)
            out[day, default: 0] += TimeMerge.unionMinutes(c.map { TimeSpan(start: $0.start, end: $0.end) })
        }
        return out
    }

    /// 평소와 다른 점을 한 줄씩. 최근 7일을 그 앞 28일(평소)과 견준다. 평소 자료가 7일 미만이면 말하지 않는다.
    /// 원인을 말하거나 운동을 하라·말라 하지 않는다.
    public static func unusual(_ days: [ConditionDay], now: Date, calendar: Calendar = .current) -> [String] {
        compare(days, now: now, calendar: calendar).lines
    }

    /// 평소와 다른 점 문장과, 평소·최근 자료가 다 있어 견줄 수 있었던 항목 이름.
    private static func compare(_ days: [ConditionDay], now: Date, calendar: Calendar) -> (lines: [String], measured: [String]) {
        let today = calendar.startOfDay(for: now)
        guard let weekStart = calendar.date(byAdding: .day, value: -6, to: today),
              let baseStart = calendar.date(byAdding: .day, value: -34, to: today) else { return ([], []) }
        let recent = days.filter { $0.day >= weekStart && $0.day <= today }
        let base = days.filter { $0.day >= baseStart && $0.day < weekStart }
        func values(_ list: [ConditionDay], _ m: ConditionMetric) -> [Double] { list.compactMap { m.value($0) } }
        func median(_ v: [Double]) -> Double {
            let s = v.sorted(); return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
        }
        var out: [String] = []
        var measured: [String] = []

        let bSleep = values(base, .sleep), rSleep = values(recent, .sleep)
        if bSleep.count >= 7 {
            let usual = median(bSleep)
            let short = rSleep.filter { $0 < usual - 60 }.count
            if short >= 2 { out.append("최근 7일 중 평소보다 1시간 넘게 덜 잔 날이 \(short)번이에요.") }
            if short >= 2 || rSleep.count >= 3 { measured.append(ConditionMetric.sleep.title) }
        }
        let bHR = values(base, .restingHR), rHR = values(recent, .restingHR)
        if bHR.count >= 7, rHR.count >= 3 {
            measured.append(ConditionMetric.restingHR.title)
            let diff = rHR.reduce(0, +) / Double(rHR.count) - median(bHR)
            if diff >= 5 { out.append("안정 심박이 평소보다 \(Int(diff.rounded()))bpm 높아요.") }
        }
        let bHRV = values(base, .hrv), rHRV = values(recent, .hrv)
        if bHRV.count >= 7, rHRV.count >= 3 {
            measured.append(ConditionMetric.hrv.title)
            let usual = median(bHRV), avg = rHRV.reduce(0, +) / Double(rHRV.count)
            if avg < usual * 0.8 { out.append("심박 변이도가 평소보다 \(Int(((1 - avg / usual) * 100).rounded()))% 낮아요.") }
        }
        let rF = values(recent, .fatigue)
        if rF.count >= 3 {
            measured.append(ConditionMetric.fatigue.title)
            if rF.reduce(0, +) / Double(rF.count) >= 4 {
                out.append("최근 7일 피로도가 높은 편이에요(평균 \(String(format: "%.1f", rF.reduce(0, +) / Double(rF.count)))).")
            }
        }
        return (out, measured)
    }

    /// 어젯밤(오늘 깬 잠)이 평소보다 1시간 넘게 짧았는지. 평소 = 오늘 앞 28일의 중앙값, 7일 이상 있어야 판단한다.
    /// 이 화면은 사실만 말한다. 이 값으로 권하는 건 '뭐할까'(WhatNow.Facts.shortSleepToday)가 맡는다.
    public static func sleptShort(_ days: [ConditionDay], now: Date, calendar: Calendar = .current) -> Bool {
        let today = calendar.startOfDay(for: now)
        guard let baseStart = calendar.date(byAdding: .day, value: -28, to: today),
              let last = days.first(where: { calendar.isDate($0.day, inSameDayAs: today) })?.sleepMinutes else { return false }
        let base = days.filter { $0.day >= baseStart && $0.day < today }.compactMap(\.sleepMinutes).sorted()
        guard base.count >= 7 else { return false }
        let usual = base.count % 2 == 1 ? Double(base[base.count / 2]) : Double(base[base.count / 2 - 1] + base[base.count / 2]) / 2
        return Double(last) < usual - 60
    }
}
