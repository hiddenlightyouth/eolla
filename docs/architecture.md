# 아키텍처

코드의 현재 상태를 기록한 문서다. 기능을 추가하거나 동작을 바꾸면 같은 작업 안에서 이 문서도 갱신한다 ([문서 갱신 규칙](development-guide.md#문서-갱신-규칙)).

> 마지막 갱신: 2026-11-11, 프로젝트 초기 세팅 (Xcode 기본 템플릿 상태)

## 한눈에 보기

| 항목 | 값 |
| --- | --- |
| 플랫폼 | macOS (`SDKROOT = macosx`) |
| 최소 OS | macOS 27.2 (`MACOSX_DEPLOYMENT_TARGET`) |
| 언어 | Swift (`SWIFT_VERSION = 5.0`) |
| UI | SwiftUI |
| 빌드 도구 | Xcode 27.2, 새 형식 프로젝트 파일 `eolla.xcodeproj/project.xcproj` |
| 타깃 | `eolla` (application) 하나 |
| 스킴 | `eolla` |
| 구성 | Debug, Release (기본값 Release) |
| 번들 ID | `dev.hidly.eolla` |
| 버전 | `MARKETING_VERSION 1.0`, `CURRENT_PROJECT_VERSION 1` |
| 외부 의존성 | 없음 |
| 엔트리 | `eolla/eollaApp.swift` (`@main struct eollaApp`) |

## 구조

```
eolla/
├── .github/                    # Issue, PR 템플릿
├── docs/                       # 에이전트와 팀 공용 문서 (기획안은 planning.md, 그림은 images/)
├── AGENTS.md                   # 에이전트 지시 (CLAUDE.md가 import)
├── CLAUDE.md                   # @AGENTS.md
├── eolla.xcodeproj/
│   ├── project.xcproj          # 프로젝트 정의 (JSON 형식, 타깃과 빌드 설정)
│   └── project.xcworkspace/    # 워크스페이스 메타데이터
└── eolla/                      # 앱 소스 (동기화 폴더, 타깃 eolla에 자동 포함)
    ├── eollaApp.swift          # 앱 진입점, WindowGroup에 ContentView 표시
    ├── ContentView.swift       # 기본 화면 (지구본 아이콘과 "Hello, world!")
    └── Assets.xcassets/        # AppIcon, AccentColor
```

1. `project.xcproj`의 `files`에서 `eolla` 폴더가 `"kind": "folder"`로 등록되어 있어, 폴더 안 파일은 별도 등록 없이 타깃에 포함된다.
2. 아직 모듈 분리나 레이어 구분은 없다.

## 화면

| 화면 | 파일 | 설명 |
| --- | --- | --- |
| 메인 창 | `ContentView.swift` | `WindowGroup`의 루트 뷰. 템플릿 자리표시자 |

## 빌드 설정

주요 타깃 설정만 적는다. 전체는 `project.xcproj`를 본다.

| 설정 | 값 | 의미 |
| --- | --- | --- |
| `ENABLE_APP_SANDBOX` | YES | 앱 샌드박스 사용 |
| `ENABLE_USER_SELECTED_FILES` | readonly | 사용자가 고른 파일만 읽기 허용 |
| `ENABLE_HARDENED_RUNTIME` | YES | 공증 배포 전제 |
| `REGISTER_APP_GROUPS` | YES | App Group 등록 |
| `CODE_SIGN_STYLE` | Automatic | 자동 서명 |
| `DEVELOPMENT_TEAM` | P8M6R4LTDG | 서명 팀 |
| `GENERATE_INFOPLIST_FILE` | YES | Info.plist를 빌드 설정에서 생성 (별도 파일 없음) |
| `SWIFT_DEFAULT_ACTOR_ISOLATION` | MainActor | 선언의 기본 격리가 MainActor |
| `SWIFT_APPROACHABLE_CONCURRENCY` | YES | Approachable Concurrency 기능 사용 |
| `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY` | YES | import한 모듈의 멤버만 보임 |
| `STRING_CATALOG_GENERATE_SYMBOLS` | YES | String Catalog 심볼 생성 |
| `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` | YES | 에셋 심볼 생성 (`Color.accent` 등) |

1. 네트워크 클라이언트, 파일 쓰기 등 샌드박스 권한이 더 필요해지면 이 표와 빌드 설정을 같이 바꾼다.
2. 로컬라이제이션은 개발 언어 `en`, 지원 `Base`만 있다.

## 로컬 실행

1. Xcode 27.2에서 `eolla.xcodeproj`를 열고 `eolla` 스킴으로 Run.
2. 명령줄 빌드: `xcodebuild -project eolla.xcodeproj -scheme eolla -configuration Debug build`
3. 서명 팀이 `P8M6R4LTDG`로 고정되어 있어, 다른 계정에서 빌드하면 서명 단계에서 실패할 수 있다.

## 알려진 이슈 / 결정 대기

| 항목 | 현재 상태 | 영향 |
| --- | --- | --- |
| 테스트 타깃 없음 | 단위, UI 테스트 타깃이 없다 | 자동 검증 수단이 빌드뿐 |
| 템플릿 자리표시자 | `ContentView`가 기본 "Hello, world!" | 실제 기능 없음 |
| 공유 스킴 없음 | 스킴이 사용자별(`xcuserdata`)로만 있고 git에서 제외됨 | 다른 환경이나 CI에서 `-scheme eolla`가 자동 생성에 의존. 필요하면 Xcode에서 스킴을 Shared로 바꿔 커밋 |
| 기획 대비 미구현 | 기획안(`planning.md`)의 투명 창, 메뉴 막대, 펫 그리기가 아직 코드에 없다 | 현재 앱은 일반 창 하나만 띄운다 |
