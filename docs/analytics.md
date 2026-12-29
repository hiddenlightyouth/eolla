# 사용 통계 (Firebase Analytics)

> 2026-11-17 시작. 사용자 결정: "사람들이 펫을 얼마나 켜 두는지 등 최대한 많이 추적하고 싶다". TelemetryDeck도 검토했지만 사용자가 Firebase Analytics(GA4)를 골랐다(TelemetryDeck에 만든 앱은 쓰지 않는다). 코드는 `eolla/PetAnalytics.swift`다.

## 한눈에 보기

| 항목 | 값 |
| --- | --- |
| 서비스 | Firebase Analytics (Google 애널리틱스 4) |
| Firebase 프로젝트 | `eolla-hidly` |
| 등록한 앱 | Apple 앱, 번들 ID `dev.hidly.eolla`, 앱 ID `1:311479299548:ios:18dabdb523a23344eaf319` |
| 설정 파일 | `eolla/GoogleService-Info.plist` (동기화 폴더라 앱 번들의 Resources에 저절로 들어간다). 저장소에 올리지 않는다(`.gitignore`). Xcode Cloud는 `ci_scripts/ci_pre_xcodebuild.sh`가 만든다 |
| SDK | `firebase-ios-sdk`의 `FirebaseAnalytics` 제품 하나 (Swift Package, Up to Next Major 13.2.0). 함께 받는 패키지 버전은 `eolla.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`에 고정하고 커밋한다(Xcode Cloud가 이 파일로 받는다) |
| 권한 | 바깥 네트워크(이미 켜짐), 키체인(`keychain-access-groups`) |
| 켜지는 조건 | SDK와 설정 파일이 둘 다 있을 때. 개발 빌드는 `-FIRDebugEnabled` 인자가 있을 때만 |
| 켜고 끄는 곳 | 온보딩의 "사용 통계를 보낼까요?", 설정, 개인정보, 사용 통계 보내기. 고르기 전에는 꺼짐(EOLLA-38) |

## 진행 상태

| 단계 | 상태 |
| --- | --- |
| 코드(이벤트, 사용자 속성, 켜 둔 시간, 설정 토글) | 완료. Firebase가 없어도 빌드된다(`#if canImport(FirebaseAnalytics)`) |
| 키체인 권한(`keychain-access-groups`) | 완료. macOS의 Firebase는 키체인에 설치 ID를 둔다 |
| 개인정보 매니페스트 | 완료. 제품 상호작용, 구입 내역(분석 용도), 충돌 데이터, 성능 데이터, 기타 진단 데이터(앱 기능 용도, 2026-11-17 오류 보고와 함께 더함). 추적 안 함. 2026-12-14 선물 푸시(EOLLA-330)로 사용자 ID(선물 받는 번호)를 더하고 기기 ID에 앱 기능 용도를 더해 둘 다 사용자와 연결됨으로 바꿨다. 지금 값은 아래 "App Store Connect 개인정보 라벨" 표와 같다 |
| 오류 보고 | 완료(2026-11-17). 새 패키지 없이 앱이 잡은 오류는 `app_error`, 멈춤과 강제 종료는 MetricKit 진단(`PetDiagnostics`)으로 같은 사용 통계 길에 보낸다(아래 "오류 보고") |
| Firebase 프로젝트와 `GoogleService-Info.plist` | 완료(2026-11-17). 프로젝트 `eolla-hidly`, 파일을 `eolla/`에 넣고 번들에 들어가는 것을 확인했다 |
| Google 애널리틱스 연결 확인 | 사용자가 할 일. 받은 파일의 `IS_ANALYTICS_ENABLED`가 false다. 요즘 SDK는 이 값을 보지 않지만, Firebase 콘솔의 프로젝트 설정, 통합에서 Google 애널리틱스가 연결돼 있는지 한 번 본다 |
| Swift Package 추가 | 완료(2026-11-17, 사용자가 Xcode에서 추가). Firebase 13.2.0을 넣은 Debug 빌드 성공 |
| Xcode Cloud 설정 파일 | 스크립트 완료. 워크플로 비밀 환경 변수 `GOOGLE_SERVICE_INFO_PLIST_BASE64` 등록은 사용자가 할 일(아래 "설정 파일 관리") |
| App Store Connect 개인정보 라벨과 개인정보처리방침 | 처리방침 갱신 완료(2026-11-17, eolla-intro). App Store Connect 라벨 아홉 가지 입력과 게시 완료(2026-11-30, EOLLA-213. 그 전까지는 "Data Not Collected"로 게시되어 있었다). 선물 절을 더한 처리방침은 2026-12-20에 먼저 머지했다(eolla-intro PR #30, 시행일 12월 20일). 1.2.0 제출 때 라벨의 사용자 ID와 기기 ID를 고친다(아래 "1.2.0 제출 때 바꿀 것") |
| GA4 맞춤 측정기준과 측정항목 등록 | 사용자가 할 일(아래 표) |

## 처음 켜는 순서

1. [Firebase 콘솔](https://console.firebase.google.com)에서 프로젝트를 만들고 Google 애널리틱스를 켠다.
2. Apple 앱을 추가한다. 번들 ID는 `dev.hidly.eolla`다. macOS 앱도 Apple(iOS+) 앱으로 등록한다.
3. 받은 `GoogleService-Info.plist`를 `eolla/` 폴더에 넣는다. 동기화 폴더라 타깃에 저절로 들어간다. 이 파일은 git에 올리지 않는다(아래 "설정 파일 관리").
4. Xcode에서 File, Add Package Dependencies를 열고 `https://github.com/firebase/firebase-ios-sdk`를 넣는다. 버전은 Up to Next Major(13.x, 2026-11 기준 최신 13.2.0)로 두고, 제품은 `FirebaseAnalytics` 하나만 `eolla` 타깃에 더한다.
5. 개발 빌드는 스킴 인자 `-FIRDebugEnabled`가 있을 때만 보낸다. Product, Scheme, Edit Scheme, Run, Arguments에 넣고 실행하면 Firebase 콘솔의 DebugView에 몇 초 안에 이벤트가 보인다. 빼면 개발 빌드는 아무것도 보내지 않아 실제 통계가 섞이지 않는다.
6. TestFlight와 App Store판은 늘 보낸다. 사용자 속성 `build_channel`(debug, testflight, app_store)로 나눠 본다.

## 설정 파일 관리

저장소는 나중에 공개하므로(사용자 결정, 2026-11-17) `GoogleService-Info.plist`는 커밋하지 않는다. 안의 API 키는 앱 번들에도 들어가는 값이지만, 공개 저장소에 올리면 GitHub 비밀 검사에 걸리고 남이 같은 프로젝트로 가짜 이벤트를 보내기 쉬워진다.

1. 로컬: Firebase 콘솔에서 받은 파일을 `eolla/`에 둔다. `.gitignore`가 막는다. 새 Mac에서는 Firebase 콘솔의 프로젝트 설정, 내 앱에서 다시 받는다.
2. Xcode Cloud: `ci_scripts/ci_pre_xcodebuild.sh`가 xcodebuild 바로 전에 환경 변수 `GOOGLE_SERVICE_INFO_PLIST_BASE64`에서 파일을 만든다. 값이 없으면 아카이브를 멈추고(사용 통계 없이 출시되지 않게), 다른 빌드는 경고만 남긴다.
3. 환경 변수 등록: 터미널에서 `base64 -i eolla/GoogleService-Info.plist | pbcopy`로 값을 복사한다. App Store Connect의 Xcode Cloud, 워크플로 편집, Environment, Environment Variables에 이름 `GOOGLE_SERVICE_INFO_PLIST_BASE64`로 붙여 넣고 Secret을 켠다. 워크플로가 여럿이면 모두 넣는다.
4. 파일을 다시 받으면(키 교체 등) 로컬 파일과 환경 변수를 같이 바꾼다.
5. 공개하기 전에: Google Cloud 콘솔, API 및 서비스, 사용자 인증 정보에서 이 API 키를 Firebase 수집에 필요한 API로만 제한한다. 지금까지 이 파일이 커밋된 적은 없다(2026-11-17 확인).

## 원칙

1. 보내지 않는 것: 펫 이름(길이만 보낸다), 위치 좌표와 칸 이름, 다른 앱 이름, 키 입력 내용, 화면 내용. 날씨는 분류(비, 눈, 추위, 더위)만 보낸다. 함께 타이핑할 때 졸음과 낮잠을 미루는 판정은 기기 안에서만 한다.
2. 광고 신호는 모두 거절한다(`Analytics.setConsent`, 광고 개인 맞춤 끔). 추적 허용 팝업(ATT)은 필요 없다.
3. 사용자가 고르기 전에는 꺼짐이다(App Store 심사 지침 5.1.1(ii), 2026-11-24, EOLLA-38). 온보딩의 "사용 통계를 보낼까요?" 단계(보내지 않기와 보내기를 같은 모양으로, 기본 단축키 없이)나 설정의 개인정보 카드 "사용 통계 보내기"에서 켠 사람만 보낸다. 켜기 전에는 `FirebaseApp.configure()`도 부르지 않아(`PetAnalytics.begin`) Firebase가 아무것도 모으거나 보내지 않는다. 켜기 전에 일어난 온보딩 이벤트(`tutorial_begin`, 앞 단계의 `onboarding_step`)는 버려진다. 저장된 선택이 없던 예전 TestFlight 설치도 꺼짐이 된다. 끄면 그 자리에서 수집을 멈추고 모아 둔 켜 둔 시간도 버린다. 선택은 이 Mac의 UserDefaults `eolla.analytics.enabled`에만 둔다. Firebase가 든 빌드에서만 카드가 보인다.
4. 미리보기처럼 타이머 없이 만든 `PetStore`는 보내지 않는다(`PetStore.track`).
5. 설정의 설명은 "앱을 켜 둔 시간, 쓰는 기능, 오류를 익명으로 Eolla 개발팀에 보냅니다."다(2026-11-24, 권하는 말투를 뺌, EOLLA-38. 같은 날 "고르기 전에는 꺼져 있습니다."는 사용자 요청으로 뺐다. 그 전 2026-11-17 문구는 "사용 중 발생한 로그와 오류를 ... 더 나은 Eolla를 만들어갈 수 있습니다"). 그래서 사용 기록(이벤트, 켜 둔 시간)과 오류(아래 "오류 보고")를 함께 보내고, 끄면 둘 다 멈춘다.

## 오류 보고

Crashlytics 같은 새 패키지는 쓰지 않는다(외부 패키지는 Firebase Analytics 하나, AGENTS.md). 대신 두 길로 모은다.

1. 앱이 잡은 오류: `PetAnalytics.shared.error(area, error)`가 `app_error`를 보낸다. 값은 `area`(어디서), `error_domain`, `error_code`뿐이다. 오류 설명 글은 경로나 계정 이름이 섞일 수 있어 보내지 않는다. 같은 `area`는 한 시간에 한 번만 보낸다.
2. 멈춤과 강제 종료: `PetDiagnostics`(MetricKit 구독)가 다음 실행 때 받은 진단을 `app_crash`, `app_hang`, `app_cpu_exception`으로 보낸다. 호출 기록(스택)은 보내지 않는다. MetricKit 진단은 App Store와 TestFlight판에서만 오고, 문제가 난 뒤 대개 하루 안에 온다.
3. 지금 `area` 목록: `shop_load`, `purchase`, `purchase_restore`, `launch_at_login`, `notification_permission`, `notification_send`, `storage_read`, `storage_save`, `weather_fetch`, `location`, `push_register`(Apple 푸시 등록 실패, EOLLA-330). 새로 오류를 잡는 곳을 만들면 `error`를 부르고 이 목록을 갱신한다.
4. GA4에서 보려면 이벤트 범위 맞춤 측정기준 `area`, `error_domain`, `termination_reason`, `build`와 맞춤 측정항목 `error_code`, `hang_ms`를 등록한다. 호출 기록까지 봐야 하면 Xcode Organizer의 Crashes 탭(App Store와 TestFlight판)을 같이 본다.

## 켜 둔 시간

메뉴 막대 앱은 거의 앞에 나오지 않아 Firebase가 재는 참여 시간(`user_engagement`)이 실제보다 훨씬 짧다. 그래서 직접 잰다.

1. 1분마다 지금 상태를 보고 그 1분을 상태별로 나눠 담는다. 시스템이 잠든 동안은 세지 않는다(한 번에 1분 반까지만 센다).
2. 30분이 모이면 `app_uptime` 하나를 보낸다. 잠자기 직전과 종료할 때 남은 시간을 보낸다. 갑자기 꺼지면 UserDefaults `eolla.analytics.uptime`에 남은 값을 다음 실행에 보낸다.
3. GA4에서 `seconds`를 맞춤 측정항목(단위: 초)으로 등록하면 사람별, 날짜별 켜 둔 시간 합계를 볼 수 있다.

| 값 | 뜻 |
| --- | --- |
| `seconds` | 앱이 켜져 있던 시간 |
| `visible_seconds` | 펫이 바탕화면에 보이던 시간 |
| `active_seconds` | 사용자가 3분 안에 키보드나 마우스를 쓴 시간 |
| `asleep_seconds` | 펫이 졸거나 자던 시간 |
| `working_seconds` | 펫이 같이 일하던(맥북을 꺼낸) 시간 |
| `eating_seconds` | 먹던 시간 |
| `weather_seconds` | 비, 눈, 추위에 반응하던 시간 |
| `warm_seconds` | 발열이나 더위로 더워하던 시간 |
| `hungry_seconds`, `thirsty_seconds` | 게이지가 20% 아래였던 시간 |
| `egg_seconds` | 알이던 시간 |

## 이벤트

모든 이벤트에 `pet_stage`, `pet_family`가 붙는다(`setDefaultEventParameters`). `petParameters`는 `species`, `family`, `stage`, `color`, `rare`, `lucky`(무료 알에서 나온 유료 품종, 2026-11-18), `active_hours`, `days_since_adopted`다.

| 이벤트 | 언제 | 값 |
| --- | --- | --- |
| `app_launch` | 앱 시작 | `has_pet`, `launched_at_login` |
| `app_quit` | 정상 종료 | |
| `app_uptime` | 30분마다, 잠자기, 종료 | 위 표 |
| `screen_view` | 관리 창 안의 화면 전환 | `screen_name`: home, settings, collection, shop, events |
| `home_opened` | 관리 창 열기 | `source`: menu_bar, reopen, care_reminder, guide(튜토리얼이 창을 엶), feedback(메뉴 막대의 피드백 보내기, EOLLA-213) |
| `menu_bar_action` | 메뉴 막대 항목 | `action`: hide, show, snack, water, weather_on, weather_off(EOLLA-290), update, feedback(EOLLA-213), quit. 펫 바꾸기는 메뉴 막대에서 뺐다(2026-11-17). work_along_on, work_along_off는 그 항목과 함께 뺐다(EOLLA-252) |
| `tutorial_begin`, `onboarding_step`, `tutorial_complete` | 첫 만남 화면(단계 0 알, 1 iCloud, 2 자동 실행, 3 사용 통계, 4 이름. 첫 알을 받거나 기존 펫을 복원하면 완료된다. 사용 통계를 켠 뒤의 단계만 보내진다) | `step`, `cloud_choice`, `login_choice`(on, off, none), `cloud_sync`, `launch_at_login`, `name_empty` |
| `guide_begin`, `guide_step`, `guide_skip`, `guide_complete` | 펫 다루는 법 튜토리얼(`PetGuideView`, EOLLA-46). 첫 만남 화면의 `tutorial_*`와 다른 이벤트다. 단계 1 인사, 2 쓰다듬기, 3 끌어서 옮기기, 4 우클릭 메뉴, 5 배고픔과 목마름 | `guide_begin`: `source`(hatch, launch, replay, debug), `stage`. `guide_step`: `step`, `name`, `by`(action은 실제로 해 봄, button은 다음 버튼). `guide_skip`: `step`, `reason`(skip은 건너뛰기나 Esc, closed는 창 닫기) |
| `pet_adopted` | 새 펫 | petParameters, `source`(onboarding, new_egg, door_egg, shop), `paid`, `first_pet`, `cloud_sync` |
| `egg_ready` | 알이 30분을 채움 | petParameters |
| `pet_hatched` | 알을 눌러 깨움 | petParameters |
| `pet_stage_reached` | 꼬마, 어른이 됨 | petParameters |
| `door_egg_arrived`, `door_egg_taken`, `pet_switched` | 여러 펫 | `egg_species`, `has_room`, `previous_stage`, `raising`. `pet_switched`는 `grown`(다 자란 펫을 데리고 나왔는지)과 `source`(my_pets, chest, village는 마을에서 우클릭해 바꿈, 2.0.0)도 남긴다 |
| `village_walked` | 관리 창을 연 뒤 마을에서 처음 걸었을 때 한 번(2.0.0, [feature-village.md](feature-village.md)). `home_opened`와 견주어 창을 연 사람이 마을을 돌아다녀 보는지 본다 | petParameters, `pets`(마을에 사는 펫 수) |
| `village_photo` | 마을의 사진기를 눌러 단체 사진을 부를 때마다(2.0.0, 2026-12-29). 우클릭 메뉴와 VoiceOver 동작으로 불러도 남는다. 사진을 만들거나 보내지 않으므로 누른 것만 남는다 | petParameters, `pets`(마을에 사는 펫 수) |
| `pet_look_changed` | 어른 펫의 모습을 고름(EOLLA-204) | petParameters(`stage`는 진짜 단계), `look`(baby, little, grown), `out`(나와 있는 펫이었는지) |
| `pet_reset` | 설정의 재설정(EOLLA-181부터 다 자란 펫과 도감까지 지움. 예전 "재설정하기", "처음부터 다시") | petParameters, `resting`, `grown_pets`, `door_egg` |
| `pet_fed` | 간식 주기, 물 주기 | petParameters, `food`, `kind`, `reaction`(favorite, normal, full), `fullness`, `hydration`, `craving`, `first_favorite` |
| `pet_greeted`, `pet_petted`, `pet_picked_up` | 클릭, 쓰다듬기, 들기. 졸거나 자는 펫도 쓰다듬기가 끝나면 같은 이벤트를 기록한다 | `stage`, `mood` |
| `pet_renamed` | 이름 입력을 마침 | petParameters, `name_length` |
| `care_reminder_sent`, `care_reminder_opened` | 돌봄 알림 | `hunger`, `thirst` |
| `weather_reaction` | 날씨 분류가 바뀜 | `weather` |
| `location_access` | 위치 권한 상태가 바뀜 | `feature`(weather), `access` |
| `setting_changed` | 설정 값이 바뀜(2초 멈춘 뒤 한 번) | `setting`, `setting_value` |
| `purchase_started`, `purchase_completed`, `purchase_cancelled`, `purchase_pending`, `purchase_failed` | 상점 결제. 1.0은 상점을 숨겨(`BreedShop.enabled = false`, 2026-11-18) 이 줄부터 `shop_load_failed`까지 구매 이벤트가 오지 않는다. 1.1에서 상점을 켜면 다시 온다 | `species`(전체 해금 묶음은 `all`), `product`, `price`, `owned`, `reason` |
| `purchase`(Firebase 표준) | 결제 성공 | `Analytics.logTransaction`이 금액과 통화를 채운다 |
| `purchase_restored`, `purchase_restore_failed`, `shop_load_failed` | 복원, 상점 오류 | `owned_before` |
| `update_opened` | 업데이트 누름 | `from`, `to`, `source`(home, menu_bar, settings, notification, 2026-12-01 EOLLA-234, event는 이벤트 보상 줄의 "앱 업데이트 필요", EOLLA-338) |
| `update_notified` | 새 버전 시스템 알림을 보냄(7일에 한 번, EOLLA-234) | `from`, `to` |
| `storage_read_failed`, `cloud_quota_exceeded`, `cloud_record_unreadable` | 저장 오류. `cloud_record_unreadable`은 iCloud 기록을 읽을 수 없을 때(2026-11-17). `reason`이 `newer`면 다른 Mac의 새 버전 기록이라 올리기를 멈췄고, `corrupt`면 깨진 기록이라 원본을 이 Mac에 보관하고 덮었다. 아이템 기록(EOLLA-292, 키 `eolla.items.v1`)은 `items_newer`(아이템만 올리기를 멈춤), `items_corrupt`(iCloud 원본을 보관하고 다음 저장 때 덮음), `local_items_corrupt`(이 Mac의 원본을 보관하고 덮음). 이 Mac의 아이템 기록이 더 새로운 앱의 것이라 아이템만 잠그면 `storage_items_newer` | |
| `app_error` | 앱이 잡은 오류(같은 곳은 한 시간에 한 번) | `area`, `error_domain`, `error_code` |
| `app_crash` | 강제 종료(MetricKit, 다음 실행 때) | `build`, `exception_type`, `exception_code`, `signal`, `termination_reason` |
| `app_hang`, `app_cpu_exception` | 멈춤, CPU 과다(MetricKit) | `build`, `hang_ms`, `cpu_seconds` |

Firebase가 저절로 남기는 것: `first_open`, `session_start`, `user_engagement`, `app_update`, `os_update`, 나라와 기기, OS 버전, 앱 버전.

## 사용자 속성

25개까지다. 지금 22개다. 1분마다 켜 둔 시간을 셀 때(`sample`) 모두 다시 계산해 바뀐 것만 Firebase에 넣는다. 저장할 때는 설정이 바뀌었을 때만 2초 멈춘 뒤 한 번 더 계산해 `setting_changed`를 바로 남긴다(EOLLA-188, 전에는 1분 자동 저장마다 했다).

`build_channel`, `app_language`, `launch_at_login`, `paid_breeds`, `system_reduce_motion`, `weather_on`, `work_along`, `reduced_motion`, `hide_in_shares`, `cloud_sync`, `care_reminders`, `snack_hours`, `water_hours`, `pet_size`(10% 단위), `pet_visible`, `pet_stage`, `pet_family`, `pet_species`, `pets_grown`, `pets_raising`, `door_egg_waiting`, `days_with_pet`.

장소 기억하기를 지우며(2026-11-27, EOLLA-185) 속성 `places_on`, 이벤트 `places_viewed`, `place_strange`, `place_returned`, `location_access`의 `places`, 켜 둔 시간의 `shy_seconds`를 뺐다. Firebase는 한 번 정한 속성을 기기에 남기므로 앱이 실행마다 처음 한 번 `places_on`을 비운다(`PetAnalytics.removedProperties`). GA4에 이 이름들을 맞춤 정의로 등록했다면 보관 처리해도 된다. Windows판 사용 통계 중계(eolla-intro `worker/collect.js`)는 이전 Windows판이 보내는 이 이름들을 받아야 요청 전체가 거절되지 않아 허용 목록에 남겨 둔다.

## GA4에 등록할 것

이벤트 값은 GA4 관리, 맞춤 정의에 등록해야 보고서에서 쓸 수 있다(등록한 뒤부터 쌓인다).

1. 맞춤 측정항목(이벤트 범위, 단위 초): `seconds`, `visible_seconds`, `active_seconds`, `asleep_seconds`, `working_seconds`.
2. 맞춤 측정기준(이벤트 범위): `source`, `action`, `food`, `reaction`, `species`, `stage`, `setting`, `setting_value`, `weather`, `screen_name`은 기본 제공.
3. 맞춤 측정기준(사용자 범위): 위 사용자 속성 중 보고 싶은 것. 처음에는 `build_channel`, `pet_stage`, `pet_family`, `days_with_pet`, `weather_on`, `work_along`.
4. 더 자세히 보려면 Firebase 콘솔의 프로젝트 설정, 통합에서 BigQuery 내보내기를 켠다(무료 한도 안에서 원본 이벤트를 SQL로 볼 수 있다).

## App Store Connect 개인정보 라벨

> 2026-11-30 아래 아홉 가지를 App Store Connect에 입력하고 게시했다(EOLLA-213). 앱 개인정보 보호 화면의 라벨은 버전과 따로 바로 게시되므로, 보내는 데이터가 바뀌면 그 버전을 제출할 때 같이 고친다. 추적에 쓰는 항목은 없다.
>
> | 데이터 | 용도 | 사용자와 연결 |
> | --- | --- | --- |
> | 이메일 주소, 고객 지원, 기타 진단 데이터 | 앱 기능 | 연결됨 |
> | 충돌 데이터, 성능 데이터 | 앱 기능 | 연결 안 됨 |
> | 기기 ID, 구입 내역, 제품 상호작용, 대략적인 위치 | 분석 | 연결 안 됨 |

> 1.2.0 제출 때 바꿀 것(2026-12-14 사용자 결정, EOLLA-330): 선물 받는 번호와 푸시 기기 토큰을 라벨에 넣는다. 매니페스트와 처리방침(2026-12-20)은 이미 바꿨다.
>
> 1. 식별자의 사용자 ID를 더한다. 용도는 앱 기능, 사용자와 연결됨, 추적 안 함. 선물 받는 번호(앱이 만든 무작위 번호)다. 서버가 이 번호로 선물 목록과 받은 기록을 두고, 사용자가 관리자에게 알려 주는 번호라 이메일과 묶일 수 있다.
> 2. 기기 ID에 앱 기능 용도를 더하고 사용자와 연결됨으로 바꾼다. 선물 푸시의 기기 토큰을 선물 받는 번호와 함께 60일 두기 때문이다. 라벨은 데이터 종류마다 연결 여부가 하나라 Firebase 앱 인스턴스 ID(분석 용도)도 연결됨으로 보인다. 적게 신고하는 것보다 안전하다.
> 3. 바꾼 뒤의 표:
>
> | 데이터 | 용도 | 사용자와 연결 |
> | --- | --- | --- |
> | 이메일 주소, 고객 지원, 기타 진단 데이터, 사용자 ID | 앱 기능 | 연결됨 |
> | 기기 ID | 분석, 앱 기능 | 연결됨 |
> | 충돌 데이터, 성능 데이터 | 앱 기능 | 연결 안 됨 |
> | 구입 내역, 제품 상호작용, 대략적인 위치 | 분석 | 연결 안 됨 |

1. 수집하는 데이터: 사용 데이터의 제품 상호작용, 구입 항목의 구입 내역, 식별자의 기기 ID(Firebase 앱 인스턴스 ID), 위치의 대략적인 위치, 진단의 충돌 데이터, 성능 데이터, 기타 진단 데이터(2026-11-17 오류 보고를 더하며 진단이 생김), 연락처 정보의 이메일 주소와 사용자 콘텐츠의 고객 지원(2026-11-30 피드백 보내기, EOLLA-213).
2. 제품 상호작용, 구입 내역, 기기 ID, 대략적인 위치의 용도는 분석이고, 진단 셋의 용도는 앱 기능(충돌과 성능 문제 줄이기)이다. 모두 추적에 쓰지 않음. 이메일 주소와 고객 지원(피드백 본문)은 용도가 앱 기능이고 사용자와 연결됨이다. 피드백과 함께 보내는 진단 값이 남긴 이메일과 묶일 수 있어 기타 진단 데이터도 사용자와 연결됨으로 바꿨다(2026-11-30). 나머지는 사용자와 연결되지 않음.
3. 대략적인 위치를 넣는 이유: 앱은 위치를 보내지 않지만 Google 문서에 "Analytics derives general location data from users' masked IP addresses"라고 되어 있다. 적게 신고하는 쪽이 심사에서 위험하므로 넣는다(2026-11-17 결정). 앱의 위치 기능(날씨)은 Apple이 처리하고 저장하지 않으므로 따로 넣지 않는다.
4. 개인정보 매니페스트(`eolla/PrivacyInfo.xcprivacy`)도 라벨과 같게 둔다(2026-12-14부터 위 "1.2.0 제출 때 바꿀 것"의 열 가지). Firebase Analytics SDK는 자체 매니페스트에 수집 항목을 적지 않는다.
5. 개인정보처리방침(https://eolla.hidly.dev/privacy/, eolla-intro 저장소의 `src/i18n/en.ts` `legal`)의 "Usage statistics and error reports" 절에 보내는 것과 보내지 않는 것, 끄는 법을 적었다(2026-11-17). 이벤트나 보내는 값이 바뀌면 그 절도 같이 고친다. 앱 설정의 개인정보 카드에 이 주소로 가는 링크가 있다.

## 새 이벤트를 더할 때

1. `PetStore` 안에서는 `track(이름, 값)`을, 밖에서는 `PetAnalytics.shared.log`를 쓴다. 이름은 영어 snake_case 40자 이하, 값은 25개 이하, 글자 값은 100자 이하다.
2. Firebase 예약 이름(`first_open`, `app_update`, `error`, `session_start` 등)과 `firebase_`, `google_`, `ga_` 앞머리는 쓰지 않는다. 값 이름 `value`와 `currency`는 매출 계산에 쓰이므로 피한다.
3. 사용자가 쓴 글과 위치는 보내지 않는다.
4. 이 문서의 이벤트 표를 갱신한다.

### 아이템 메뉴 (EOLLA-292)

1. `item_received`: 선물, 코드, 이벤트 보상으로 아이템을 받음. `item`, `kind`(outfit, consumable), `count`, `source`(gift, code, event, debug), `days`(무기한은 -1).
2. `outfit_worn`, `outfit_removed`: 치장을 입거나 벗음. 펫 속성과 `outfit`, `slot`, `worn_count`(입은 자리 수), `source`(items는 아이템 화면, village는 마을의 큰 집 진열대, 2.0.0부터).
   1.x의 이벤트에는 `source`가 없다. 모두 아이템 화면에서 한 것이다.
3. `outfit_resized`: 쓰지 않는다. 크기 고르기를 뺐다(EOLLA-298).
4. `item_used`: 소모 아이템(슈퍼푸드)을 먹임. 펫 속성과 `item`, `left`(남은 수), `source`(items는 아이템 화면, menu는 펫 우클릭 메뉴, village는 마을의 큰 집 진열대, 2.0.0부터).
5. `item_deleted`: 카드를 지움. `item`, `kind`, 치장은 `expired`, 소모 아이템은 지운 지급 묶음의 `left`. 관리자 이름과 설명은 통계에 보내지 않는다.
6. `item_hidden`, `item_unhidden`: 카드를 숨기거나 다시 보임.
7. `gift_notified`: 하루 한 번 확인에서 새 선물을 찾아 알림을 보냄. `count`. 서버가 푸시로 알린 선물(`pushedAt`)은 세지 않는다(EOLLA-330).
8. `gift_notification_opened`: 선물 알림을 눌러 아이템 화면을 엶.
9. `gift_unreadable`: 선물 목록에서 이 버전이 읽지 못해 뺀 선물과 받은 기록이 있음. `count`. 서버 형식이 어긋난 것을 알아채는 데 쓴다(EOLLA-300).
10. `gift_push_received`: 앱이 켜져 있을 때 선물 푸시가 옴(EOLLA-330). 값은 없다. 같은 푸시가 두 곳으로 와도 10초 안에는 한 번만 남긴다. 앱이 꺼져 있을 때 온 푸시는 시스템이 보여 세지 않고, 눌러 열면 `gift_notification_opened`로 남는다.

### 공지사항 (EOLLA-339)

1. `notice_opened`: 공지 카드를 눌러 본문을 엶. `notice`(공지 id), `pinned`(고정 여부).
2. `notice_unreadable`: 공지 목록에서 이 버전이 읽지 못해 뺀 공지가 있음. `count`.

### 이벤트 (EOLLA-338)

1. `event_opened`: 이벤트 카드를 눌러 자세히 보기를 엶. `event`(이벤트 id), `status`(live, upcoming, ended).
2. `event_claimed`: 이벤트 보상을 받아 저장까지 마침. `event`, `item`. 같은 받기로 남는 `item_received`의 `source`는 event다.
3. `event_unreadable`: 이벤트 목록에서 이 버전이 읽지 못해 뺀 이벤트가 있음. `count`. 서버 형식이 어긋난 것을 알아채는 데 쓴다. 출석 응답에서 읽지 못한 받은 기록도 센다(EOLLA-344).
4. `event_attended`: 출석 이벤트에 오늘 출석하고 받은 기록을 모두 저장함(EOLLA-344). `event`, `streak`(연속 날), `total`(누적 날), `items`(받은 기록 수). 같은 날 다시 받기와 조용한 되찾기는 남기지 않는다. 받은 아이템마다 `item_received`(`source` event)도 남는다.

### 보물상자 (EOLLA-295)

1. `chest_opened`: 보물상자를 엶. `item`, `species`, `family`, `color`, `golden`(금빛 특별 무늬), `custom`(번들에 없는 관리자 상자), `left`(남은 수), `raising`(연 뒤 자라는 펫 수).
2. `chest_blocked`: 열려다 막힘. 카드에서 막혀 알림만 띄운 때도 남긴다. `item`, `reason`(full, cloud_loading, update_required, empty, expired), `raising`.
3. `chest_restored`: 상자를 쓴 기록은 있는데 알이 없어(펫 기록과 아이템 기록 중 한쪽만 저장됨) 같은 알을 되살림.
4. `chest_refunded`: 같은 경우에 자리가 꽉 차 상자를 돌려줌. `reason`(full).
3. 결과 화면의 "바로 사용하기"는 `pet_switched`의 `source`를 `chest`로 남긴다.
