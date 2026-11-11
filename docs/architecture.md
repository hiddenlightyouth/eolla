# 아키텍처

코드의 현재 상태를 기록한 문서다. 기능을 추가하거나 동작을 바꾸면 같은 작업 안에서 이 문서도 갱신한다 ([문서 갱신 규칙](development-guide.md#문서-갱신-규칙)).

> 마지막 갱신: 2026-11-11, 어두운 반투명 창과 네이티브 Liquid Glass 조작부 적용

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

| 위치 | 역할 |
| --- | --- |
| `eolla/eollaApp.swift` | 앱 진입점, 메인 창, 메뉴 막대, 앱 수명 관리, Debug 펫 작업실 |
| `eolla/HabitatBackdrop.swift` | 창 뒤 데스크톱 합성, 어두운 반투명 배경과 투명도 줄이기 대응 |
| `eolla/ContentView.swift` | 첫 만남과 관리 화면, 설정, 만난 친구들, 도움말 |
| `eolla/PetStore.swift` | ObservableObject 상태, 성장 시간, 입력과 발열 반응, Codable 저장 |
| `eolla/PetScene.swift` | 모델 JSON 해석, SceneKit 렌더링, 부위별 동작과 색, PetSCNView 표면 hit test |
| `eolla/DesktopPetController.swift` | 투명 NSPanel, 표면 기준 마우스 라우팅, 드래그와 화면 안 위치 보정 |
| `eolla/Resources/pet-models.json` | 알, 아기, 어린이와 다섯 종의 청소년 및 성체, 총 13개 모델 |
| `scripts/pet-model-definitions.js` | 원본 단계 시안에서 가져온 수정 가능한 모델 정의 |
| `scripts/import-pet-models.mjs` | 모델 정의를 앱용 JSON으로 재생성 |
| `scripts/check-pet-hit-testing.swift` | 13개 모델의 표면 판정, 투명 여백과 숨긴 모델 검증 |
| `scripts/check-pet-state.swift` | 별도 임시 저장소를 쓰는 성장과 저장 검증 프로그램 |
| `references/pet/` | 후속 행동 이식을 위한 원본 TypeScript 참고 코드 |
| `eolla/Assets.xcassets/` | 알 모델로 만든 AppIcon, AccentColor 자리 |
| `eolla/Localizable.xcstrings` | 화면 문구의 한국어와 영어 번역 (String Catalog) |
| `eolla/InfoPlist.xcstrings` | 앱 이름 번역. 한국어 "얼라", 영어 "eolla" |

1. 동기화 폴더 아래 Swift와 JSON은 프로젝트 파일을 직접 수정하지 않고 타깃에 포함한다.
2. 앱은 SwiftUI, AppKit, SceneKit과 Foundation을 사용한다. 외부 패키지와 웹뷰는 없다.
3. `PetStore`는 시간과 시스템 입력을 기분으로 바꾼다. `PetSceneController`는 모델 ID, 색, 기분과 움직임 설정만 받는다.
4. 모든 관리 화면과 바탕화면은 같은 store를 관찰한다. 각 SceneKit 장면은 독립적이다.
5. 모델의 원본과 확장 방법은 [펫 개발 문서](pet-development.md)를 읽는다.

## 화면

| 화면 | 구현 | 설명 |
| --- | --- | --- |
| 온보딩 | `PetOnboardingView` | 펫이 없을 때의 첫 화면. 알 도착, 다 자란 모습 미리 보기, iCloud 보관 동의, 이름 짓기를 아래의 "다음"으로 넘긴다. 단계마다 펫, 제목, 본문, 버튼이 차례로 나타났다가 사라진다. 로고와 상단 버튼은 없다 |
| 관리 | `ContentView` | 분양 후 이름, 표시와 숨김. 성체이면 새 알 선택 |
| 설정 | `PetSettingsView` | 색, 크기, 움직임 줄이기, iCloud에 보관, 위치 초기화, 파양하기 |
| 만난 친구들 | `PetCollectionView` | 새 알로 교체한 성체를 보관한 목록 |
| 도움말 | `PetHelpView` | 성장, 인사, 드래그, 숨기기, 이름, 위치 찾기, 저장 안내 |
| 바탕화면 펫 | `DesktopPetView`, `DesktopPetController` | 실제 펫 표면에서 클릭 인사, 드래그와 우클릭 숨김. 투명 여백은 뒤 앱으로 통과 |
| 메뉴 막대 | `PetMenuView` | 현재 모습, 표시 토글, 메인 창 열기와 종료 |
| 펫 작업실 | `PetLabView` | Debug 전용. 13개 모델, 5가지 반응, 색과 특별 무늬를 실제 저장과 독립적으로 확인 |

메인 창은 850 x 610 포인트 고정 크기이며 크기를 조절할 수 없다. 메인 창을 닫아도 앱은 종료하지 않는다. 메뉴 막대의 종료 또는 앱 종료 명령으로 끝낸다. 메인 화면에는 이름 아래에 함께한 시간(앱을 켜 둔 누적 시간)을 시간과 분으로 크게 표시한다. 성장 단계 이름과 남은 시간은 표시하지 않는다. 관리 화면, 설정, 만난 친구들, 메뉴 막대와 작업실은 흑연색 다크 팔레트를 사용한다. `HabitatSurface`의 `NSVisualEffectView`는 behindWindow 모드로 실제 창 뒤 내용을 흐리게 합성하고 검정 틴트를 겹친다. 창을 투명하게 설정하고 시스템 투명도 줄이기가 켜지면 불투명 흑연색으로 전환한다.

상단 설정 및 보관 버튼과 주요 동작 버튼에는 SwiftUI의 실제 `glassEffect`를 사용한다. 메뉴 막대 화면은 펫 이름, 아이콘 세 개(보이기와 숨기기, 앱 열기, 종료)의 유리 묶음과 펫만 보여 준다. 글자 버튼과 토글은 없고 각 아이콘에 도움말과 접근성 이름을 붙였다. 숨긴 동안에는 펫을 흐리게 표시한다. 배경 블러와 Liquid Glass 조작부는 서로 다른 역할이다. 원형 장식, 색 그림자와 장식용 배지는 제거했다. 글자는 세 단계의 중성색으로 구분하며 펫의 색을 시선의 중심으로 둔다. 메인 화면의 알은 closeUp 카메라로 조금 크게 보여 주며, 바탕화면 펫의 크기와 클릭 판정에는 영향을 주지 않는다.

## 상태와 저장

1. 온보딩의 분양 받기 버튼으로 무작위 종의 알을 입양한다. 성장 중에 다른 친구로 바꾸려면 설정의 파양하기로 현재 친구를 지우고 온보딩부터 다시 시작한다. 파양한 친구는 만난 친구들에 남지 않는다. 이름도 무작위로 정해지며 메인 화면에서 사용자가 바꿀 수 있다. 알, 아기, 어린이, 청소년, 성체를 실행 누적 시간으로 선택한다.
2. 앱이 켜져 있으면 숨겨도 자란다. 시스템 잠자기와 앱 종료 시간은 제외한다.
3. `SavedHabitat` 버전 1을 `UserDefaults`의 `eolla.habitat.v1`에 JSON Data로 저장한다. 같은 데이터를 iCloud 키 값 저장소(`NSUbiquitousKeyValueStore`)에도 올린다. 사용자가 온보딩이나 설정에서 iCloud 보관에 동의한 경우에만 동작한다(`PetPreferences.cloudSync`). 동의하지 않았거나 Mac에 iCloud 계정이 없으면 이 Mac에만 저장한다. 앱 안의 로그인 화면은 없다.
4. 15초 간격과 입양, 설정 변경, 잠자기, 정상 종료 시 저장한다. 손상 데이터를 읽으면 덮어쓰지 않고 안내한다.
5. 성체에서 새 알을 선택하면 현재 개체를 보관하고 미보유 종을 우선 배정한다. 전체 다섯 종을 모은 뒤에는 다시 무작위다.
6. 저장 포맷, 성장 경계, 색 슬롯, 관절과 검증 명령은 [펫 개발 문서](pet-development.md)에 상세히 기록한다.

## 빌드 설정

주요 타깃 설정만 적는다. 전체는 `project.xcproj`를 본다.

| 설정 | 값 | 의미 |
| --- | --- | --- |
| `ENABLE_APP_SANDBOX` | YES | 앱 샌드박스 사용 |
| `ENABLE_USER_SELECTED_FILES` | readonly | 사용자가 고른 파일만 읽기 허용 |
| `ENABLE_HARDENED_RUNTIME` | YES | 공증 배포 전제 |
| `REGISTER_APP_GROUPS` | YES | App Group 등록 |
| `CODE_SIGN_ENTITLEMENTS` | eolla/eolla.entitlements | iCloud 키 값 저장소 권한 (`com.apple.developer.ubiquity-kvstore-identifier`) |
| `CODE_SIGN_STYLE` | Automatic | 자동 서명 |
| `DEVELOPMENT_TEAM` | P8M6R4LTDG | 서명 팀 |
| `GENERATE_INFOPLIST_FILE` | YES | Info.plist를 빌드 설정에서 생성 (별도 파일 없음) |
| `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption` | NO | 면제 대상이 아닌 암호화를 쓰지 않음. App Store Connect의 수출 규정 질문을 건너뜀. 자체 암호화를 넣으면 다시 검토 |
| `INFOPLIST_KEY_LSApplicationCategoryType` | public.app-category.entertainment | 앱 카테고리 (엔터테인먼트). App Store 업로드에 필수 |
| `SWIFT_DEFAULT_ACTOR_ISOLATION` | MainActor | 선언의 기본 격리가 MainActor |
| `SWIFT_APPROACHABLE_CONCURRENCY` | YES | Approachable Concurrency 기능 사용 |
| `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY` | YES | import한 모듈의 멤버만 보임 |
| `STRING_CATALOG_GENERATE_SYMBOLS` | YES | String Catalog 심볼 생성 |
| `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` | YES | 에셋 심볼 생성 (`Color.accent` 등) |

1. 네트워크 클라이언트, 파일 쓰기 등 샌드박스 권한이 더 필요해지면 이 표와 빌드 설정을 같이 바꾼다.
2. 로컬라이제이션은 String Catalog를 쓰고 한국어와 영어를 지원한다. 개발 언어는 `en`이고 코드의 문구(키)는 한국어다. `Localizable.xcstrings`에 키마다 `en`과 `ko` 값을 모두 적는다. 시스템 언어가 한국어면 한국어, 그 밖에는 영어로 표시한다.
3. 앱 이름은 `InfoPlist.xcstrings`의 `CFBundleDisplayName`과 `CFBundleName`으로 정한다. 한국어는 "얼라", 영어는 "eolla"다. 화면 왼쪽 위 로고는 번역하지 않고 항상 "eolla"다. 무작위 펫 이름 목록도 언어별로 다르다.

## 로컬 실행

1. Xcode 27.2에서 `eolla.xcodeproj`를 열고 `eolla` 스킴으로 Run.
2. 명령줄 빌드: `xcodebuild -project eolla.xcodeproj -scheme eolla -configuration Debug build`
3. 서명 팀이 `P8M6R4LTDG`로 고정되어 있어, 다른 계정에서 빌드하면 서명 단계에서 실패할 수 있다.

## 배포 (Xcode Cloud)

1. `main`에 푸시되면 Xcode Cloud가 `eolla` 스킴을 Release로 아카이브하고 App Store Connect에 올린다. 워크플로 설정은 저장소가 아니라 App Store Connect에 저장되며, Xcode의 Report navigator 또는 App Store Connect의 Xcode Cloud 탭에서 고친다.
2. Xcode Cloud는 공유 스킴만 인식한다. 스킴은 `eolla.xcodeproj/xcshareddata/xcschemes/eolla.xcscheme`에 있으며 커밋해야 한다.
3. 빌드 번호(`CFBundleVersion`)는 Xcode Cloud가 빌드마다 자동으로 올린다. 저장소의 `CURRENT_PROJECT_VERSION`은 로컬 아카이브용이다. 버전(`MARKETING_VERSION`)은 직접 올린다.
4. 서명은 Xcode Cloud의 클라우드 서명을 쓴다. iCloud 권한이 있는 App ID가 개발자 계정에 등록되어 있어야 한다.

## 알려진 이슈 / 결정 대기

| 항목 | 현재 상태 | 영향 |
| --- | --- | --- |
| 테스트 타깃 없음 | 독립 상태 검증 프로그램과 빌드로 확인 | 자동 UI 및 장시간 성장 테스트는 없음 |
| 세부 행동 | 앉은 모델 기반 기본 반응 구현 | 걷기, 감은 눈, 매달림 전용 자세, 부화 연출과 다수 종 고유 동작은 후속 이식 |
| 화면 공유 | 바탕화면 펫이 스크린샷, 녹화와 화면 공유에 그대로 보임 | 공유 중에 숨기려면 공유 감지와 자동 숨김 필요 |
| 전체 화면과 화면 구성 | fullScreenNone 및 위치 보정 구현 | 전체 화면, Stage Manager, 다중 모니터 실기 검증 필요 |
| 투명 영역 입력 | 현재 3D 표면 hit test와 창 입력 통과 전환 구현 | 최대 한 번의 60 Hz 갱신 간격만큼 전환 지연 가능. 빠른 경계 클릭과 앱 간 드래그는 실기 추가 확인 필요 |
| 콘텐츠 확장 | JSON 외형 데이터 분리 완료 | 새 종 등록과 동작은 아직 Swift 수정 필요. 외부 콘텐츠 로딩 없음 |
| 저장 복구 | 손상 원본 보존과 안내 | 복구 및 내보내기 UI와 향후 migration 필요 |
| 원본 재현 차이 | 시안 형태를 이식 | 종별 tone 보정과 원본의 전체 동작은 미이식 |
| iCloud 보관 | 코드와 권한 추가, 서명 빌드에 iCloud 권한 포함 확인 | 실제 기기 간 동기화는 미검증. 새 환경에서는 iCloud 권한이 든 프로비저닝 프로파일이 필요하므로 Xcode에서 한 번 Run하거나 `xcodebuild -allowProvisioningUpdates`를 쓴다 |
| 계정과 부가 기능 | Apple 로그인, 날씨, CPU 표시와 자동 실행 없음 | 계정 보관은 iCloud로 대신한다 |
| 배포와 접근성 | 알 모델로 만든 앱 아이콘 등록, 주요 버튼 접근성 이름 설정 | VoiceOver 실기 검증과 배포 점검 필요 |
| 공유 스킴 없음 | 사용자별 스킴은 git 제외 | 다른 환경과 CI는 스킴 자동 생성에 의존 |
