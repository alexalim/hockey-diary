import Foundation

/// 설정 > 마하다 사용법. 화면별로 무엇을 할 수 있는지 짧게. 기능을 넣거나 바꾸면 여기도 고친다(AppHelpTests가 빠진 것을 잡는다).
public enum AppHelp {
    public struct Item: Equatable, Sendable {
        public let title: String
        public let body: String
    }

    public struct Section: Equatable, Sendable {
        public let title: String
        public let icon: String
        public let items: [Item]
    }

    public static let sections: [Section] = [
        Section(title: "처음 시작", icon: "sparkles", items: [
            Item(title: "첫 화면 질문",
                 body: "어떻게 쓸지(하키 하는 중·배워 보고 싶음·일기와 컨디션), 언제 시작했는지, 얼마나 자주 하는지, 실력을 버튼으로 골라요. 나중에 설정에서 다 바꿀 수 있어요."),
            Item(title: "실력 레벨 5단계",
                 body: "초급·중급·고급·고수·엘리트. 레벨에 따라 기록 칸 개수, 홈 추천 카드, 바로 기록하기 순서, 주간 퀘스트 강도가 달라져요."),
        ]),
        Section(title: "기록 남기기", icon: "square.and.pencil", items: [
            Item(title: "빠른 기록·상세 기록",
                 body: "운동 직후엔 빠른 기록으로 핵심만, 여유 있을 땐 상세 기록으로 장소·장비·경기 정보까지. 안 연 칸도 저장돼요."),
            Item(title: "시간 채우기",
                 body: "Apple 건강의 운동, 팀 일정, 지난 같은 종류 기록으로 시작 시각과 시간을 미리 채워요. 템플릿으로 종류·시간·장소를 한 번에 채울 수도 있어요."),
            Item(title: "오늘의 배움 · 오늘 잘한 것 하나",
                 body: "배운 것 한 줄과 잘한 것 하나를 따로 적어요. 잘한 것은 주간·월간 돌아보기에 다시 보여요."),
            Item(title: "가민·워치 운동 가져오기",
                 body: "가민은 운동 뒤 Garmin Connect를 한 번 열어야 건강 앱으로 넘어와요. 넘어오면 홈 맨 위에 '기록할까요?' 카드가 뜨고, 누르면 시간이 채워진 기록이 열려요. 가민에서 '기타' 종목으로 쟀어도 평소 타는 요일·시간과 겹치면 하키로 물어봐요."),
            Item(title: "운동 끝나면 기록 알림",
                 body: "설정 > 쉼·알림에서 켜면, 팀 일정이 끝나고 30분 뒤와 평소 타는 요일 밤에 아직 기록이 없을 때 한 번 물어봐요. 쉬는 중엔 울리지 않아요."),
            Item(title: "저장 전에 묻기",
                 body: "장소·스케이트·상대 팀·배운 기술이 비어 있거나 지난번 값으로 채워졌으면, 저장할 때 자주 쓴 값으로 물어봐요. 건너뛰어도 저장돼요."),
            Item(title: "목표 체크",
                 body: "진행 중인 목표가 있으면 기록 화면에 '이번 기록에서 ○○ 했어요'가 나와요. 체크한 기록 수가 목표 진척이 돼요."),
            Item(title: "장비 정리",
                 body: "저장한 뒤나 기록 상세에서 날 물기 닦기·꺼내 말리기·천 커버를 체크해요. 최근 몇 번 했는지 같이 보여요."),
        ]),
        Section(title: "홈", icon: "house.fill", items: [
            Item(title: "레벨 표시와 추천 카드",
                 body: "인사말 아래 레벨과 구력이 보이고, 누르면 설정이 열려요. '○○ 추천' 카드는 레벨에 맞는 기술이나 최근 경기 숫자를 보여 줘요."),
            Item(title: "이번 주 퀘스트",
                 body: "하키 하는 횟수에 맞춰 이달 목표가 정해져요. 퀘스트에서 직접 바꾸면 그 값이 우선이에요."),
            Item(title: "주간·월간 돌아보기",
                 body: "끝난 주나 달에 기록이 있으면 돌아보기 카드가 떠요. 그 기간 횟수·시간·잘한 것을 보고 한 줄 남기거나 건너뛰어요. 새 달 첫 주엔 월간이 먼저예요."),
            Item(title: "홈 꾸미기",
                 body: "맨 아래 '홈 꾸미기'에서 카드 순서를 바꾸거나 숨겨요."),
        ]),
        Section(title: "훈련", icon: "figure.hockey", items: [
            Item(title: "목표",
                 body: "'엣지 연습 10분'을 3주 안에 9번처럼 잴 수 있게 정해요. 진척 막대와 남은 날, 지금 속도면 채우는지 보여 줘요. 목표는 한 번에 하나예요."),
            Item(title: "루틴과 드릴",
                 body: "수업 날 80분 같은 기본 루틴을 바로 시작하거나 직접 만들어요. 드릴 하나만 골라 횟수나 시간을 셀 수도 있어요. 쉬는 시간은 기록에 안 남아요."),
            Item(title: "슛 개수",
                 body: "집이나 비시즌에 쏜 슛을 종류별로 10개씩 세고, 그날 얼마나 잘 맞았는지 1~5로 남겨요. 이번 주·이번 달 합계가 보여요."),
        ]),
        Section(title: "성장", icon: "chart.bar.fill", items: [
            Item(title: "추세와 기술",
                 body: "기간을 골라 횟수·시간·연습이 늘었는지, 수업에서 배운 기술을 경기에서 써 봤는지 봐요."),
            Item(title: "시간 재기",
                 body: "8자 크로스오버, 전진·후진 전환, 5-10-5 같은 과제를 스톱워치로 재거나 직접 적어요. 최고 기록과 처음보다 얼마나 빨라졌는지 보여요."),
            Item(title: "컨디션 흐름",
                 body: "수면·심박·기분·몸 상태를 날마다 이어서 봐요. 생리 기간은 켜 둔 경우에도 평소엔 가려 두고 '생리 기간 보기'를 누를 때만 보여요."),
            Item(title: "AI로 돌아보기 · 시즌 리포트",
                 body: "AI 요약은 켜야 작동하고 아이폰 안에서만 돌아요. 시즌 리포트는 횟수와 기술만 담은 이미지로 만들어요."),
        ]),
        Section(title: "기록 탭", icon: "calendar", items: [
            Item(title: "달력과 검색",
                 body: "날짜별 기록과 일기를 봐요. 검색은 띄어쓰기를 무시하고 초성(ㅋㄹㅅ)으로도 찾아요. 기술은 영어 이름(crossover)으로도 찾아요."),
        ]),
        Section(title: "락커", icon: "door.left.hand.closed", items: [
            Item(title: "스케이트와 러너",
                 body: "스케이트와 날(러너)을 등록하면 연마한 뒤로 얼마나 탔는지 세요. 연마 기록과 알림은 러너마다 따로 관리해요."),
            Item(title: "꾸미기와 배지",
                 body: "이달 목표를 채우면 배지를 받아 락커 문에 붙일 수 있어요."),
        ]),
        Section(title: "팀 · 뭐 할까", icon: "person.3.fill", items: [
            Item(title: "팀",
                 body: "홈 맨 위 '팀'에서 일정·참석·라인업을 적고 이미지나 글로 공유해요. 경기 중엔 점수판으로 점수와 골을 세요."),
            Item(title: "뭐 할까",
                 body: "남은 시간을 고르면 그 안에 끝나는 드릴이나 할 일을 권해요."),
        ]),
        Section(title: "내 정보", icon: "lock.fill", items: [
            Item(title: "아이폰 안에만",
                 body: "기록은 모두 이 아이폰 안에만 있어요. 서버도 회원 가입도 없어요. 앱을 지우면 기록도 지워져요. 자세한 것은 설정의 개인정보 처리방침에 있어요."),
        ]),
    ]
}
