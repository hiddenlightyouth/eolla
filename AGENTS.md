# eolla

바탕화면 구석에 사는 블록 3D 펫을 알에서 어른까지 키우는 macOS 데스크톱 펫 앱. 하루 종일 컴퓨터를 켜 두는 사람을 위한 것으로, 앱을 켜 둔 시간만큼 펫이 자라고 컴퓨터 상태에 반응한다. 현재 코드는 SwiftUI 관리 화면, SceneKit 펫, 투명 바탕화면 패널, 메뉴 막대, 성장과 로컬 저장을 갖춘 첫 구현이다. 세부 행동과 출시 준비 항목은 계속 개발한다.

## 문서

작업 전에 관련 문서를 먼저 읽을 것.

1. [docs/architecture.md](docs/architecture.md): 현재 구조 (한눈에 보기, 구조, 화면, 빌드 설정, 로컬 실행, 알려진 이슈)
2. [docs/development-guide.md](docs/development-guide.md): 개발 규칙, 새 기능 추가 체크리스트, 문서 갱신 규칙
3. [docs/planning.md](docs/planning.md): 기획안 (핵심 경험, 성장 구조, 반응 구조, 메뉴 막대, 저장과 로그인, 앱 구조, 콘텐츠를 더하는 방식, 첫 출시 범위, 정해야 할 것)
4. [docs/commit-convention.md](docs/commit-convention.md): 커밋 메시지 컨벤션 (태그, 형식, 작성 규칙)
5. [docs/github-convention.md](docs/github-convention.md): 브랜치 전략, Issue 및 PR 작성 가이드 (템플릿은 `.github/`)

6. [docs/pet-development.md](docs/pet-development.md): 펫 개발 인계 (원본, 모델 생성, 부위와 재질, 성장과 저장, 반응, 작업실, 검증과 다음 작업)
7. [docs/roadmap.md](docs/roadmap.md): 로드맵 (분류 체계, 기반 시스템, 피드백함과 기반 연결, 순서 제안). 새 기능을 시작하기 전에 읽는다
8. [docs/feature-species-and-poses.md](docs/feature-species-and-poses.md): 종족 콘텐츠와 자세 기획 (분류 체계, 데이터, 부위 계약, 앉기와 걷기와 잠, 작업 흐름)
9. [docs/feature-feeding.md](docs/feature-feeding.md): 먹이 주기 기획 (원칙, 결정한 것, 사용 흐름, 범위, 종족 공통 설계, 검증)
10. [docs/feature-weather.md](docs/feature-weather.md): 날씨 반응 기획 (구현 상태, WeatherKit, 대략적인 위치, 출처 표시, 계정 준비)
11. [docs/eolla-rules.md](docs/eolla-rules.md): 얼라 기본 규칙 (정체성, 단계, 종족별 몸, 특징 과장, 얼굴, 색과 무늬, 종족과 품종, 성격, 제작과 검수). 캐릭터나 종족 작업 전에 반드시 읽는다
12. [docs/redesign-checklist.md](docs/redesign-checklist.md): 새 그림체 반영 점검표 (모델, 단계 이름, 아이콘, 사이트, 피그마, 문서에서 바꿀 곳)
13. [docs/feature-friends.md](docs/feature-friends.md): 여러 친구 키우기 기획 (바탕화면 한 마리 교대, 나온 친구만 자람, 자리 셋, 새 알이 찾아오는 때)
14. [docs/app-store-connect-iap.md](docs/app-store-connect-iap.md): App Store Connect 앱 내 구입 등록 (진행 상태, 에이전트가 지킬 것, 제품 ID와 가격과 문구, 계약, 상품 만들기, TestFlight 확인, 심사 제출, ChatGPT에 넘길 프롬프트). 브라우저 조작은 사용자가 ChatGPT로 하므로 진행 결과를 들으면 이 문서의 진행 상태를 고친다
15. [docs/feature-windows.md](docs/feature-windows.md): Windows판 기획 (결정한 것, 기술 구성, exe 배포, 나중에 만들 Windows 전용 스토어, Mac 앱과의 관계, 정해야 할 것)
16. [docs/accessibility.md](docs/accessibility.md): 손쉬운 사용 (App Store Connect 표시 상태, 구현한 것, 대비, 화면을 만들 때 지킬 것, 실기 점검 순서). 화면을 만들거나 바꾸기 전에 읽는다
17. [docs/analytics.md](docs/analytics.md): 사용 통계 (Firebase Analytics 진행 상태, 처음 켜는 순서, 원칙, 켜 둔 시간, 이벤트와 사용자 속성, GA4 등록, 개인정보 라벨). 새 이벤트를 더하거나 사용자 행동을 바꾸면 갱신한다
18. [docs/app-review.md](docs/app-review.md): App Store 심사 준비 (고친 것, 남은 일, 심사 메모 초안, 문제없음으로 확인한 것, 새 기능을 만들 때 지킬 것). 권한, 개인정보, 결제, 숨은 기능에 닿는 작업 전에 읽는다
19. [docs/feature-events.md](docs/feature-events.md): 이벤트 (정한 것, 서버와 관리자 페이지, 앱 화면, 코드, 저장과 다른 버전, 새 테마를 더하는 법, 번역, 검증, 남은 것). 이벤트는 관리자 페이지에서 열고 서버가 내려 준다. 이벤트 테마나 보상 계약을 바꿀 때 읽는다
20. [docs/github-release.md](docs/github-release.md): GitHub 릴리스 (원칙, 버전 규칙, 태그와 제목, 순서, 노트 틀, 기록). 사용자가 릴리스를 요청할 때만 이 순서로 `main`의 버전을 릴리스한다
21. [docs/feature-feedback.md](docs/feature-feedback.md): 피드백 보내기 (결정한 것, 사용 흐름, 함께 보내는 정보, 코드, 개인정보와 심사, 검증). 서버는 별도 저장소 `../eolla-server`(Lambda Web Functions)에 있고 요청 형식의 원본은 그 저장소의 `docs/api.md`다
22. [docs/feature-pet-look.md](docs/feature-pet-look.md): 어른 펫의 모습 고르기 (정한 것, 사용 흐름, 코드, 저장과 다른 버전, 번역, 검증)
23. [docs/feature-coat-browsing.md](docs/feature-coat-browsing.md): 종 카드에서 색 넘겨 보기 (정한 것, 코드, 저장과 다른 버전, 손쉬운 사용과 번역, 검증)
24. [docs/jira.md](docs/jira.md): Jira 운영 (세 스페이스 EOLLA, FB, MK, 상태, 라벨, 이슈 만들기, 피드백 처리, 스프린트 바꾸기, 에이전트가 쓰는 id와 방법, 기록). Jira 이슈, 라벨, 스프린트, 스페이스 설정을 다루기 전에 읽는다
25. [docs/feature-chests.md](docs/feature-chests.md): 보물상자 (정한 것, 정의 형식, 관리자 커스텀 상자, 확률 공개, 여는 화면, 코드, 열기 순서와 막기, 이전 버전 사용자 보호, 검증). 상자 종류를 더하거나 서버 선물 계약을 바꿀 때 읽는다
26. [docs/feature-notices.md](docs/feature-notices.md): 공지사항 (정한 것, 서버와 관리자 페이지, 앱 화면, 마크다운 규칙, 코드, 저장과 다른 버전, 검증, 남은 것). 공지 형식이나 마크다운 규칙을 바꿀 때 읽는다
27. [docs/feature-village.md](docs/feature-village.md): 마을, 관리 창의 첫 화면 (정한 것, 조작, 마을의 자리와 모닥불, 카메라, 움직임, 날기, 옷 갈아입기, 이름표, 하루와 날씨, 마을에 사는 것, 화면, 코드, 그리는 등급과 측정값, 저장과 다른 버전, 새로 더할 때, 확인한 것, 남은 것). 첫 화면을 고치거나 종족, 날씨, 아이템, 마을 풍경, 관리 창의 화면을 더할 때 읽는다

## 문서 갱신 (필수)

1. 기능을 추가하거나 동작을 바꾸면 같은 작업 안에서 `docs/architecture.md`를 갱신한다. 무엇을 어디에 고칠지는 [development-guide.md의 문서 갱신 규칙](docs/development-guide.md#문서-갱신-규칙)을 따른다.
2. 작업 방식이나 규칙이 바뀌면 이 파일(`AGENTS.md`)이나 `docs/development-guide.md`를 갱신한다.
3. 새 문서를 `docs/`에 추가하면 위 문서 목록에도 추가한다.
4. 펫의 형태, 부위, 동작, 성장, 저장이나 개발 도구를 바꾸면 `docs/pet-development.md`의 해당 설명과 작업 기록도 갱신한다. 새 채팅에서 구현 상태와 남은 작업을 바로 파악할 수 있어야 한다.
5. 캐릭터, 그림체, 단계, 종족, 품종, 성격에 관한 결정이 바뀌면 같은 작업 안에서 `docs/eolla-rules.md`를 먼저 고친다. 사용자가 늘 최신으로 두라고 했다.
6. `CLAUDE.md`는 `@AGENTS.md`만 담는다. Claude와 Codex가 같은 지시를 읽도록 에이전트 지시는 항상 이 파일에 쓴다.

## 두 앱을 함께 고친다 (필수)

macOS 앱은 이 저장소(`eolla`)에, Windows 앱은 별도 저장소 `eolla-windows`에 있다. 로컬 경로는 이 저장소와 나란히 `../eolla-windows`다. 앞으로 모든 기능 추가와 동작 변경은 두 앱에 모두 반영한다.

1. 사용자에게 보이는 기능, 펫 동작, 성장 규칙, 저장 형식, 리소스 JSON을 바꾸면 `../eolla-windows`도 같은 작업 안에서 고친다. 한쪽만 고치고 끝내지 않는다.
2. 두 저장소의 커밋과 푸시는 항상 같이 한다. 이 저장소를 커밋하면 `eolla-windows`에도 대응하는 커밋을 만들고, 푸시도 둘 다 한다. 승인 규칙(Git 절 2번)은 두 저장소에 똑같이 적용한다.
3. 리소스 원본은 이 저장소의 `eolla/Resources`다. `eolla-windows/Resources`는 복사본이라 직접 고치지 않는다. JSON을 바꾸면 동기화 스크립트로 복사본을 맞추고 같이 커밋한다.
4. macOS 전용 기능(iCloud, StoreKit, WeatherKit, 메뉴 막대 등)을 Windows에서 바꾼 방식은 [docs/feature-windows.md](docs/feature-windows.md)에 있다. 대응이 없거나 일부러 뺀 기능은 같은 문서에 이유와 함께 적는다.
5. Windows 앱을 빌드하거나 실행할 수 없어 반영을 못 하면, 건너뛰지 말고 `docs/feature-windows.md`의 "Windows에 아직 반영되지 않은 변경" 표에 적고 최종 답변에서 알린다.
6. 새 기능을 시작하기 전에 [docs/feature-windows.md](docs/feature-windows.md)를 읽는다. `../eolla-windows`가 없으면 사용자에게 알린다.
7. Jira 이슈로 하는 작업은 그 이슈의 라벨에 붙은 운영체제(`macOS`, `Windows`)만 검토하고 고친다(사용자 결정, 2026-11-27). 위 1번과 2번보다 먼저다. 라벨이 `macOS`뿐이면 Windows는 고치지 않고, 사용자에게 보이는 변경이면 `docs/feature-windows.md`의 "Windows에 아직 반영되지 않은 변경" 표에 적는다. 라벨이 없으면 사용자에게 묻는다.

## 관리자 페이지와 서버도 같이 맞춘다 (필수)

관리자 페이지는 `../eolla-admin`(admin.eolla.hidly.dev), 서버는 `../eolla-server`(api.eolla.hidly.dev)에 있다. 관리자 페이지의 "종 목록", "서비스 구조", "API" 탭은 이 앱과 서버를 그대로 보여 주므로 앱이 바뀌면 같은 작업 안에서 맞춘다(사용자 결정, 2026-12-06).

1. 종족, 종, 털색, 아이템(`eolla/Resources`의 JSON)을 더하거나 바꾸면 `../eolla-server`에서 `npm run catalog:sync`, `../eolla-admin`에서 `npm run thumbs:sync`를 돌려 커밋한다. 서버 목록이 선물 검사와 관리자 페이지의 종 목록을, 그림이 종 목록과 아이템 카드를 만든다.
2. 화면, 탭, 메뉴, 설정 항목을 더하거나 빼면 `../eolla-admin/src/ia.ts`(서비스 구조)를 고친다. 원본은 이 저장소 `docs/architecture.md`의 화면 절이다.
3. 서버 계약(피드백, 선물, 코드, 아이템 정의)이 바뀌면 `../eolla-server/docs/api.md`를 먼저 고치고 세 저장소를 같이 맞춘다. 관리자 페이지의 API 탭(`../eolla-admin/src/apis.ts`)도 고친다.
4. 관리자 페이지는 `main`에 푸시하면 Cloudflare Pages가 배포한다. 서버는 `main`에 푸시하면 배포되므로 `npm test`를 먼저 돌린다. 커밋과 푸시 승인 규칙(Git 절 2번)은 같다.

## 이전 버전 사용자 보호 (필수)

작업 때문에 이전 버전을 쓰던 사용자가 아이템을 잃거나 손해를 볼 수 있으면 반드시 사용자에게 알린다(사용자 결정, 2026-12-03).

1. 손해에 들어가는 것: 펫, 알, 도감 기록, 앱 내 구입으로 받은 것, 키운 시간과 단계, 고른 모습과 털색, 설정을 잃거나 되돌리거나 잘못 바꾸는 것. 구입을 복원하지 못하거나 다시 사야 하는 것도 들어간다.
2. 확인할 사용자: 새 버전으로 업데이트하는 사람, iCloud로 이어진 두 Mac에서 서로 다른 버전을 쓰는 사람(새 버전이 쓴 데이터를 옛 버전이 읽는 경우), 업데이트하지 않고 옛 버전을 계속 쓰는 사람, Windows판을 쓰는 사람.
3. 특히 볼 변경: 저장 형식(키 이름, 값 형식, 필드 삭제), iCloud 합치기, 앱 내 구입과 복원, 성장 규칙과 시간 계산, 리소스 JSON에서 종, 품종, 색, 모습 id를 바꾸거나 빼는 것.
4. 가능성을 찾아도 작업은 멈추지 않고 이어 간다. 대신 작업 도중에 바로 알리고 최종 답변 맨 앞에도 적는다. 다른 글에 묻히지 않게 마크다운 1단계 제목(`# `)으로 아주 크게 쓴다(사용자 요청). 그 아래에 누가, 무엇을, 어떤 순서에서 잃는지와 막는 방법을 적는다.
5. 저장, iCloud, 구입, 성장, 리소스 JSON에 닿는 작업이면 손해가 없을 때도 최종 답변에 확인한 결과를 한 줄로 적는다.

## 스택

Swift 5 언어 모드, SwiftUI, Xcode 27.2, macOS 15.0 이상. 외부 패키지는 사용 통계용 Firebase Analytics 하나만 쓴다(사용자 결정, 2026-11-17). 다른 패키지는 사용자에게 먼저 묻는다. 15보다 새로운 API는 `#available`로 감싸고 대체 모습을 둔다

1. `xcodebuild -project eolla.xcodeproj -scheme eolla -configuration Debug build`: 컴파일 확인
2. 테스트 타깃이 아직 없다. `xcodebuild test`는 쓸 수 없다
3. 실행은 Xcode에서 `eolla` 스킴을 선택하고 Run (Cmd+R)

## 코드 규칙

자세한 내용은 [docs/development-guide.md](docs/development-guide.md)를 본다.

1. 앱 코드는 `eolla/` 폴더에 둔다. 이 폴더는 Xcode 폴더 참조(동기화 폴더)라서 파일을 추가하면 타깃에 자동 포함된다. 프로젝트 파일을 직접 고치지 않는다
2. 기본 액터 격리가 `MainActor`다 (`SWIFT_DEFAULT_ACTOR_ISOLATION`). 백그라운드 작업은 `nonisolated`나 `@concurrent`로 명시한다
3. 앱 샌드박스와 Hardened Runtime이 켜져 있다. 네트워크, 파일 접근 등 새 권한이 필요하면 빌드 설정의 entitlement를 같이 바꾸고 문서에 적는다
4. 뷰마다 `#Preview`를 둔다
5. 화면을 만들거나 바꾸면 [docs/accessibility.md](docs/accessibility.md)의 "화면을 만들 때 지킬 것"을 따른다. VoiceOver, 음성 명령, 충분한 대비를 App Store Connect에 지원한다고 표시하므로 이 셋을 깨뜨리면 안 된다
6. 서버 API를 쓰는 기능은 그 API가 안 돼도 앱을 쓸 수 있어야 한다(사용자 결정, 2026-12-17). 켤 때나 화면을 열 때 응답을 기다리며 막지 않고, 받은 것은 이 Mac에 기억해 두었다가 보이고, 실패하면 한 줄 안내만 띄운 뒤 다음 확인에서 다시 묻는다. 요청에는 시간 제한을 둔다. 자세한 것은 [docs/development-guide.md](docs/development-guide.md)의 "서버를 쓰는 기능"에 있다

## Git

1. 브랜치는 작업 브랜치(`feat/*`, `fix/*` 등), `develop`, `stage`, `main` 순서로 한 단계씩 PR로 올린다. 작은 수정도 `develop`에 바로 커밋하지 않고 매번 `develop`에서 작업 브랜치를 따서 `develop`으로 PR을 올린다. `stage`는 TestFlight 내부 테스트, `main`은 App Store 출시용이다. 단계를 건너뛰지 않는다. `eolla-windows`는 베타라 당분간 지금처럼 `develop`에서 `main`으로 올린다 (자세한 내용은 [docs/github-convention.md](docs/github-convention.md))
2. 커밋, 푸시, PR 생성과 머지는 에이전트가 먼저 무엇을 할지 물어보고 사용자가 승인한 뒤에만 한다. 사용자가 요청에서 미리 승인했다면 묻지 않고 그 범위 안에서 한다. 승인은 그 작업에만 해당하고 다음 작업으로 이어지지 않는다. `develop`에서 `stage`로, `stage`에서 `main`으로 가는 PR은 `gh`로 만들고 merge commit 방식으로 머지한다. `stage`에 머지하면 Xcode Cloud가 TestFlight 내부 테스트로, `main`에 머지하면 App Store Connect로 올린다([docs/architecture.md](docs/architecture.md)의 배포)
3. 커밋 메시지를 쓰거나 제안할 때는 반드시 [docs/commit-convention.md](docs/commit-convention.md)를 따른다
4. Issue나 PR을 작성하거나 초안을 제안할 때는 [docs/github-convention.md](docs/github-convention.md)를 따른다
5. 커밋 메시지와 PR 본문에 `Co-Authored-By`나 "Generated with ..." 같은 AI 표기를 절대 넣지 않는다. 에이전트 기본 템플릿에 있어도 제거한다
6. 저장소는 지금 비공개지만 나중에 공개한다(사용자 결정, 2026-11-17). "비공개라 괜찮다"고 판단하지 않는다. API 키, 서비스 설정 파일(`GoogleService-Info.plist` 등), 인증서, 비밀번호는 커밋하지 않고 `.gitignore`에 넣는다. Xcode Cloud에 필요하면 워크플로 비밀 환경 변수와 `ci_scripts/`로 빌드 때 만든다
7. 저장소는 공개해도 오픈 소스가 아니다. `LICENSE`는 보기만 허용하고 모든 권리를 보유한다(사용자 결정, 2026-12-21). 남의 코드, 그림, 글꼴을 넣을 때는 출처와 라이선스를 먼저 확인하고, 라이선스 원문을 함께 두고 `LICENSE` 5번에 적는다

## 작성 규칙 (모든 출력)

채팅 답변, 설명, 요약, 문서, 표, 제목, 목록, 주석 등 직접 작성하는 모든 텍스트에 항상 적용한다.

1. 가운데점(U+00B7, U+318D)을 쓰지 않는다. 쉼표, '및', '와', '과'로 바꾼다.
2. 긴 대시(U+2014, U+2013)를 쓰지 않는다. 마침표, 쉼표, 괄호로 바꾸거나 문장을 나눈다.
3. 화살표 기호(U+2192, U+2794) 등의 특수 문자를 쓰지 않는다.
4. 목록은 번호 목록을 우선 사용한다.
5. 문단은 내용이 바뀌는 지점에서 명확하게 나누고 문단 사이에 빈 줄을 넣는다.
6. 출력 전에 금지한 기호가 있는지 확인하고, 있으면 고친다. 이 규칙을 지켰다는 설명은 덧붙이지 않는다.
