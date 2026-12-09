import SwiftUI
import UIKit
import HockeyCore

/// 디자인 토큰 — ICE ATHLETIC(2026-11-11 리디자인 팩). 빙판 같은 차가운 바탕, 코발트의 집중, 핑크는 성취 순간에만.
/// 다크 모드 값은 팩에 없어 같은 느낌으로 맞췄다.
enum Theme {
    static let deepNavy = Color(hex: 0x172B4D)
    /// 채움용(흰 글자를 얹는 카드·버튼). 글자색으로 쓰지 않는다.
    /// 기본 파랑: 팬톤 프린세스 블루(19-4150 TCX) 근사값. 흰 바탕 글자 대비 약 7.6:1.
    static let cobalt = Color(hex: 0x00539C)
    static let cobaltPressed = Color(hex: 0x003F78)
    /// 글자·아이콘·틴트용. 다크 모드에서는 밝은 코발트로 바꿔 대비를 지킨다.
    static let accent = Color(light: 0x00539C, dark: 0x7AA7FF)
    /// 선택된 칸 배경.
    static let cobaltSoft = Color(light: 0xE8F3FF, dark: 0x1B2D4D)
    static let iceBlue = Color(light: 0xD4EBFA, dark: 0x16303A)
    /// 성취·골·주요 버튼. 흰 바탕의 작은 글자엔 쓰지 않는다(대비 부족) → accentText.
    static let neonPink = Color(hex: 0xFF2D8C)
    /// 핑크 계열 글자용(흰 바탕에서 읽히는 진한 핑크).
    static let accentText = Color(light: 0xC21B68, dark: 0xFF7AB8)
    static let achievementSoft = Color(light: 0xFCE5F1, dark: 0x3A1A2B)
    /// 민트: '몸과 하루'(컨디션·기분·수면·일기·회복) 색. 코발트(하키)·핑크(누르는 행동·성취)와 뜻이 겹치지 않게 이 뜻에만 쓴다.
    /// 성공 초록(success)보다 파란 기가 도는 톤이라 '완료' 표시와 헷갈리지 않는다.
    /// 채움(흰 글자를 얹는 칸): 흰 글자 대비 약 4.9:1.
    static let mint = Color(hex: 0x0A7F7A)
    /// 옅은 바탕(카드·안 고른 칸).
    static let mintSoft = Color(light: 0xDDF5F0, dark: 0x15362F)
    /// 글자·아이콘용(흰 바탕에서 읽히는 진한 민트, 다크 모드는 밝게).
    static let mintText = Color(light: 0x0A6F6A, dark: 0x5FE0C8)

    /// 제목·강조 텍스트(ink.primary). 어두운 화면에서는 밝은 아이스 톤.
    static let title = Color(light: 0x172B4D, dark: 0xE7F0FF)
    /// 보조 글자(ink.secondary)·더 옅은 글자(ink.tertiary).
    static let inkSecondary = Color(light: 0x64748B, dark: 0x9AA8BC)
    static let inkTertiary = Color(light: 0x91A1B5, dark: 0x6E7C91)
    static let card = Color(light: 0xFFFFFF, dark: 0x1C1F26)
    static let background = Color(light: 0xF5F8FC, dark: 0x0E1117)
    static let border = Color(light: 0xE4EAF2, dark: 0x2A3140)

    /// 둥글기: 메인 카드 20, 작은 카드 14, 버튼 13, 시트 윗부분 26.
    static let corner: CGFloat = 20
    static let compactCorner: CGFloat = 14
    static let buttonCorner: CGFloat = 13
    /// 화면 좌우 여백 20pt.
    static let screenPadding: CGFloat = 20
    /// 터치 타깃 44pt 이상.
    static let touch: CGFloat = 44

    // MARK: 상태색 — 뜻이 있는 색. 핑크는 ① 주요 버튼 ② 선택됨 ③ 골·성취 표시에만 쓴다.
    /// 참석, 여유 있음, 목표 달성, 복사 완료.
    static let success = Color(light: 0x197A61, dark: 0x4CC38A)
    static let successSoft = Color(light: 0xE5F6EF, dark: 0x173A2B)
    /// 미정, 점검 시기 가까움, 블록.
    static let warning = Color(light: 0x9B6315, dark: 0xFFC04D)
    static let warningFill = Color(light: 0xFFB229, dark: 0xFFC04D)
    static let warningSoft = Color(light: 0xFFF1D9, dark: 0x3D2E10)
    /// 불참, 오류, 교체 시기, 지우기.
    static let danger = Color(light: 0xC92842, dark: 0xFF6B6B)
    static let dangerSoft = Color(light: 0xFCE1E3, dark: 0x3F1C1F)
    /// 슛 차트: 빗나감·블록.
    static let shotMiss = Color(light: 0x8590A2, dark: 0x8A96AA)

    // MARK: 링크 그림 — 슛 차트·규칙 그림·전술·링크 도면이 같은 색을 쓴다.
    static let rinkRed = Color(hex: 0xE5484D)
    static let rinkBlue = Color(hex: 0x2F6BFF)
    static let ice = Color(light: 0xF2FAFF, dark: 0x1B2A36)

    /// 심박 구간 5단계: 가볍게 → 전력.
    static let heartZones: [Color] = [Color(light: 0x9FB7D9, dark: 0x5E6F8A), accent, success, warningFill, danger]

    // MARK: 그라데이션 — 히어로 카드(다음 경기·오늘의 집중·저장 완료·시즌 리포트)는 전부 이 하나를 쓴다.
    static let heroGradient = LinearGradient(colors: [cobalt, deepNavy], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// 훈련 탭 갈래 색(12-09: 세 갈래 히어로가 전부 같은 코발트라 단조로웠다). 연습=코발트, 경기=분홍, 드릴=민트.
    /// 흰 글씨가 올라가니 밝은 쪽도 4.5:1 이상인 진한 색으로 시작한다.
    static let gameGradient = LinearGradient(colors: [Color(hex: 0xC21B68), Color(hex: 0x7A1046)], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// 흰 버튼 위 글씨(갈래 색의 진한 쪽).
    static let gameInk = Color(hex: 0xC21B68)
    static let drillInk = Color(hex: 0x0A6F6A)
    static let drillGradient = LinearGradient(colors: [Color(hex: 0x0A7F7A), Color(hex: 0x0B4A57)], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// 성장 막대: 위는 밝은 코발트, 아래는 코발트(컨셉 시안의 막대).
    static let barGradient = LinearGradient(colors: [Color(light: 0x7AA7FF, dark: 0x9BBCFF), cobalt], startPoint: .top, endPoint: .bottom)

    // MARK: 락커 전용 — 문 색(사용자가 고르는 스킨)과 스티커 금색. 토큰 밖 색은 여기에만 둔다.
    static let gold = Color(hex: 0xFFD447)
    static let navyDoor: [Color] = [deepNavy, Color(hex: 0x0A1428)]
    static let pinkDoor: [Color] = [neonPink, Color(hex: 0x9E0F57)]
    static let iceDoor: [Color] = [Color(hex: 0xA9D8F2), Color(hex: 0x5D9CC4)]
    /// 파스텔 문 4종. 다크 모드에서도 같은 색(문은 물건이라 밤에도 색이 그대로).
    static let strawberryDoor: [Color] = [Color(hex: 0xFFD6E5), Color(hex: 0xFFA8C7)]
    static let mintDoor: [Color] = [Color(hex: 0xD2F5E8), Color(hex: 0x9DDEC6)]
    static let lemonDoor: [Color] = [Color(hex: 0xFFF3C2), Color(hex: 0xFFDB72)]
    static let lavenderDoor: [Color] = [Color(hex: 0xEAE2FF), Color(hex: 0xC4B3F6)]
    /// 파스텔 문 위 글자·선 색(라이트·다크 같은 진한 갈색).
    static let doorInk = Color(hex: 0x4B3A2C)
    /// 러너(날) 쇠 느낌.
    static let steel: [Color] = [Color(light: 0xB8C4D6, dark: 0x8A97AA), Color(light: 0x6D7B91, dark: 0x5B6779)]

    // MARK: 일기 전용 — 다이어리 속지(크림 종이·마스킹테이프·스티커). 빙판 앱 안의 따뜻한 한 칸이라 일기 화면과 일기 줄에서만 쓴다.
    static let paper = Color(light: 0xFFFBF3, dark: 0x211D18)
    static let paperDot = Color(light: 0xE3D4C1, dark: 0x3D342A)
    static let paperInk = Color(light: 0x4B3A2C, dark: 0xF0E5D3)
    static let paperInkSoft = Color(light: 0x9A8878, dark: 0xA89989)
    static let tapePink = Color(light: 0xFFC9DF, dark: 0x8A4668)
    static let tapeMint = Color(light: 0xC6EFE1, dark: 0x2F6353)
    static let tapeYellow = Color(light: 0xFFE59C, dark: 0x7A6426)
    /// 스티커(태그) 바탕 5색. 순서대로 돌려 붙인다.
    static let stickers: [Color] = [Color(light: 0xFFD9E8, dark: 0x5E2F45), Color(light: 0xFFF0B8, dark: 0x5C4F1F),
                                    Color(light: 0xD3F3E8, dark: 0x234A3E), Color(light: 0xD9ECFF, dark: 0x23405F),
                                    Color(light: 0xE8DDFF, dark: 0x3E3260)]
    /// 기분 5단계 얼굴 바탕(힘듦 → 최고). 나쁜 날도 차갑게 보이지 않게 전부 파스텔.
    static let moodFills: [Color] = [Color(light: 0xE2E6ED, dark: 0x3A4250), Color(light: 0xD9ECFF, dark: 0x23405F),
                                     Color(light: 0xFFF0B8, dark: 0x5C4F1F), Color(light: 0xD3F3E8, dark: 0x234A3E),
                                     Color(light: 0xFFD9E8, dark: 0x5E2F45)]
}

extension ActivityType {
    /// 활동 종류 색. 아이콘 배경, 달력 점, 성장 막대, 팀 일정에 공통.
    var color: Color {
        switch self {
        case .lesson: return Theme.cobalt
        case .miniGame: return Color(light: 0x18A999, dark: 0x2CC4B4)
        case .regularGame: return Color(light: 0x152B4F, dark: 0x4C6A9B)
        case .freePractice: return Color(light: 0x5B8DEF, dark: 0x7AA7FF)
        }
    }
}

extension SurfaceType {
    /// 빙판 유형 색. 선택 카드, 장소 카드, 성장 목록에 공통.
    var color: Color {
        switch self {
        case .indoorRink: return Theme.cobalt
        case .outdoorRink: return Color(light: 0x2E8FD6, dark: 0x5DB4F0)
        case .pond: return Color(light: 0x2BAE8E, dark: 0x4FD1B0)
        case .other, .unknown: return Theme.inkTertiary
        }
    }
}

extension ShotOutcome {
    var color: Color {
        switch self {
        case .goal: return Theme.neonPink
        case .saved: return Theme.cobalt
        case .missed: return Theme.shotMiss
        case .blocked: return Theme.warningFill
        }
    }
}

extension Attendance {
    var color: Color {
        switch self {
        case .going: return Theme.success
        case .maybe: return Theme.warningFill
        case .notGoing: return Theme.danger
        case .unknown: return Theme.inkTertiary
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255,
                           alpha: 1)
        })
    }
}

/// 카드형 컨테이너.
struct Card<Content: View>: View {
    var tint: Color = Theme.card
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(tint, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }
}

/// 카드 제목 줄.
struct CardHeader: View {
    var title: String
    var systemImage: String
    var trailing: String? = nil
    /// 아이콘만 색을 입힌다(없으면 제목과 같은 색).
    var iconColor: Color? = nil

    var body: some View {
        HStack {
            Label { Text(title) } icon: { AppIcon(systemImage).foregroundStyle(iconColor ?? Theme.title) }
                .font(.headline)
                .foregroundStyle(Theme.title)
            Spacer()
            if let trailing {
                Text(trailing).font(.caption).foregroundStyle(Theme.inkSecondary)
            }
        }
    }
}

/// 데이터가 없거나 모자랄 때의 빈 상태.
/// 쪽지 아래 '바로 가기'. 안내가 다른 화면을 가리키면 눌러서 그곳으로 간다.
struct EmptyAction {
    var title: String
    var run: () -> Void
}

/// 쪽지 아래 밀어 들어가는 화면.
struct EmptyLink {
    var title: String
    var destination: () -> AnyView
    init<D: View>(_ title: String, @ViewBuilder destination: @escaping () -> D) {
        self.title = title
        self.destination = { AnyView(destination()) }
    }
}

struct EmptyHint: View {
    var text: String
    var systemImage: String = "snowflake"
    var action: EmptyAction? = nil
    var link: EmptyLink? = nil

    /// 빈 상태는 종이 쪽지 한 장. 아이콘은 파스텔 동그라미, 왼쪽 위에 테이프, 필요하면 아래에 바로 가기.
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AppIcon(systemImage, size: 17)
                .foregroundStyle(Theme.accent)
                .frame(width: 34, height: 34)
                .background(Theme.stickers[3], in: Circle())
            VStack(alignment: .leading, spacing: 8) {
                Text(text).font(.system(.subheadline, design: .rounded)).foregroundStyle(Theme.paperInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let action {
                    Button(action: action.run) { jumpLabel(action.title) }.buttonStyle(.plain)
                }
                if let link {
                    NavigationLink { link.destination() } label: { jumpLabel(link.title) }.buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .background(Theme.paper, in: RoundedRectangle(cornerRadius: Theme.compactCorner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.compactCorner, style: .continuous)
            .stroke(Theme.paperDot, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])))
        .overlay(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 2).fill(Theme.tapePink.opacity(0.85))
                .frame(width: 40, height: 12).rotationEffect(.degrees(-10)).offset(x: 10, y: -6)
                .accessibilityHidden(true)
        }
        .padding(.top, 4)
        .accessibilityElement(children: action == nil && link == nil ? .combine : .contain)
    }

    private func jumpLabel(_ title: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
            AppIcon("arrow.right")
        }
        .font(.system(.footnote, design: .rounded).bold())
        .foregroundStyle(.white)
        .padding(.horizontal, 12).frame(minHeight: 32)
        .background(Theme.neonPink, in: Capsule())
    }
}

/// 기술 이름 옆 ? 버튼. 누르면 짧은 설명 말풍선. 설명이 없는 기술(사용자가 만든 것)에는 아무것도 그리지 않는다.
struct SkillInfoButton: View {
    var name: String
    var tint: Color = Theme.accent
    @State private var showing = false

    var body: some View {
        if let summary = SkillGuide.summary(for: name) {
            Button {
                showing = true
            } label: {
                AppIcon("questionmark.circle")
                    .font(.body)
                    .foregroundStyle(tint)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(name) 설명 보기")
            .popover(isPresented: $showing) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(name).font(.headline).foregroundStyle(Theme.title)
                    Text(summary).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(width: 280, alignment: .leading)
                .presentationCompactAdaptation(.popover)
            }
        }
    }
}

/// 네온 핑크 CTA 버튼(한 화면에 하나).
struct PinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: Theme.touch)
            .background(Theme.neonPink.opacity(configuration.isPressed ? 0.75 : 1),
                        in: RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous))
    }
}

/// 코발트 주요 버튼(저장·시작 같은 기본 행동).
struct CobaltButtonStyle: ButtonStyle {
    /// 기본은 코발트. 카드 색에 맞춰 바꿀 수 있다(흰 글씨가 읽히는 진한 색만).
    var color: Color = Theme.cobalt
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: Theme.touch)
            .background(configuration.isPressed ? color.opacity(0.8) : color,
                        in: RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous))
    }
}

/// 손으로 그은 듯한 꼬불 밑줄(SwiftUI 밑줄에는 물결 모양이 없다).
struct SquiggleLine: Shape {
    var wavelength: CGFloat = 10
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let mid = rect.midY, amp = rect.height / 2
        p.move(to: CGPoint(x: rect.minX, y: mid))
        var x = rect.minX
        var up = true
        while x < rect.maxX {
            let next = min(x + wavelength, rect.maxX)
            p.addQuadCurve(to: CGPoint(x: next, y: mid), control: CGPoint(x: (x + next) / 2, y: up ? mid - amp * 2 : mid + amp * 2))
            up.toggle()
            x = next
        }
        return p
    }
}

/// 탭 루트 화면 머리: 작은 영문 라벨 + 큰 제목(30pt) + 한 줄 부제. 오른쪽엔 행동 버튼 하나.
struct ScreenHeader<Trailing: View>: View {
    var eyebrow: String
    var title: String
    var subtitle: String
    @ViewBuilder var trailing: Trailing

    init(eyebrow: String, title: String, subtitle: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.eyebrow = eyebrow; self.title = title; self.subtitle = subtitle; self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                if !eyebrow.isEmpty {
                    Text(eyebrow).font(.system(size: 12, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.inkSecondary)
                }
                Text(title).font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.title)
                Text(subtitle).font(.system(size: 14)).foregroundStyle(Theme.inkSecondary)
            }
            Spacer()
            trailing
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }
}

/// 탭 첫 화면의 화면별 버튼. 상단 바 오른쪽, 새 기록(+) 옆에 한 줄로 놓인다.
/// (예전엔 머리글 오른쪽에 따로 있어서 + 아래에 동그라미가 하나 더 쌓여 보였다.)
struct BarAction: ToolbarContent {
    var icon: String
    var label: String
    var action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: action) { BarIcon(name: icon) }
                .accessibilityLabel(label)
        }
    }
}

/// 오른쪽 위 막대의 아이콘 한 칸. 아이콘마다(직접 그린 것·시스템 기호) 폭이 달라 탭마다 버튼 묶음 크기가
/// 들쭉날쭉했다. 모든 탭에서 같은 칸(28×28)에 같은 크기로 넣는다.
struct BarIcon: View {
    var name: String
    var size: CGFloat = 21
    var tint: Color = Theme.title
    static let side: CGFloat = 28

    var body: some View {
        AppIcon(name, size: size)
            .font(.system(size: size * 0.87, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: Self.side, height: Self.side)
    }
}

/// BarAction과 같은 자리, 밀어 들어가는 화면.
struct BarLink<Destination: View>: ToolbarContent {
    var icon: String
    var label: String
    @ViewBuilder var destination: () -> Destination

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            NavigationLink { destination() } label: { BarIcon(name: icon) }
                .accessibilityLabel(label)
        }
    }
}

/// 둥근 작은 행동 버튼(머리 오른쪽).
struct RoundIconButton: View {
    var systemImage: String
    var tint: Color = Theme.title
    var fill: Color = Theme.card
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            AppIcon(systemImage, size: 19.55).foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(fill, in: Circle())
                .overlay(Circle().stroke(Theme.border, lineWidth: fill == Theme.card ? 1 : 0))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 빠른 시작 타일(홈·기록).
struct QuickAction: View {
    var title: String
    var systemImage: String
    var tint: Color = Theme.accent
    /// 아이콘 뒤 동그라미. 홈 빠른 시작은 파스텔 스티커 색을 하나씩 받는다.
    var bubble: Color = Theme.cobaltSoft
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                AppIcon(systemImage, size: 23).foregroundStyle(tint)
                    .frame(width: 44, height: 44).background(bubble, in: Circle())
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.title)
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.compactCorner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.compactCorner, style: .continuous).stroke(Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// 섹션 제목 줄(왼쪽 제목, 오른쪽 작은 링크 글자).
struct SectionHeader: View {
    var title: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.title)
            Spacer()
            if let trailing {
                if let action {
                    Button(trailing, action: action).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
                } else {
                    Text(trailing).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
                }
            }
        }
        .padding(.top, 4)
    }
}

extension View {
    func screenBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
            // 스크롤한 내용이 상태 표시줄(시계)과 위쪽 버튼 밑으로 비쳐 글자가 겹쳤다. 바를 화면 바탕색으로 채운다.
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}
