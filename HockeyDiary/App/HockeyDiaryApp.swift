import SwiftUI
import SwiftData
import HockeyCore

@main
struct HockeyDiaryApp: App {
    let container: ModelContainer

    init() {
        // 화면 점검(-ui-demo)은 실제 기록을 건드리지 않게 메모리 저장소만 쓴다.
        let inMemory = CommandLine.arguments.contains("-inMemoryStore") || DemoData.isEnabled
        #if targetEnvironment(simulator)
        // 화면 테스트는 저장소만 비우고 설정(락커 열림, 루틴 넣었음 표시, 닉네임 등)은 남아서, 앞 테스트가 뒤 테스트 화면을 바꿨다.
        // 테스트로 띄울 때는 설정도 처음 상태로 돌린다. 시뮬레이터에서만 한다(실기기 설정은 절대 지우지 않는다).
        if inMemory, let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        #endif
        // 쓰는 방식(하키 일기·하키 시작 준비·데일리 기록)을 처음 한 번 정한다. 예전 '입문 전' 표시가 있으면 이어받는다.
        // 이후 화면은 UseMode만 읽는다. 예전 표시는 지우지 않는다(되돌려도 잃는 것이 없게).
        let defaults = UserDefaults.standard
        if defaults.string(forKey: UseMode.key) == nil {
            let mode = UseMode.resolve(raw: "", legacyPrestarter: defaults.bool(forKey: FirstIce.prestarterKey))
            defaults.set(mode.rawValue, forKey: UseMode.key)
        }
        // 설정에서 백업 파일을 골라 두었으면 저장소를 열기 전에 바꿔 넣는다(열린 저장소는 덮어쓸 수 없다).
        let restore = BackupService.restore
        var restored: BackupRestore.Applied?
        if !inMemory {
            // 지금 설정을 불러오기 전 기록 옆에 남긴다(되돌리면 이 설정이 돌아온다).
            let now = Bundle.main.bundleIdentifier.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
            let undoing = restore.hasPendingUndo
            do { restored = try restore.applyPending(currentSettings: BackupSettings.portable(now)) } catch {
                // applyPending 은 실패하면 스스로 제자리로 돌려놓는다. 여기서 rollback 하면 안 된다: 지금 앱 폴더 것을
                // 지우는데, 되돌리는 중이거나 옮기기 전에 실패했으면 그게 원래 기록이다.
                StoreHealth.shared.restoreFailed = true
                StoreHealth.shared.undoFailed = undoing
            }
        }
        do {
            container = try AppSchema.container(inMemory: inMemory)
            if let restored {
                // 설정을 모르면(예전 빌드가 남긴 한 벌) 지금 설정을 그대로 둔다. 빈 설정으로 지우면 첫 화면 답까지 사라진다.
                if let settings = restored.settings {
                    let picked = BackupSettings.portable(settings)
                    for (k, v) in picked { defaults.set(v, forKey: k) }
                    if restored.isUndo {
                        // 되돌리기는 그때 설정 그대로: 그때 없던 값은 지운다(백업에서 온 이름 등이 남지 않게).
                        for k in BackupSettings.portableKeys where picked[k] == nil { defaults.removeObject(forKey: k) }
                    }
                }
                if restored.isUndo {
                    StoreHealth.shared.restoreUndone = true
                } else {
                    StoreHealth.shared.restoredFrom = restored.manifest?.createdAt
                }
            }
        } catch {
            // 바꿔 넣은 백업이 안 열리면 빈 임시 저장소로 띄우지 않고 원래 기록으로 되돌린다.
            // 되돌리기였으면 지우지 않고 다시 맞바꾼다(지금 것이 원래 기록이라 rollback 하면 사라진다).
            var putBack = false
            if let r = restored { putBack = (try? (r.isUndo ? restore.swapBack(settings: r.settings) : restore.rollback())) != nil }
            if putBack, let back = try? AppSchema.container() {
                container = back
                StoreHealth.shared.restoreFailed = true
                StoreHealth.shared.undoFailed = restored?.isUndo == true
            } else {
                // 저장소를 못 열면 앱이 꺼지는 대신 임시 저장소로 띄우고 화면에서 알린다.
                StoreHealth.shared.openFailed = true
                container = try! AppSchema.container(inMemory: true)
            }
        }
        DiaryStore.seedIfNeeded(container.mainContext)
        if DemoData.isEnabled { DemoData.seed(container.mainContext) }
        WatchBridge.shared.activate(container: container)
        WorkoutNudgeService.shared.start(container: container)
        ScoreboardStore.shared.reconcileActivities()
        RoutineActivity.shared.endOrphans()
    }

    /// UI 시험은 `-skipSplash`로 시작 화면을 건너뛴다(시작 화면이 첫 누름을 받아 가므로).
    @State private var showingSplash = !ProcessInfo.processInfo.arguments.contains("-skipSplash")
    /// 처음 한 번 묻는 화면(쓰는 방식·언제 시작·얼마나 자주·실력). 시작 화면 아래에 깔려 있다가 시작 화면을 누르면 보인다.
    @AppStorage(Onboarding.doneKey) private var onboardingDone = false
    private var showingOnboarding: Bool {
        Onboarding.shouldShow(done: onboardingDone, arguments: ProcessInfo.processInfo.arguments)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .tint(Theme.accent)
                if showingOnboarding {
                    // 끝내면 done 이 켜져 저절로 사라진다.
                    OnboardingView { }
                        .tint(Theme.accent)
                        .transition(.opacity)
                        .zIndex(0.5)
                }
                if showingSplash {
                    // "누르면 시작": 누를 때까지 기다린다(저절로 넘어가지 않는다).
                    SplashView { dismissSplash() }
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .animation(.easeOut(duration: 0.3), value: onboardingDone)
        }
        .modelContainer(container)
    }

    private func dismissSplash() {
        guard showingSplash else { return }
        withAnimation(.easeOut(duration: 0.3)) { showingSplash = false }
    }
}

/// 저장소 상태. 실패 원인 문구는 로그에 남기지 않는다(일기 본문이 섞일 수 있음).
@Observable
final class StoreHealth {
    static let shared = StoreHealth()
    var openFailed = false
    var lastSaveFailed = false
    /// 이번 실행에서 백업을 불러왔으면 그 백업을 만든 때(홈에 한 번 알린다).
    var restoredFrom: Date?
    /// 백업을 불러오지 못해 원래 기록으로 되돌렸다.
    var restoreFailed = false
    /// 이번 실행에서 불러오기 전 기록으로 되돌렸다.
    var restoreUndone = false
    /// 되돌리려 했지만 그 기록이 열리지 않아 지금 기록 그대로 두었다.
    var undoFailed = false
}


/// 앱 시작 직후 보이는 화면. 사용자가 준 로딩 그림(4장 움직이는 그림)을 0.18초마다 넘겨 재생한다.
/// 원본은 가로 그림이라 가운데(로고·헬멧·스틱·퍽·막대)만 세로로 잘라 화면 폭에 맞추고, 위아래는 그림 가장자리 색으로 잇는다.
/// 그림을 한 번 보여 준 뒤 저절로 다음 화면으로 넘어가고, 누르면 바로 넘어간다. iOS 시작 화면은 같은 남색(LaunchBackground)만 쓴다.
/// 예전엔 누를 때까지 기다렸는데, 앱 심사(빌드 159, 지침 2.1(a))에서 '시작 후 더 진행되지 않음'으로 거절됐다.
struct SplashView: View {
    var onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let frames = (0..<4).map { String(format: "splash-%02d", $0) }
    /// 그림 가장자리 색(#03215B). 바탕을 같게 칠해 네모 경계가 안 보이게 한다. 실행 화면(LaunchBackground)도 같은 색.
    private static let edge = Color(hex: 0x03215B)
    /// 한 장에 머무는 시간. 네 장(로딩 막대 20%→100%)을 2초 동안 한 번 보여 준다.
    private static let step: TimeInterval = 0.5
    @State private var start = Date()
    /// 그림(2초)이 끝나고 잠깐 머문 뒤 넘어간다.
    private static var autoAdvance: Duration {
        #if DEBUG
        // 화면 시험: 앱이 뜨고 시험이 화면을 읽기까지 3초가 넘게 걸려, 시작 화면을 보기도 전에 넘어간다. 시험에서만 늘린다.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "-splashSeconds"), i + 1 < args.count, let s = Int(args[i + 1]) { return .seconds(s) }
        #endif
        return .seconds(3)
    }

    var body: some View {
        ZStack {
            Self.edge.ignoresSafeArea()
            // 로딩 막대가 차오르는 그림이라 되감아 반복하면 막대가 줄었다 늘었다 한다. 한 번 재생하고 마지막(가득 참)에 멈춘다.
            TimelineView(.animation(minimumInterval: Self.step, paused: reduceMotion)) { ctx in
                let n = reduceMotion ? Self.frames.count - 1
                    : min(Self.frames.count - 1, max(0, Int(ctx.date.timeIntervalSince(start) / Self.step)))
                Image(Self.frames[n])
                    .resizable()
                    .scaledToFit()
                    // 그림 위아래 가장자리를 바탕으로 녹여 네모 경계가 안 보이게
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08),
                                                 .init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
            }
            VStack {
                Spacer()
                Text("누르면 바로 시작")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                    .padding(.bottom, 40)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        // 화면이 사라지면 작업도 취소된다. 이미 눌러 넘어갔으면 dismissSplash가 한 번 더 넘기지 않는다.
        .task {
            try? await Task.sleep(for: Self.autoAdvance)
            if !Task.isCancelled { onTap() }
        }
        .accessibilityElement()
        .accessibilityLabel("마하다 시작 화면")
        .accessibilityHint("잠시 뒤 넘어가요. 누르면 바로 넘어가요")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("splash")
    }
}
