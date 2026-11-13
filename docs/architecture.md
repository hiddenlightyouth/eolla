# 아키텍처

코드의 현재 상태를 기록한 문서다. 기능을 추가하거나 동작을 바꾸면 같은 작업 안에서 이 문서도 갱신한다 ([문서 갱신 규칙](development-guide.md#문서-갱신-규칙)).

> 마지막 갱신: 2026-11-13, 로그인 시 자동 실행을 최초 실행 기본값으로 등록(SMAppService, 사용자 해제 유지, 시스템 승인과 오류 안내). 들기와 걷기 방향 전환 연결, 창 이동을 장면과 같은 화면 박자로 통합, 이동 중 표면 검사 빈도 축소. 같은 날 입력 재개 시 시선 전환 제거, 정면 좌우 반전 완화, 들 때 맥북 낙하, 메뉴 막대 빠른 조작과 설정 바로 열기. 같은 날 App Store 심사 대비 정리(Cmd+Q 표준 종료, 디스코드 삭제, 화면 켜짐 인사, 같이 일하기 설정, 위치 문구, 쓰지 않는 권한 제거, 개인정보 매니페스트와 글꼴 라이선스 추가). 같은 날 쓰다듬기, 화면 켜짐 인사, 배터리 반응, 화면 공유에서 숨기기(설정), 앱 언어 고르기 추가. 이전 2026-11-12, 숨긴 동안과 자는 동안의 메뉴 막대 아이콘, 메뉴 막대 알 움직임, 맥북 보기(타이핑을 따라 일하는 펫) 추가. 이전: 관리 창은 첫 실행에만 뜨고 평소에는 메뉴 막대와 바탕화면 펫만 남는 방식(LSUIElement)으로 변경, 들었다 놓을 때 끊김 정리(클릭 판정 주기, 메뉴 막대 아이콘, 모델 측정 캐시)

## 한눈에 보기

| 항목 | 값 |
| --- | --- |
| 플랫폼 | macOS (`SDKROOT = macosx`) |
| 최소 OS | macOS 15.0 (`MACOSX_DEPLOYMENT_TARGET`). 유리 효과는 macOS 26 이상에서만 쓰고 15에서는 반투명 재질로 대신한다 |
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
| `eolla/eollaApp.swift` | 앱 진입점, 메인 창, 메뉴 막대, 앱 수명 관리(`AppDelegate`: store 소유, 창이 열려 있을 때만 Dock에 나타나게 하는 전환), Debug 펫 작업실 |
| `eolla/HabitatBackdrop.swift` | 창 뒤 데스크톱 합성, 어두운 반투명 배경과 투명도 줄이기 대응 |
| `eolla/ContentView.swift` | 첫 만남과 관리 화면, 설정, 만난 친구들, 도움말 |
| `eolla/PetStore.swift` | ObservableObject 상태, 성장 시간, 입력, 발열, 날씨, 장소 반응, 먹이(`feed`, `PetMeal`), Codable 저장 |
| `eolla/PetScene.swift` | 모델 JSON 해석, SceneKit 렌더링, 부위별 동작과 색, 매 프레임 자세를 계산하는 움직임(`tick`, 화면 박자에 맞춘 초당 60번: 방향 돌기, 화면 위치에 따른 방향과 스스로 고르는 시선(정면, 반대쪽, 위, 아래), 정면을 지날 때 꼬리를 몸 뒤로 넘기며 왼쪽 거울상으로 바꾸는 3D 돌기, 걸음과 달리기, 매달리기와 꼬리 떨어지기, 바닥 그림자), 자세 모델 캐시, PetSCNView 표면 hit test |
| `eolla/DebugPanel.swift` | Debug 전용 디버그 패널과 Cmd+D 명령. 상태 보기, 시간 조절, 반응 재생, 경계 보기 |
| `eolla/PetContent.swift` | 종족 데이터 읽기(`PetFamily`, 식성 `diet`), 음식 데이터(`PetFood`), 성장 단계(`PetStage`), 종 뽑기와 종 이름, 분류 이름 |
| `eolla/PetWeather.swift` | WeatherKit 현재 날씨 받기(`WeatherWatcher`), 날씨 분류(`PetWeather`), 위치 권한 상태(`LocationAccess`) |
| `eolla/PetPlaces.swift` | 익숙한 곳 기록(`PlaceBook`, 약 3km 칸별 머문 시간)과 위치 받기(`PlaceWatcher`) |
| `eolla/PetUI.swift` | 화면 공통 부품: 펫 무대 바탕(`PetStageBackground`), 주요 버튼(`PetPrimaryButton`), 보조 버튼(`PetSoftButton`), 돌보기 줄(`PetCareRow`), 단계별 펫 크기(`stageFill`). 무채색이고 색은 펫에게만 있다 |
| `eolla/MenuBarIcon.swift` | 메뉴 막대 알 아이콘(보통, 금 간 알, 숨긴 동안의 빈 알껍데기, 자는 동안의 z)을 18pt 벡터로 그리는 템플릿 이미지와 VoiceOver 설명. 가끔 하는 움직임(`MenuBarMotion`: 데굴, 움찔, 폴짝)과 숨기기, 보이기 전환(윗부분이 날아가고 다시 닫힘)의 장면 목록 |
| `eolla/PetBattery.swift` | 배터리 읽기(IOKit 전원 정보, 권한 없음). 내장 배터리의 잔량과 전원 연결. 데스크톱 Mac은 없음 |
| `eolla/LaunchAtLogin.swift` | 로그인 시 자동 실행 등록과 해제(`SMAppService.mainApp`), 시스템 상태 읽기와 로그인 항목 설정 열기 |
| `eolla/AppLanguage.swift` | 앱 언어 고르기(시스템 설정 따르기, 한국어, English). 이 앱의 `AppleLanguages`에 저장하고 다시 열어 적용 |
| `eolla/PetWork.swift` | 맥북 보기 상태(`PetWork`: 치기, 빨리, 생각, 기지개)와 키 누른 횟수만 세는 `TypingMeter`(권한 없음, 어떤 키인지 모름), 맥북 규칙의 숫자. 설정의 같이 일하기(`PetPreferences.workAlong`, 기본 켜짐)를 끄면 횟수도 읽지 않는다 |
| `eolla/PrivacyInfo.xcprivacy` | 개인정보 매니페스트. 추적 없음, 수집 데이터 없음, 사유 신고 API 둘(UserDefaults `CA92.1`, 시스템 가동 시간 `35F9.1`) |
| `eolla/Resources/Fonts/Pretendard-LICENSE.txt` | Pretendard 글꼴의 SIL Open Font License 원문. 앱 번들에 같이 담는다 |
| `eolla/PetLaptop.swift` | 같이 일할 때 꺼내는 블록 맥북(바닥판, 경첩으로 여닫는 뚜껑, 빛나는 코드 줄, 얼굴을 비추는 화면 빛(방향광. 점광원은 디버그 실행의 Metal 검증에서 멈춰 쓰지 않는다), 뚜껑의 알 스티커) |
| `eolla/Resources/foods.json` | 음식 목록(이름, 간식과 마실 것, 모델 이름) |
| `eolla/Resources/food-models.json` | 음식 블록 모델 넷(귀뚜라미, 과일 퓨레, 채소, 물그릇). `scripts/food-models.mjs`로 만든다 |
| `eolla/Resources/lizard.family.json` | 도마뱀 종족 데이터: 분류, 이름, 단계별 모델 규칙, 종 다섯 개와 비중, 식성(먹는 음식과 종마다 좋아하는 음식) |
| `eolla/PetEffects.swift` | 반짝임, 비와 눈 같은 겹침 효과. 모델과 무관하게 재사용하며 클릭 판정에서 제외. 먹이 블록의 클릭 제외 마스크(`foodMask`)도 여기 둔다 |
| `eolla/DesktopPetController.swift` | 투명 NSPanel, 표면 기준 마우스 라우팅, 드래그와 화면 안 위치 보정, 놓아 둔 자리 둘레 돌아다니기 |
| `eolla/Resources/pet-models.json` | 알, 아기, 꼬마와 두 종 어른의 앉기, 걷기, 잠 자세, 총 13개 모델. 눈꺼풀(감은 눈) 부위 포함. 생성물이라 직접 고치지 않는다 |
| `scripts/models/build.mjs` | 펫 모델 생성 입구. 종족 파일의 앉은 모델에 걷기와 잠 자세, 감은 눈, 혀를 더해 `pet-models.json`을 쓴다 (`node scripts/models/build.mjs`) |
| `scripts/models/face.mjs` | 얼굴 공식(점 눈, 진한 볼, 감은 눈). 값 하나를 고치면 모든 종족에 반영된다 |
| `scripts/models/voxel.mjs`, `shapes.mjs` | 블록 쌓기 도구와 여러 종족이 같이 쓰는 부품(꼬리 선, 발, 기울기) |
| `scripts/models/poses.mjs` | 앉은 모델에서 걷기와 C자 잠 자세를 만든다(머리는 그대로 옮기고 몸통, 다리, 꼬리를 새로 쌓음) |
| `scripts/models/species/*.mjs` | 종족 파일(알, 도마뱀). 새 종족은 여기에 파일을 더하고 `build.mjs`의 목록에 넣는다 |
| `scripts/friend-models-draft.mjs`, `friend-rough-draft.mjs` | 고양이, 강아지, 코끼리, 거북이 확정 초안(앱에는 아직 없음) |
| `scripts/food-models.mjs` | 음식 블록 모델 생성기 |
| `scripts/check-pet-hit-testing.swift` | 37개 모델의 표면 판정, 투명 여백, 숨긴 모델, 효과와 먹이의 클릭 제외 검증 |
| `scripts/fixtures/test-turtle.family.json` | 데이터만으로 새 종족이 들어오는지 확인하는 시험용 종족(앱에는 넣지 않음) |
| `scripts/check-pet-state.swift` | 별도 임시 저장소를 쓰는 성장, 저장, 먹이, 날씨 분류, 익숙한 곳 검증 프로그램 |
| `references/pet/` | 후속 행동 이식을 위한 원본 TypeScript 참고 코드 |
| `eolla/Assets.xcassets/` | 알 모델로 만든 AppIcon, AccentColor 자리 |
| `eolla/Localizable.xcstrings` | 화면 문구의 한국어와 영어 번역 (String Catalog) |
| `eolla/InfoPlist.xcstrings` | 앱 이름과 위치 사용 이유 번역. 한국어 "얼라", 영어 "Eolla" |

1. 동기화 폴더 아래 Swift와 JSON은 프로젝트 파일을 직접 수정하지 않고 타깃에 포함한다.
2. 앱은 SwiftUI, AppKit, SceneKit과 Foundation을 사용한다. 외부 패키지와 웹뷰는 없다.
3. `PetStore`는 시간과 시스템 입력을 기분으로 바꾼다. `PetSceneController`는 모델 ID, 색, 기분과 움직임 설정만 받는다.
4. 모든 관리 화면과 바탕화면은 같은 store를 관찰한다. 각 SceneKit 장면은 독립적이다.
5. 모델의 원본과 확장 방법은 [펫 개발 문서](pet-development.md)를 읽는다.

## 화면

| 화면 | 구현 | 설명 |
| --- | --- | --- |
| 온보딩 | `PetOnboardingView` | 펫이 없을 때의 첫 화면. 알 도착, iCloud 보관 동의, 이름 짓기(캡슐 입력란과 주사위). 주요 버튼은 밝은 캡슐(다음, iCloud에 보관, 함께 지내기), 아래에 단계 점 셋. 단계마다 펫, 제목, 본문, 버튼이 차례로 나타났다가 사라진다 |
| 관리 | `ContentView` | 창 전체가 무대다(Wallspace의 첫 화면 구도). 펫은 오른쪽에 크게 서고(바닥 빛만 있고 카드 없음), 왼쪽 아래에 함께한 날(작게), 이름(크게), 지금 모습 한 줄, 상태에 맞는 동작(쓰다듬기, 알 깨워 주기, 인사와 간식과 물, 성체면 새 알 받기), 숨기기와 보이기를 모은다. 오른쪽 위에 둥근 유리 버튼 셋(만난 친구들, 설정, 도움말). 로고와 앱 이름은 두지 않는다. 펫은 바탕화면 펫과 같은 걷기, 달리기, 들림을 보여 준다. 펫 우클릭 메뉴도 같다 |
| 설정 | `PetSettingsView` | 창 전체 화면(`PetPage`). 무채색 카드 넷(시작: 로그인 시 자동 실행, 모습: 크기, 움직임 줄이기, 화면 공유에서 숨기기, 같이 일하기, 언어, 바깥 세상: 날씨와 익숙한 곳, 보관: iCloud와 펫 불러오기). 토글은 오른쪽 끝. 위치 권한이 없으면 날씨(또는 익숙한 곳) 아래에 안내 칸과 버튼이 나온다. 거절한 상태면 "위치 설정 열기"가 시스템 설정의 위치 서비스를 열고, 아직 답하지 않았으면 "권한 허용하기"가 허용 창을 다시 띄운다(`PetStore.requestLocation`). 날씨 받기에 실패하면 "다시 시도"가 나온다. 처음부터 다시 시작하기는 맨 아래 빨간 글자로 따로 둔다. 색은 분양 때 정해져 바꿀 수 없다 |
| 만난 친구들 | `PetCollectionView`, `SpeciesCard`, `CollectionSky` | 창 전체 화면(`PetPage`)의 도감. 한 줄에 네 칸. 종족 섹션마다 모든 종의 칸(번호 `No. 01`부터)을 두고, 만난 종은 최근 친구의 모습, 이름, 종 이름, 만난 날, 만난 횟수를, 못 만난 종은 그림자와 물음표, "???"를 보여 준다. 지금 친구는 청소년부터 "함께하는 중"으로 나온다. 진행도는 종마다 별 하나(만난 종만 밝음)와 숫자다. 이 화면만 신비로운 밤하늘 분위기다(사용자 결정, 2026-11-12): 옅은 별과 위에서 내려오는 푸른 기운, 만난 친구 뒤로 번지는 제 색의 빛, 위쪽만 밝은 테두리(특별 무늬는 금빛), 못 만난 칸의 점선 테두리와 숨 쉬듯 밝아지는 빛. 포인터를 올리면 칸이 살짝 떠오른다. 움직임 줄이기에서는 멈춰 있다 |
| 도움말 | `PetHelpView` | 창 전체 화면(`PetPage`). 성장, 인사, 간식과 물, 자리 옮기기와 돌아다니기, 쉬게 하기와 부르기, 이름, 펫 불러오기, 저장. 기호는 옅은 둥근 사각 칸에 둔다 |
| 바탕화면 펫 | `DesktopPetView`, `DesktopPetController` | 실제 펫 표면에서 클릭 인사, 드래그와 우클릭 숨김. 투명 여백은 뒤 앱으로 통과. 우클릭 메뉴에 간식 주기(종족이 먹는 음식의 하위 메뉴)와 물 주기가 있고, 음식이 떨어지면 걸어가 먹고 반응한다. 부화를 기다리는 알은 `EggCallBubble` 느낌표를 띄우고 클릭하면 부화. 클릭하면 흰 말풍선(`SpeechBubble`)에 단계와 시간대에 맞는 한마디가 겹치지 않게 바뀌어 나온다(`PetStore.greetingLines`). 사용자가 컴퓨터를 쓰는 동안 놓아 둔 자리 양옆 110pt 안에서 걷기 자세로 돌아다닌다 |
| 메뉴 막대 | `PetMenuView`, `MenuBarIcon` | 폭 272pt. 이름, 펫 무대, 상태 문장과 돌보기 아래에 숨기기와 다시 보이기, 창 열기, 설정 버튼을 항상 같은 자리에 둔다. 숨긴 동안은 돌보기 줄을 접는다. 더보기에는 만난 친구들, 도움말, Debug 창과 종료를 둔다. 설정과 도감 및 도움말은 `PetStore.homePage`로 관리 창의 해당 화면을 바로 연다. 알 아이콘의 상태별 모습과 움직임은 유지한다 |
| 디버그 패널 | `DebugPanelView` | Debug 전용. Cmd+D로 여닫는 떠 있는 창. 실제 친구의 상태를 보고 시간을 돌린다. 기분 아홉 가지, 낯선 곳, 날씨 바꾸기, 위치 권한 상태 바꿔 보기, 음식 주기와 배부름 비우기 |
| 펫 작업실 | `PetLabView` | Debug 전용. 13개 모델, 5가지 반응, 색과 특별 무늬를 실제 저장과 독립적으로 확인 |

메인 창은 850 x 610 포인트 고정 크기이며 크기를 조절할 수 없다. 앱은 메뉴 막대와 바탕화면 펫으로 산다([앱 수명](#앱-수명)). 메인 창은 펫이 없는 첫 실행에만 저절로 뜨고, 닫아도 앱은 종료하지 않는다. 메뉴 막대의 종료로 끝낸다. 메인 화면의 함께한 시간은 작은 보조 줄로만 둔다(주인공은 펫과 이름). 성장 단계 이름과 남은 시간은 표시하지 않는다. 화면 원칙은 담백함이다: 무채색 바탕과 버튼, 색은 펫에게만 있다(사용자 결정, 2026-11-11). 만난 친구들만 예외로 밤하늘 분위기를 낸다. 글꼴은 Pretendard이고 자간 -2%, 줄 높이 150%다(`PetFont`, `petFont`, 사용자 결정 2026-11-12). 글꼴 파일은 `eolla/Resources/Fonts`에 담아 실행할 때 앱 안에서만 등록한다(SIL Open Font License). SF Symbols 기호와 Debug 화면은 시스템 글꼴을 쓴다. 설정, 만난 친구들, 도움말은 작은 시트를 띄우지 않고 메인 창 전체에 펼치며 왼쪽 위의 둥근 X나 Esc로 닫는다. 간격은 넉넉하게 둔다(창이 넓으므로 행 위아래 20pt, 묶음 사이 36pt 이상). 관리 화면, 설정, 만난 친구들, 메뉴 막대와 작업실은 흑연색 다크 팔레트를 사용한다. `HabitatSurface`의 `NSVisualEffectView`는 behindWindow 모드로 실제 창 뒤 내용을 흐리게 합성하고 검정 틴트를 겹친다. 창을 투명하게 설정하고 시스템 투명도 줄이기가 켜지면 불투명 흑연색으로 전환한다.

상단 설정 및 보관 버튼과 주요 동작 버튼에는 SwiftUI의 실제 `glassEffect`를 사용한다. 호출은 `PetUI.swift`의 `petGlass(in:)`와 `PetGlassGroup`으로 모았다. macOS 26 이상은 유리 효과이고, 유리 효과가 없는 macOS 15는 반투명 재질과 옅은 테두리로 대신한다. 메뉴 막대 화면은 펫 이름, 아이콘 세 개(보이기와 숨기기, 앱 열기, 종료)의 유리 묶음과 펫만 보여 준다. 글자 버튼과 토글은 없고 각 아이콘에 도움말과 접근성 이름을 붙였다. 숨긴 동안에는 펫을 흐리게 표시한다. 배경 블러와 Liquid Glass 조작부는 서로 다른 역할이다. 원형 장식, 색 그림자와 장식용 배지는 제거했다. 글자는 세 단계의 중성색으로 구분하며 펫의 색을 시선의 중심으로 둔다. 메인 화면의 알은 closeUp 카메라로 조금 크게 보여 주며, 바탕화면 펫의 크기와 클릭 판정에는 영향을 주지 않는다.

## 앱 수명

앱을 굳이 보고 있을 필요가 없고 조작은 메뉴 막대에서 다 되므로, 창은 처음에만 보여 주고 그 뒤로는 앱이 꺼진 것처럼 물러난다(사용자 결정, 2026-11-12). 실제로는 계속 돌고 있다.

1. 앱은 Dock 아이콘 없이 시작한다(`INFOPLIST_KEY_LSUIElement`). 펫이 없는 첫 실행에만 보통 앱으로 바꾸고 온보딩 창을 띄운다(`defaultLaunchBehavior`). 펫이 있으면 창 없이 메뉴 막대와 바탕화면 펫만 뜬다. 지난번에 열려 있던 창도 되살리지 않는다(`restorationBehavior(.disabled)`).
2. 관리 창(또는 Debug 창)이 열려 있는 동안에만 Dock과 앱 전환기에 나타난다. 창을 모두 닫으면 Dock에서 사라진다. `AppDelegate.updatePolicy`가 창이 key가 되거나 닫힐 때 `NSApp.setActivationPolicy`를 `.regular`와 `.accessory` 사이에서 바꾼다. 바탕화면 펫(NSPanel)과 메뉴 막대 창은 세지 않는다.
3. 창을 다시 여는 길은 둘이다. 메뉴 막대 더보기의 창 열기, 그리고 켜져 있는 앱을 Finder나 Spotlight에서 다시 실행하기(`applicationShouldHandleReopen`). 둘 다 `AppDelegate.showHome`으로 간다.
4. Cmd+Q는 macOS 표준대로 앱을 끝낸다(App Store 심사 대비, 2026-11-13). 창만 닫고 메뉴 막대에 남기려면 Cmd+W, 닫기 버튼, 앱 메뉴의 "메뉴 막대로 보내기"(단축키 없음)를 쓴다. 메뉴 막대 더보기의 종료도 앱을 끝낸다.
5. `PetStore`는 `AppDelegate`가 가진다. 창이 뜨지 않아도 실행 직후 바탕화면 펫을 만들어야 하기 때문이다. 창을 여는 동작(`openWindow`)은 늘 살아 있는 메뉴 막대 아이콘 화면(`MenuBarLabel`)이 `AppDelegate.openHome`에 넘겨 둔다.

6. 설정의 시작 카드에서 로그인 시 자동 실행을 켜거나 끈다(`LaunchAtLogin`, `SMAppService.mainApp`). 앱 시작 시 최초 한 번 자동 등록한다(`AppDelegate`, `configureDefault`). 이후 사용자가 앱이나 시스템 설정에서 끄면 다시 켜지 않는다. 최초 처리 여부만 이 Mac의 UserDefaults `eolla.launchAtLogin.configured`에 저장하며, 실패해도 다음 실행에서 반복 등록하지 않는다. 실패 안내는 공유 인스턴스로 설정 화면에 전달하며 사용자가 토글로 다시 시도할 수 있다. 이미 등록됐거나 승인 대기 중이면 그대로 둔다. 펫이 있으면 기존처럼 관리 창 없이 시작한다. 자동 실행의 켜짐 여부는 별도로 저장하거나 iCloud로 동기화하지 않고 시스템 상태를 읽는다. 설정 화면을 열거나 앱이 다시 활성화되면 갱신한다. 승인 대기 상태에서는 토글을 켠 채 승인 안내와 로그인 항목 열기 버튼을 표시하며, 등록이나 해제 실패 시 실제 상태와 오류 안내를 표시한다. 별도 helper와 entitlement는 필요 없다.

## 상태와 저장

1. 온보딩의 분양 받기 버튼으로 무작위 종의 알을 입양한다. 성장 중에 다른 친구로 바꾸려면 설정의 다시 시작하기로 현재 친구를 지우고 온보딩부터 다시 시작한다. 처음부터 다시 시작해 지운 친구는 만난 친구들에 남지 않는다. 이름도 무작위로 정해지며 메인 화면에서 사용자가 바꿀 수 있다. 알, 아기, 어린이, 청소년, 성체를 실행 누적 시간으로 선택한다. 알은 30분에서 멈춰 느낌표를 띄우고, 사용자가 누르면 부화한다(`PetRecord.hatched`).
2. 앱이 켜져 있으면 숨겨도 자란다. 시스템 잠자기와 앱 종료 시간은 제외한다.
3. `SavedHabitat` 버전 1을 `UserDefaults`의 `eolla.habitat.v1`에 JSON Data로 저장한다. 같은 데이터를 iCloud 키 값 저장소(`NSUbiquitousKeyValueStore`)에도 올린다. 사용자가 온보딩이나 설정에서 iCloud 보관에 동의한 경우에만 동작한다(`PetPreferences.cloudSync`). 동의하지 않았거나 Mac에 iCloud 계정이 없으면 이 Mac에만 저장한다. 앱 안의 로그인 화면은 없다.
4. 15초 간격과 입양, 설정 변경, 잠자기, 정상 종료 시 저장한다. 손상 데이터를 읽으면 덮어쓰지 않고 안내한다.
5. 어른에서 새 알을 선택하면 현재 개체를 보관하고 미보유 종을 우선 배정한다. 전체 두 종을 모은 뒤에는 다시 무작위다.
6. 저장 포맷, 성장 경계, 색 슬롯, 관절과 검증 명령은 [펫 개발 문서](pet-development.md)에 상세히 기록한다.

## 성능

하루 종일 켜 두는 앱이라 가만히 있을 때의 비용을 줄인다.

1. 성장 시간과 익숙한 곳의 머문 시간은 매초 늘지만 `@Published` 값에는 매초 쓰지 않는다. `PetStore`가 따로 모았다가(`pendingGrowth`, `pendingPlace`) 화면이 달라지는 경계(알의 금 15분과 25분, 단계 시작, 자라는 순간이 끝나는 30분 뒤)를 넘을 때와 저장할 때(15초마다)만 기록에 옮긴다(`flushGrowth`). 그래서 평소에는 모든 화면이 15초에 한 번만 다시 그려진다. 시간대 문구와 배부름 표시도 이 박자로 바뀐다. 친구가 바뀌는 동작(분양, 다시 시작, iCloud 합치기, 디버그 시간 조절)은 먼저 옮기고 시작한다.
2. 값이 같으면 `@Published`에 다시 쓰지 않는다(`greeting`, `mood`, `walking`). 같은 값을 써도 화면이 다시 그려지기 때문이다.
3. 관리 창에서 설정, 만난 친구들, 도움말을 펼치면 뒤에 가려진 펫 장면을 멈춘다(`PetSceneView.paused`, `PetSceneController.pause`). 장면의 동작과 프레임 구동이 모두 쉰다.
4. 푹 자는 동안(`asleep`)은 느린 숨쉬기뿐이라 초당 30장으로 그린다. 가만히 쉴 때는 60장이고, 들기, 놓은 직후, 걷기, 먹기, 인사, 쓰다듬기처럼 크게 움직일 때는 화면의 최대 주사율(120Hz 화면이면 120장)로 그린다(`applyFrameRate`, `displayRate`).
5. 모델은 이름으로 바로 찾는다(`PetSceneController.model`, `hasModel`). 말풍선 자리(`headroom`)는 모델마다 한 번만 계산한다.
6. 만난 친구들의 펫은 멈춘 장면이고(움직임 줄이기와 같은 경로), 별은 한 번만 그린 뒤 투명도만 바꾼다.
7. 바탕화면 펫의 표면 판정(`containsPet`)은 장면을 잠그고 블록을 훑어서 펫의 움직임을 한 박자씩 늦춘다. 커서가 창 안에 있을 때만 하고, 실제 커서가 움직이면 초당 30번까지, 커서는 가만히 있고 펫 창만 움직이면 초당 12번까지, 둘 다 가만히 있으면 1초에 한 번만 한다(`refreshMouseRouting`). 내려놓은 직후 0.35초는 쉬고, 놓는 순간에도 판정하지 않는다(커서가 펫 위에 있으므로 입력만 계속 받는다). 내려놓은 자리의 저장과 화면 갱신도 0.6초 뒤로 미룬다(`pendingAnchor`, `commitAnchor`). 매 프레임 하던 때에는 내려놓은 뒤(커서가 늘 펫 위에 있다) 움직임이 계속 끊겨 보였다.
8. 메뉴 막대 아이콘 화면(`MenuBarLabel`)은 store를 직접 관찰하지 않고 아이콘 종류가 달라질 때와 가끔 하는 움직임(1초 안팎, 초당 30장) 동안만 다시 그린다. 움직임 장면은 한 번 그린 뒤 기억해 둔다. 인사 뒤 폴짝은 바탕화면 펫이 뛰기를 마친 0.9초 뒤에 한다. 관찰하면 기분이 바뀔 때마다(들기, 놓기, 인사) 메뉴 막대 아이콘을 다시 그린다.
9. 모델의 앞뒤 끝, 그림자 크기, 목 위치는 모델마다 한 번만 잰다(`PetSceneController.shape`). 자세가 바뀔 때마다 블록 수천 개를 다시 훑지 않는다.
10. 돌아다니기 창 이동은 별도 30 Hz 타이머 대신 장면의 display link에서 발 동작과 함께 갱신한다(`PetSceneController.tick`, `DesktopPetController.advanceWandering`). 숨김과 움직임 줄이기에서는 중단한다. 한 프레임의 노드 변경은 암시적 애니메이션이 없는 SceneKit 트랜잭션으로 묶는다.

## 빌드 설정

주요 타깃 설정만 적는다. 전체는 `project.xcproj`를 본다.

| 설정 | 값 | 의미 |
| --- | --- | --- |
| `ENABLE_APP_SANDBOX` | YES | 앱 샌드박스 사용 |
| `ENABLE_OUTGOING_NETWORK_CONNECTIONS` | YES | 바깥 네트워크 연결(WeatherKit) |
| `ENABLE_RESOURCE_ACCESS_LOCATION` | YES | 위치 권한(날씨, 익숙한 곳). 대략적인 위치만 요청한다 |
| `INFOPLIST_KEY_NSLocationUsageDescription` | 위치 사용 이유 문구 | 번역은 `InfoPlist.xcstrings`. 날씨와 익숙한 곳 두 용도, 그리고 익숙한 곳을 켜면 대략적인 지역이 이 Mac에 남는다는 점을 적는다. 동작이 바뀌면 문구도 같이 고친다 |
| `ENABLE_HARDENED_RUNTIME` | YES | 공증 배포 전제 |
| `CODE_SIGN_ENTITLEMENTS` | eolla/eolla.entitlements | iCloud 키 값 저장소와 WeatherKit 권한 (`com.apple.developer.ubiquity-kvstore-identifier`, `com.apple.developer.weatherkit`) |
| `CODE_SIGN_STYLE` | Automatic | 자동 서명 |
| `DEVELOPMENT_TEAM` | P8M6R4LTDG | 서명 팀 |
| `GENERATE_INFOPLIST_FILE` | YES | Info.plist를 빌드 설정에서 생성 (별도 파일 없음) |
| `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption` | NO | 면제 대상이 아닌 암호화를 쓰지 않음. App Store Connect의 수출 규정 질문을 건너뜀. 자체 암호화를 넣으면 다시 검토 |
| `INFOPLIST_KEY_LSUIElement` | YES | Dock 아이콘 없이 시작하는 메뉴 막대 앱. 창이 열릴 때만 코드에서 보통 앱으로 바꾼다 |
| `INFOPLIST_KEY_LSApplicationCategoryType` | public.app-category.entertainment | 앱 카테고리 (엔터테인먼트). App Store 업로드에 필수 |
| `SWIFT_DEFAULT_ACTOR_ISOLATION` | MainActor | 선언의 기본 격리가 MainActor |
| `SWIFT_APPROACHABLE_CONCURRENCY` | YES | Approachable Concurrency 기능 사용 |
| `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY` | YES | import한 모듈의 멤버만 보임 |
| `STRING_CATALOG_GENERATE_SYMBOLS` | YES | String Catalog 심볼 생성 |
| `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` | YES | 에셋 심볼 생성 (`Color.accent` 등) |

1. 네트워크 클라이언트, 파일 쓰기 등 샌드박스 권한이 더 필요해지면 이 표와 빌드 설정을 같이 바꾼다.
2. 로컬라이제이션은 String Catalog를 쓰고 한국어와 영어를 지원한다. 개발 언어는 `en`이고 코드의 문구(키)는 한국어다. `Localizable.xcstrings`에 키마다 `en`과 `ko` 값을 모두 적는다. 시스템 언어가 한국어면 한국어, 그 밖에는 영어로 표시한다.
3. 앱 이름은 `InfoPlist.xcstrings`의 `CFBundleDisplayName`과 `CFBundleName`으로 정한다. 한국어는 "얼라", 영어는 "Eolla"다. 빌드 결과물도 `Eolla.app`이다(`PRODUCT_NAME`). 타깃, 스킴, 번들 ID(`dev.hidly.eolla`)와 저장 키는 소문자 그대로다. 무작위 펫 이름 목록도 언어별로 다르다.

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
| 세부 행동 | 앉기, 걷기, 잠 자세와 깜빡임, 알 부화, 돌아다니기 구현 | 자세 사이 부드러운 전환, 매달림 자세와 종 고유 동작은 후속 작업 |
| 화면 공유 | 바탕화면 펫이 스크린샷, 녹화와 화면 공유에 그대로 보임 | 공유 중에 숨기려면 공유 감지와 자동 숨김 필요 |
| 전체 화면과 화면 구성 | fullScreenNone 및 위치 보정 구현 | 전체 화면, Stage Manager, 다중 모니터 실기 검증 필요 |
| 투명 영역 입력 | 현재 3D 표면 hit test와 창 입력 통과 전환 구현 | 커서가 움직일 때 최대 30분의 1초, 가만히 있을 때 최대 1초만큼 전환 지연 가능. 빠른 경계 클릭과 앱 간 드래그는 실기 추가 확인 필요 |
| 들고 놓는 순간 | 내려놓은 뒤 이어지던 끊김은 정리 | 드는 순간과 놓는 순간에 한두 프레임 늦는 일이 남아 있다. 메인 스레드의 장면 변경이 SceneKit 렌더 스레드의 잠금을 기다리기 때문이다. 없애려면 프레임 계산을 렌더 루프(`updateAtTime`)로 옮겨야 한다 |
| 구버전 실기 | 최소 OS를 15.0으로 내리고 빌드만 확인 | macOS 15와 26 실기에서 실행, 대체 버튼 모습, 메뉴 막대와 바탕화면 펫 동작을 확인한 적이 없다 |
| 앱 수명 | 창 없이 시작, 창을 닫으면 Dock에서 사라짐 | 창 열고 닫기에 따른 Dock 전환, 다시 실행으로 창 열기, 펫 없는 첫 실행은 실기 확인 필요 |
| 콘텐츠 확장 | JSON 외형 데이터 분리 완료 | 새 종 등록과 동작은 아직 Swift 수정 필요. 외부 콘텐츠 로딩 없음 |
| 저장 복구 | 손상 원본 보존과 안내 | 복구 및 내보내기 UI와 향후 migration 필요 |
| 원본 재현 차이 | 시안 형태를 이식 | 종별 tone 보정과 원본의 전체 동작은 미이식 |
| iCloud 보관 | 코드와 권한 추가, 서명 빌드에 iCloud 권한 포함 확인 | 실제 기기 간 동기화는 미검증. 새 환경에서는 iCloud 권한이 든 프로비저닝 프로파일이 필요하므로 Xcode에서 한 번 Run하거나 `xcodebuild -allowProvisioningUpdates`를 쓴다 |
| 로그인 시 자동 실행 | 설정과 시스템 로그인 항목 연결 완료 | 설치한 앱에서 켜기, 끄기, 시스템 승인과 재로그인 후 실행을 실기 확인해야 한다 |
| 계정과 부가 기능 | Apple 로그인과 CPU 표시 없음 | 계정 보관은 iCloud로 대신한다 |
| WeatherKit | 코드, 설정, 출처 표시, 위치 권한 완료. App ID의 Capabilities와 App Services 활성화, WeatherKit entitlement 추가, 자동 서명 빌드 완료 | 실제 위치 권한과 날씨 응답을 확인해야 한다. `feature-weather.md` |
| 배포와 접근성 | 흰 바탕에 보라색 알에서 아기 도마뱀이 내다보는 앱 아이콘 등록(`scripts/make-app-icon.swift`), 주요 버튼 접근성 이름 설정 | VoiceOver 실기 검증과 배포 점검 필요 |
| 공유 스킴 없음 | 사용자별 스킴은 git 제외 | 다른 환경과 CI는 스킴 자동 생성에 의존 |
