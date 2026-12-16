import SwiftUI
import HockeyCore

/// 처음 한 번, 시작 화면 다음에 묻는다: 쓰는 방식 → (하키를 하면) 언제 시작했는지 · 얼마나 자주 · 실력 → 생리 주기 칸을 보일지 → Apple 건강 앱 안내.
/// 모두 버튼으로 고르고, 누르면 다음 질문으로 넘어간다. '나중에 할게요'로 언제든 빠져나간다(홈 첫 카드가 다시 묻는다).
/// 답은 설정에서 다시 고칠 수 있다.
struct OnboardingView: View {
    var onFinish: () -> Void

    @AppStorage(UseMode.key) private var useMode: UseMode = .hockey
    @AppStorage(RecordPrefs.levelKey) private var levelRaw = ""
    @AppStorage(HockeyStart.yearKey) private var startYear = 0
    @AppStorage(PlayFrequency.key) private var frequencyRaw = ""
    @AppStorage(Onboarding.doneKey) private var done = false
    @AppStorage(CycleFeature.key) private var cycleFeatureRaw = ""
    @AppStorage(HealthPrefs.cycleKey) private var cycleEnabled = false

    private enum Step: Int, CaseIterable { case mode, start, frequency, level, cycle, health }
    @State private var step: Step = .mode

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch step {
                    case .mode: modeStep
                    case .start: startStep
                    case .frequency: frequencyStep
                    case .level: levelStep
                    case .cycle: cycleStep
                    case .health: healthStep
                    }
                }
                .padding(.horizontal, Theme.screenPadding).padding(.vertical, 16)
                .id(step)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            }
        }
        .background(Theme.background.ignoresSafeArea())
    }

    // MARK: - 위 줄: 이전 · 진행 · 나중에

    private var topBar: some View {
        HStack {
            if step != .mode {
                Button { go(previous) } label: { Label("이전", icon: "chevron.left") }
                    .font(.subheadline.bold()).tint(Theme.accentText)
            }
            Spacer()
            if [.start, .frequency, .level].contains(step) {
                // 하키 질문은 세 개(시작·자주·실력). 첫 질문(쓰는 방식)과 뒤의 둘(생리 주기·건강 앱 안내)은 세지 않는다.
                Text("\(step.rawValue) / 3").font(.caption.bold()).foregroundStyle(Theme.inkSecondary)
                Spacer()
            }
            if step != .health {   // 마지막은 물음이 아니라 안내라 미룰 것이 없다.
                Button("나중에 할게요") { finish() }
                    .font(.subheadline).tint(Theme.inkSecondary)
                    .accessibilityIdentifier("onboarding-later")
            }
        }
        .padding(.horizontal, Theme.screenPadding)
        .frame(minHeight: Theme.touch)
    }

    // MARK: - 질문들

    private var modeStep: some View {
        Group {
            question("마하다를 어떻게 쓸까요?", "고른 것에 맞춰 화면을 꾸며 드려요. 나중에 설정에서 바꿀 수 있어요.")
            option("하키 하고 있어요", "수업·경기·드릴을 기록하고 장비를 관리해요", tint: Theme.cobalt, selected: false) {
                useMode = .hockey; go(.start)
            }
            option("하키 배워 보고 싶어요", "아직 얼음에 서 본 적 없어요", tint: Theme.neonPink, selected: false) {
                levelRaw = PlayerLevel.starter.rawValue; useMode = .prestarter; go(.cycle)
            }
            // 하키 질문은 하지 않는다. 실력도 정하지 않는다(가짜 레벨이 남지 않게).
            option("일기·컨디션으로 쓸래요", "하루 기록과 몸 상태를 관리해요", tint: Theme.mintText, selected: false) {
                useMode = .daily; go(.cycle)
            }
        }
    }

    private var startStep: some View {
        let picked = HockeyStart.bucket(startYear: startYear)
        return Group {
            question("하키는 언제 처음 시작했나요?", "대략이면 충분해요. 구력은 해마다 알아서 늘어나요.")
            ForEach(HockeyStart.allCases, id: \.self) { s in
                option(s.title, nil, tint: Theme.cobalt, selected: picked == s) {
                    startYear = s.startYear(); go(.frequency)
                }
            }
        }
    }

    private var frequencyStep: some View {
        Group {
            question("하키를 얼마나 자주 하나요?", "요즘 기준으로 골라 주세요. 이달 퀘스트 목표가 여기에 맞춰져요.")
            ForEach(PlayFrequency.allCases, id: \.self) { f in
                option(f.title, nil, tint: Theme.cobalt, selected: frequencyRaw == f.rawValue) {
                    frequencyRaw = f.rawValue; go(.level)
                }
            }
        }
    }

    private var levelStep: some View {
        Group {
            question("스스로 보기에 실력은 어느 정도예요?", "실력에 맞춰 기록 칸이 간단해지거나 자세해져요.")
            ForEach(PlayerLevel.allCases, id: \.rawValue) { l in
                option(l.title, l.abilityText, tint: Theme.cobalt, selected: levelRaw == l.rawValue) {
                    levelRaw = l.rawValue; go(.cycle)
                }
            }
        }
    }

    /// 성별은 묻지 않는다. 필요한 건 그 칸을 보일지뿐이다(필요 없는 사람에겐 칸 자체가 안 보이게).
    private var cycleStep: some View {
        let picked = CycleFeature(raw: cycleFeatureRaw)
        return Group {
            question("생리 주기 칸을 보여 드릴까요?", "성별은 묻지 않아요. 숨기면 컨디션·건강·성장 화면에서 생리 주기 칸이 모두 사라져요. 설정에서 언제든 바꿀 수 있어요.")
            option("생리 주기 칸 보이기", "원할 때 생리 기간을 켜서 컨디션과 같이 볼 수 있어요", tint: Theme.neonPink, selected: picked == .shown) {
                cycleFeatureRaw = CycleFeature.shown.rawValue; go(.health)
            }
            option("생리 주기 칸 숨기기", "생리 주기 얘기가 화면에 안 나와요", tint: Theme.cobalt, selected: picked == .hidden) {
                cycleFeatureRaw = CycleFeature.hidden.rawValue; cycleEnabled = false; go(.health)
            }
        }
    }

    /// 건강 앱을 어디에 쓰는지 알리기만 한다. 권한은 여기서 묻지 않고, 설정에서 '연결하기'를 누를 때만 묻는다.
    private var healthStep: some View {
        Group {
            question("Apple 건강 앱(Apple Health)과 함께 쓸 수 있어요", "연결하면 이런 걸 기록 옆에서 같이 볼 수 있어요.")
            HealthReadItems()
            Text("Apple Watch로 잰 하키 운동은 건강 앱에 저장돼요.\n연결은 설정 › Apple 건강에서 하면 돼요. 연결하지 않아도 기록은 다 쓸 수 있어요.")
                .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                .padding(.vertical, 8)
            Button { finish() } label: {
                Text("마하다 시작하기").frame(maxWidth: .infinity, minHeight: Theme.touch)
            }
            .buttonStyle(PinkButtonStyle())
            .accessibilityIdentifier("onboarding-done")
        }
    }

    // MARK: - 조각

    private func question(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title2.bold()).foregroundStyle(Theme.title)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("onboarding-question")
            Text(detail).font(.subheadline).foregroundStyle(Theme.inkSecondary)
        }
        .padding(.bottom, 8)
    }

    /// 고르는 버튼 한 줄. 글자만 봐도 무엇을 고르는지 보이게 쓴다(대상이 빠진 "1~2" 같은 버튼 금지).
    private func option(_ title: String, _ detail: String?, tint: Color, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline).foregroundStyle(Theme.title)
                    if let detail { Text(detail).font(.subheadline).foregroundStyle(Theme.inkSecondary) }
                }
                Spacer(minLength: 8)
                AppIcon(selected ? "checkmark.circle.fill" : "chevron.right")
                    .foregroundStyle(selected ? tint : Theme.inkTertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                .strokeBorder(selected ? tint : tint.opacity(0.25), lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(detail.map { "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        // 홈 첫 카드에도 같은 이름의 버튼(일기·컨디션으로 쓸래요 등)이 뒤에 깔려 있어, 시험이 이쪽만 고르게 표시한다.
        .accessibilityIdentifier("onboarding-option")
    }

    /// '이전': 생리 주기 질문은 하키면 실력 질문, 아니면 첫 질문(쓰는 방식)에서 왔다.
    private var previous: Step {
        if step == .cycle { return useMode == .hockey ? .level : .mode }
        return Step(rawValue: step.rawValue - 1) ?? .mode
    }

    private func go(_ s: Step) { withAnimation(.easeInOut(duration: 0.25)) { step = s } }

    private func finish() {
        done = true
        onFinish()
    }
}
