# App Store 심사 준비

App Store 심사에서 반려될 수 있는 곳을 찾아 고친 기록과 남은 일, 심사 메모 초안이다. 새 기능이 아래 "새 기능을 만들 때 지킬 것"에 걸리면 같은 작업 안에서 이 문서를 고친다.

> 마지막 갱신: 2026-12-30, 2.0.0 제출 때 할 일(남은 일 13번)에 새 종족을 함께 공개하면 심사 메모에 넣을 나는 조작을 적었다. 그 전: 2026-12-27, 2.0.0의 마을. 심사 메모 2번에 마을과 조작을 넣고, 남은 일 13번에 2.0.0 제출 때 할 일을, 문제없음 17번에 확인한 것을 적었다. 그 전: 2026-12-20, 1.2.0 심사 점검(EOLLA-346). 프로모션 코드 입력란을 뺐고(고친 것 17번), 설정에 선물 알림 토글을 더했고(18번), 처리방침에 이벤트와 출석을 넣었고(19번), 심사 메모에 아이템, 보물상자, 선물함, 선물 알림을 넣고 번호를 바로잡았고(20번), App Store 설명과 스크린샷을 새로 만들었다(21번). 제출하는 날 할 일은 남은 일 12번에 모았다. 그 전: 같은 날, 선물 절을 더한 처리방침을 1.2.0 제출 전에 먼저 머지했다(EOLLA-330, 남은 일 11번). 그 전: 2026-12-14, 선물 푸시(EOLLA-330). 선물 알림을 Apple 푸시로 바로 보내며 푸시 entitlement(`com.apple.developer.aps-environment`)를 더하고 기기 토큰을 서버에 보낸다. 문제없음 1번과 5번을 고쳤다. 처리방침과 개인정보 라벨에 선물 번호와 푸시 토큰을 넣기로 해(사용자 결정) 매니페스트에 사용자 ID와 앱 기능 용도의 기기 ID를 더하고, 처리방침 초안을 eolla-intro에 만들었다(남은 일 11번). 그 전: 2026-12-01, 1.1.0 심사 점검(EOLLA-248). 1.1.0도 앱 내 구입 없이 내기로 해(사용자 결정) "1.1에서 할 것"을 "구입 버전에서 할 것"으로 바꿨다. 소개 사이트에 문의 메일이 빠져 처리방침의 피드백 지우기 안내가 가리킬 주소가 없던 것(고친 것 15번)과 처리방침이 옛 피드백 화면 이름을 쓰던 것(고친 것 16번)을 고쳤다. 심사 메모 1번에 사용 통계 단계를 넣고, 지원 URL과 심사 빌드의 "받은 곳" 표시를 남은 일에 적었다. Release 빌드, entitlement, 매니페스트, 피드백 서버, 처리방침 네 언어를 다시 봤다(문제없음 14번). 그 전: 2026-11-30, 1.1.0 심사(12월 1일 제출 예정)에 맞춰 eolla-intro `feat/EOLLA-185-remove-places` 브랜치의 처리방침 시행일을 2026년 12월 1일로 바꾸고, 재설정이 모든 펫 기록을 지우는 것(EOLLA-181)을 데이터 삭제 절에 적고, 이전 처리방침(2026-11-24, 2026-11-27 시행)을 `/privacy/<시행일>/`에서 볼 수 있게 했다("1.1.0 심사 점검 때 같이 할 것" 2번). 같은 날 eolla-intro PR #2로 `develop`에 머지했고, https://eolla.hidly.dev/privacy/ 에 "Effective December 1, 2026"이 보이고 장소 문장(familiar places, Nominatim)이 없으며 `/ko/privacy/2026-11-27/`이 열리는 것을 확인했다("1.1.0 심사 점검 때 같이 할 것" 1번에서 3번 끝). 그 전: 2026-11-27, 장소 기억하기를 지워(EOLLA-185) 심사 메모 5번을 날씨에만 위치를 쓴다는 말로 바꿨다. 소개 사이트의 처리방침은 1.0과 어긋나지 않게 1.1.0 심사 점검 때 바꾼다("1.1.0 심사 점검 때 같이 할 것"). 위치 권한, 사용 이유 문구, 개인정보 매니페스트의 대략적인 위치(분석 용도)는 그대로다. 그 전: 2026-11-24, 1.0 (34)가 5.1.1(iv)(위치 권한 앞 화면의 "Allow Access" 버튼)와 5.2.5(부제의 Mac)로 반려되어 고쳤다(EOLLA-38). 같은 작업에서 전체를 다시 점검해 사용 통계를 고르기 전 꺼짐으로(5.1.1(ii)), 함께 일하기 설명(2.5.14), 거절 뒤 안내 문구를 고쳤다(고친 것 10번에서 13번). 같은 날 다시 점검: 사용 통계를 고르기 전에도 실행할 때마다 App Store 거래 정보를 묻던 것(고친 것 14번), 소개 사이트 처리방침 배포 확인(남은 일 4번), Firebase 패키지의 광고 식별자 모듈 확인(남은 일 8번, 문제없음). 그 전: 2026-11-18, 출시 전 다시 점검(고친 것 8, 9번. 빌드한 Info.plist, 매니페스트, 권한 API, 숨은 기능, 번역 누락, 상점 노출을 다시 봤다). 같은 날: 1.0을 앱 내 구입 없이 내기로 해(사용자 결정, 승인이 늦어서) 심사 메모에서 구입 문장을 빼고 앱 내 구입 항목을 "1.1에서 할 것"으로 옮겼다. 상점 스위치(`BreedShop.enabled`)는 코드 상수라 원격으로 켜지지 않는다(고친 것 7번). 같은 날: 무료 알의 유료 품종 3%와 전체 해금 묶음을 반영(문제없음 4번). 그 전: 2026-11-17, 처음 작성. 코드, 빌드한 Info.plist, 개인정보 매니페스트, 소개 사이트의 개인정보 처리방침을 보고 점검했다.

## 고친 것

| 번호 | 위험 | 심사 지침 | 한 일 |
| --- | --- | --- | --- |
| 1 | 개인정보 처리방침에 "no analytics"라고 적혀 있었는데 앱은 Firebase로 사용 통계와 오류를 보낸다 | 5.1.1, 5.1.2 | eolla-intro 저장소의 처리방침을 고쳤다(`src/i18n/en.ts` `legal`, 커밋 `218e57d`, develop에 푸시). "Usage statistics and error reports" 절, 동네 이름 찾기, 업데이트 확인을 더했다 |
| 2 | 앱 안에 개인정보 처리방침 링크가 없었다 | 5.1.1(i) | 설정의 개인정보 카드에 "개인정보 처리방침", "이용약관" 링크를 늘 보이게 두었다(`PetSettingsView.privacyPolicy`, `terms`) |
| 3 | 첫 실행에 로그인 시 자동 실행을 묻지 않고 등록했다(`configureDefault`) | 2.4.5(iii) | 온보딩에 "Mac을 켤 때 함께 시작할까요?" 단계를 넣고 "자동으로 시작"을 고른 사람만 등록한다. 첫 실행 자동 등록 코드는 지웠다 |
| 5 | 심사 빌드도 sandbox 환경이라 숨은 디버그 열기(설정의 버전 글자를 Option과 함께 7번 클릭)와 유료 전부 열기가 심사원 Mac에서 열릴 수 있었다 | 2.3.1 | 숨은 동작을 뺐다. 디버그 창은 개발 빌드(DEBUG)에서만 열린다(`DebugAccess.allowed`) |
| 6 | 개인정보 라벨(기기 ID)과 매니페스트가 달랐고, Firebase가 IP로 대략적인 지역을 알아내는 것을 신고하지 않았다 | 5.1.2 | 매니페스트에 기기 ID와 대략적인 위치(분석, 연결 안 됨, 추적 아님)를 더했다. App Store Connect 라벨 값은 [analytics.md](analytics.md)의 "App Store Connect 개인정보 라벨"에 있다 |
| 8 | 위치 권한을 `requestWhenInUseAuthorization`으로 묻는데 Info.plist에 `NSLocationWhenInUseUsageDescription`이 없었다(`NSLocationUsageDescription`만 있음). 사용 이유 문구가 빠진 권한 요청은 업로드 검사나 심사에서 걸린다 | 5.1.1 | `INFOPLIST_KEY_NSLocationWhenInUseUsageDescription`을 더하고 `InfoPlist.xcstrings`에 네 언어 번역을 같은 문구로 넣었다. 두 키의 기본값은 개발 언어인 영어로 바꿨다(예전 기본값은 옛 한국어 문구였다) |
| 9 | 디버그 창 장면과 Cmd+D 메뉴 항목이 Release판에도 들어 있었다. 열 길은 없었지만(`DebugAccess.allowed`가 false) 숨은 기능으로 의심받을 여지를 없앴다 | 2.3.1 | 둘 다 `#if DEBUG` 안으로 옮겨 Release판에서 아예 빠진다 |
| 7 | 1.0은 앱 내 구입 없이 낸다. 상품이 없는 채로 상점이 보이면 "상점을 불러오지 못했어요"만 떠 2.1(완성도)로 반려된다 | 2.1, 2.3.1 | 상점 스위치 `BreedShop.enabled = false`(코드 상수)로 상점 버튼, 설정의 구매 복원, 도감 유료 칸의 상점 링크를 숨기고 StoreKit을 시작하지 않는다. 원격으로 켜는 방식은 숨은 기능으로 보일 수 있어 쓰지 않았다. 개발 빌드에서만 디버그 창 토글로 켜 볼 수 있다 |
| 10 | 1.0 (34) 반려(2026-11-24): 위치 권한 시스템 창 앞의 안내 카드 버튼이 "권한 허용하기"(Allow Access)라 허용을 권한다고 봤다 | 5.1.1(iv) | 버튼을 "계속"(Continue)으로, 안내를 "날씨와 장소에 반응하는 데 대략적인 위치를 써요. 시스템 창이 보이지 않으면 계속을 눌러 다시 띄울 수 있어요."로 바꿨다. 거절 뒤에는 "위치 설정 열기"로 시스템 설정만 연다. 네 언어 번역과 Windows판도 같이 바꿨다(EOLLA-38) |
| 11 | 사용 통계가 저장된 선택이 없으면 켜짐이라 동의 전에 Firebase로 보냈다 | 5.1.1(ii) | 고르기 전에는 꺼짐이다. 온보딩에 "사용 통계를 보낼까요?" 단계(보내지 않기와 보내기를 같은 모양으로, 기본 단축키 없이)를 넣고, 켜기 전에는 `FirebaseApp.configure()`도 부르지 않는다(`PetAnalytics.begin`). 설정 설명에서 권하는 말투를 뺐다 |
| 12 | 함께 일하기가 시스템 전체의 키 입력 횟수를 세는데 설정에 설명이 없었다 | 2.5.14 | 설정 줄에 "타이핑하는 동안 펫도 노트북을 꺼내 같이 일합니다."를 넣고, 그 밑 "개인 정보 보호에 관하여"(i 표시)를 누르면 "키를 누른 횟수만 세며, 어떤 키를 눌렀는지는 읽지도 보내지도 않습니다."를 보여 준다. 기본 켜짐은 그대로다(펫이 노트북을 꺼내는 모습이 측정 중이라는 표시다). 2026-12-01(EOLLA-249): 노트북이 나올 수 없는 알, 부화 중, 숨김, 펫 없음 동안에는 횟수를 읽지 않고 모아 둔 기록도 버린다. 메뉴 막대 메뉴의 "함께 일하기" 체크 항목은 EOLLA-252에서 뺐다(1.0이 없이 통과했다) |
| 13 | 거절한 뒤의 안내가 "켜 주세요", "허용해 주세요"처럼 부탁하는 말이었고 알림 거절에는 설정으로 가는 길이 없었다 | 5.1.1(iv) | "날씨와 장소에 반응하려면 ... 켤 수 있어요"처럼 알려 주는 말로 바꾸고(위치, 알림, 로그인 항목), 알림 거절 문구 아래에 "알림 설정 열기"를 두었다(`PetCareNotifications.openSettings`) |
| 14 | 사용 통계를 고르기 전에도 실행할 때마다 TestFlight 여부를 보려고 App Store 거래 정보(`AppTransaction.shared`)를 물었다. 쓰는 곳은 사용 통계의 배포 경로 표시뿐이다 | 5.1.1 | 실행할 때의 확인을 빼고, 사용 통계를 켠 사람만 `PetAnalytics.begin`에서 확인한다 |
| 15 | 소개 사이트의 처리방침, 약관, 바닥에 문의 메일이 없었다(Cloudflare 빌드에 `VITE_CONTACT_EMAIL`이 없음). 처리방침은 피드백을 지우려면 "이 페이지 아래의 주소"로 연락하라고 안내한다 | 5.1.1(i) | eolla-intro의 문의 메일 기본값을 yuns@hidly.dev로 두었다(EOLLA-247, PR #6). 2026-12-01에 처리방침 네 언어와 약관에 주소가 보이는 것을 확인했다 |
| 16 | 처리방침 피드백 절이 옛 화면 이름 "Send app information"(한국어 "앱 정보 전송")을 가리켰다. 앱은 EOLLA-228부터 "Information sent with your feedback"("함께 전송되는 정보")이다 | 5.1.1 | 네 언어를 앱 번역과 같게 고쳤다(EOLLA-248, eolla-intro PR #7). 시행일 당일이라 12월 1일 그대로다 |
| 17 | 아이템 화면에 프로모션 코드 입력란이 있었다. 앱이 자체 코드로 콘텐츠를 여는 것은 금지이고, 코드로 주던 희귀 보물상자에는 나중에 팔 특별 품종이 들어 있다 | 3.1.1 | 입력란과 앱의 코드 쓰기를 뺐다(EOLLA-346). 선물 받는 번호(고유 정보)는 선물함 맨 아래로 옮겼다. 1.2.0은 출시 전이라 잃는 사람은 없고, 시험 버전에서 코드로 받은 아이템 기록은 그대로 보인다. 코드가 필요하면 앱 내 구입을 넣은 뒤 Apple 오퍼 코드를 쓴다([feature-windows.md](feature-windows.md)의 "Mac 앱과의 관계" 4번) |
| 18 | 선물 푸시를 앱 안에서 끌 수 없었다(돌봄 알림을 꺼도 왔다) | 4.5.4 | 설정 알림 카드에 "선물 알림" 토글을 두었다(EOLLA-346). 끄면 Apple 푸시 등록을 풀고 토큰을 보내지 않으며 하루 한 번 확인의 알림도 보내지 않는다. 기본은 켜짐이고, 알림 권한을 허용한 사람에게만 온다 |
| 19 | 처리방침에 이벤트, 출석(시간대 차이를 보냄), 공지사항이 없었고, 이벤트 보상을 받은 서버 기록 하나에 만료가 없었다 | 5.1.1(i) | eolla-intro의 네 언어 처리방침을 고치고(절 이름 "Mac app gifts and events"), 서버가 그 기록을 이벤트가 끝난 뒤 366일에 지우게 했다(EOLLA-346) |
| 20 | 심사 메모에 1.2.0의 아이템, 선물함, 보물상자, 선물 알림 설명이 없었다 | 2.1, 2.3.1 | 아래 초안에 넣고 번호를 다시 매겼다. 심사 중에 볼 수 있도록 열려 있는 이벤트를 안내한다 |
| 21 | App Store 설명 다섯 언어에 1.1.0에서 지운 장소 기억하기가 남아 있었고, 스크린샷에 없앤 판타지 색, 옛 첫 화면, "맥북"이라는 말이 있었다 | 2.3, 5.2.5 | 바탕화면 `Eolla/App Store 1.2.0` 폴더에 설명, 새로운 기능, 스크린샷 10장씩을 다섯 언어로 새로 만들었다. App Store Connect에 넣는 것은 사용자가 한다 |

## 남은 일

1. 1.0과 1.1.0 버전 페이지의 "앱 내 구입 및 구독" 칸에서 상품을 고르지 않는다(사용자). 둘 다 앱 내 구입 없이 낸다(1.1.0은 사용자 결정, 2026-12-01).
2. App Store Connect 개인정보 라벨 입력: 2026-11-30 완료(EOLLA-213, 에이전트가 사용자 로그인으로 입력하고 게시). 그 전까지 게시된 라벨은 "Data Not Collected"였다(1.0이 사용 통계를 켜면 보내는 것과 어긋났다). 지금은 [analytics.md](analytics.md)의 아홉 가지가 게시되어 있다.
3. App Store Connect 메타데이터의 개인정보 처리방침 URL에 https://eolla.hidly.dev/privacy/ 를 넣는다. 지원 URL은 https://eolla.hidly.dev/ 를 넣는다(사용자). `/support/` 페이지는 없다(404, 2026-12-01 확인).
4. 소개 사이트 배포 확인: Cloudflare는 eolla-intro의 `develop`을 배포한다(작업 브랜치 PR의 미리보기 빌드는 실패로 표시되지만 `develop` 배포는 된다, 2026-11-24 확인). 2026-11-24에 "Effective November 24, 2026"과 사용 통계 "off until you choose"가 실제 페이지에 보이는 것을 확인했다. 처리방침을 고치면 제출 전에 다시 확인한다.
5. 실기 확인: 새 Mac 계정(또는 앱 데이터를 지운 상태)에서 온보딩의 자동 실행 단계가 보이는지, "직접 열게요"를 고르면 로그인 항목에 없는지, "자동으로 시작"을 고르면 시스템 설정의 로그인 항목에 Eolla가 생기는지 본다.
6. 심사 메모를 아래 초안으로 넣는다.
7. 1.0 (34) 반려 대응(EOLLA-38, 사용자): App Store Connect, 앱 정보의 부제 다섯 언어에서 Mac을 뺐다(2026-11-24 완료, 한국어 "화면 구석에서 함께 일하는 나만의 친구", 영어 "Your cozy desktop work buddy", 일본어 "画面の隅っこで、いっしょに働く相棒", 중국어 간체 "屏幕角落里,陪你一起打工的小伙伴", 번체 "螢幕角落裡,陪你一起上班的小夥伴"). 설명의 "opens a tiny MacBook"는 "laptop"으로 바꿨다. 빌드 37로 2026-11-24에 다시 제출했다(심사 대기). 제출 뒤 설명과 프로모션 텍스트 다섯 언어에 남은 Mac도 모두 뺐다. "your Mac"은 "your screen", "your computer"로, 한국어는 "화면", "컴퓨터"로, 일본어는 "パソコン"으로, 중국어는 "电脑", "電腦"로 바꿨고, "Designed to fit your Mac" 같은 소제목은 "Light and out of your way"처럼 Mac 없이 고쳤다. Dock, iCloud, 메뉴 막대 같은 기능 이름은 그대로 둔다.
8. Firebase 패키지 제품(선택, 사용자 결정): 지금 연결한 `FirebaseAnalytics`(13.2.0)는 광고 식별자 지원(`GoogleAppMeasurementIdentitySupport`)과 Google 광고 전환 측정(`GoogleAdsOnDeviceConversion`) 모듈을 같이 넣는다. 2026-11-24에 빌드한 앱의 세 Firebase 프레임워크를 봤을 때 AdSupport와 AppTrackingTransparency를 연결하지 않고 광고 식별자 API 이름도 없었다. 앱은 추적 허용(ATT)을 묻지 않고 광고 개인화 신호도 끈다(`AllowAdPersonalizationSignals`). 그래서 지금은 반려 사유로 보지 않는다. 더 깔끔하게 하려면 Xcode에서 패키지 제품을 `FirebaseAnalyticsCore`(광고 식별자 없는 판, `import FirebaseAnalytics`는 그대로)로 바꿀 수 있다.
9. 심사 빌드의 피드백 화면 "받은 곳": 심사 빌드도 영수증이 샌드박스라 피드백 화면의 함께 전송되는 정보에 `testflight`가 보인다(`PetFeedback.context`, `DebugAccess.receiptIsTestFlight`). 진단 값이라 반려 가능성은 낮다고 보고 1.1.0은 그대로 낸다. 베타라는 말(2.2)로 문제 삼으면 화면에 보이는 값을 바꾸고 서버 `channel` 값과 맞춘다.
10. 1.1.0 TestFlight에서 피드백을 하나 보내 서버(`api.eolla.hidly.dev`)와 Jira에 도착하는지 본다. 2026-12-01에 `/health`가 응답하는 것은 확인했다.
11. 1.2.0 제출 전 개인정보(EOLLA-330): 선물(EOLLA-292)은 이 Mac에서 만든 무작위 선물 받는 번호를 서버에 보내고, 선물 푸시는 이 Mac의 푸시 기기 토큰을 그 번호와 함께 서버에 보내 60일 둔다(알림을 허용한 사람만). 처리방침과 라벨에 넣기로 했다(2026-12-14 사용자 결정). 한 것: `PrivacyInfo.xcprivacy`에 사용자 ID(앱 기능, 연결됨)를 더하고 기기 ID에 앱 기능 용도를 더해 연결됨으로 바꿨다. 선물 절("Mac app gifts and promo codes")을 더한 처리방침을 네 언어로 만들어 1.2.0 제출 전인 2026-12-20에 먼저 머지했다(사용자 결정, eolla-intro PR #30, 시행일 2026년 12월 20일, 이전 판은 `/privacy/2026-12-01/`). 남은 것: 1.2.0 제출 날 App Store Connect 라벨을 [analytics.md](analytics.md)의 "1.2.0 제출 때 바꿀 것"대로 고친다. 1.2.0 TestFlight 빌드가 `aps-environment` `production`으로 서명됐는지도 본다(`codesign -d --entitlements - /Applications/Eolla.app`).
12. 1.2.0 제출하는 날 할 일(EOLLA-346).
    1. eolla-server와 eolla-intro의 EOLLA-346 변경이 배포됐는지 본다. https://eolla.hidly.dev/privacy/ 에 "Mac app gifts and events"가 보여야 한다.
    2. App Store Connect에 바탕화면 `Eolla/App Store 1.2.0`의 설명, 새로운 기능, 스크린샷을 언어마다 넣고 예전 스크린샷을 모두 지운다. 프로모션 텍스트에 장소 이야기가 없는지도 본다.
    3. 아래 심사 메모를 넣는다(같은 폴더의 `심사 메모.txt`와 같다).
    4. 개인정보 라벨을 [analytics.md](analytics.md)의 "1.2.0 제출 때 바꿀 것"대로 고친다.
    5. 심사 기간에 열려 있는 이벤트가 있는지 관리자 페이지에서 본다. 지금 열린 슈퍼푸드 출석 이벤트는 2026년 12월 31일에 끝난다. 심사가 해를 넘기면 새 이벤트를 열거나 심사 메모 7번을 고친다.
    6. 연령 등급 질문의 루트박스는 "아니요"다. Apple 정의는 파는 무작위 아이템이고 보물상자는 팔지 않는다. 상자를 팔게 되면 다시 답한다.
13. 2.0.0 제출하는 날 할 일(마을, [feature-village.md](feature-village.md)).
    1. 첫 화면이 통째로 바뀌었으므로 App Store 스크린샷 가운데 관리 창 첫 화면이 보이는 것을 모두 새로 만든다(다섯 언어). 예전 스크린샷은 지운다(2.3).
    2. 설명과 새로운 기능에 마을, 움직이기, 펫 바꾸기를 넣는다. 게임 이름이나 다른 회사 이름은 쓰지 않는다(2.3, 5.2.5).
    3. 아래 심사 메모 2번이 들어갔는지 본다.
    4. 새 종족을 2.0.0에서 함께 공개하면 심사 메모 2번의 "hold Shift to run" 뒤에 "(birds can fly: press Space twice to take off, hold Space to climb, hold Shift to come down)"을 넣는다. 지금은 숨긴 종족이라 심사하는 사람에게 보이지 않으므로 적지 않는다.
    5. 개인정보 라벨, 처리방침, 권한은 바뀌지 않는다. 새 이벤트 `village_walked`와 `village_photo`는 이미 신고한 제품 상호작용이다. 마을의 사진기는 마을 속 물건이라 Mac의 카메라를 쓰지 않는다.
    6. README와 소개 사이트의 첫 화면 그림도 새로 만든다.

## 심사 메모 초안

App Store Connect의 앱 심사 정보, 메모에 영어로 넣는다. 기능이 바뀌면 같이 고친다.

```
Eolla is a desktop pet that lives in the menu bar (no Dock icon) and on the desktop. There is no account or login.

1. On first launch an onboarding window appears: tap the egg, choose iCloud backup or This Mac only, choose whether Eolla starts at login (off unless you pick Start Automatically), choose whether to send anonymous usage statistics (off unless you pick Send), then name the pet.
2. After that, the pet appears in the lower corner of the desktop. Click the menu bar icon and choose Open Eolla for the main window, which has My Pets, Items, Collection, Events and Settings. The main window shows a small 3D village where all of the user's pets live. Move the current pet with W, A, S, D or the arrow keys, press Space to jump, hold Shift to run, drag or press Q and E to look around, and right-click another pet to switch to it (this needs a second pet, so it is not available right after the first egg). Walk into the big house to see the user's items on the shelf; clicking one wears, removes, feeds or opens it, the same as in Items. The pointer is never captured, and every task can also be done with buttons. Quit is in the same menu (Cmd+Q).
3. This version has no in-app purchases and nothing is sold. Some breeds can rarely hatch from free eggs (3%). All odds are shown under About the Odds at the top right of Collection.
4. New in this version, Items: free outfits and food for the pet, received as gifts from us or as event rewards. Click an outfit to put it on or take it off. There is no code entry and no way to pay for items.
5. Treasure chests are one kind of free item. Opening one gives a pet egg. The odds for every breed are shown before opening: hover over the chest, or right-click it and choose View Odds. Chests cannot be bought.
6. Gifts (top right of Items): we can send an item to a Gift ID, a random ID the app makes. It is shown at the bottom of Gifts and can be copied. If nothing was sent to your Gift ID, the list is empty and says so. To see the Items screen with an item in it, use the event in item 7.
7. Events (the Events button at the top of the main window, always visible) are announced from our server, not hidden in the app. Each event has a title, a description, dates and a picture. Some events include a free item, once per event or once per day as a check-in. During review an event with a free Superfood each day is open: open Events, click the event, click Claim reward, then find it in Items. If no event is open, the screen says so.
8. Notifications: care reminders and update alerts are made on the Mac. A push notification is sent only when we send a gift to your Gift ID. It can be turned off in Settings, Notifications, Gift alerts. Push is not used for advertising and is not required.
9. "Work together" (Settings, on by default, explained in the row) counts only how many keys were pressed, using the system's cumulative key-down counter (CGEventSource.counterForEventType). It never reads which keys and asks for no Input Monitoring or Accessibility permission.
10. Location is requested as approximate only, and only for reacting to the weather (WeatherKit). The location is not stored.
11. Anonymous usage statistics (Firebase Analytics) are off until the user chooses Send in onboarding or turns them on in Settings, Privacy. Firebase is not configured before that. The privacy policy is linked in Settings, Privacy.
12. Send Feedback (Settings, Feedback, or the menu bar) sends the message only when the user clicks Send, together with the app and macOS versions, computer model, the current pet's state and main settings. Everything that is sent is listed under "Information sent with your feedback" before sending. An email address is sent only if the user checks "Email me when it's resolved", and is used only to reply.
13. Notices (the Notices link at the bottom right of the main window) are short text posts from us, such as update notes or server maintenance. They are plain text with links, written on our server. They do not unlock anything.
```

## 반려 회신 초안 (1.0, EOLLA-38)

App Store Connect의 앱 심사 메시지에 영어로 남긴다. 새 빌드를 고른 뒤 다시 제출할 때 같이 쓴다.

```
Thank you for the review.

Guideline 5.1.1(iv): The notice shown before the location prompt now explains why Eolla uses approximate location, and its button reads "Continue". The button only shows the system prompt again. If location is denied, the notice only offers a link to System Settings.

Guideline 5.2.5: We removed "Mac" from the subtitle in every localization and replaced "MacBook" with "laptop" in the descriptions.

We also made anonymous usage statistics opt-in. Nothing is collected until the user chooses Send during onboarding, and it can be changed anytime in Settings, Privacy.
```

## 문제없음으로 확인한 것

1. 샌드박스와 Hardened Runtime이 켜져 있고, 쓰는 권한은 바깥 네트워크와 위치뿐이다. 피드백 서버(`api.eolla.hidly.dev`, EOLLA-213)도 바깥 네트워크 권한으로 보낸다. 임시 예외 entitlement가 없다. 1.2.0부터 선물 알림에 Apple 푸시 entitlement(`com.apple.developer.aps-environment`, EOLLA-330)를 쓴다. 새 권한 창은 없고 돌봄 알림에서 받은 알림 권한을 쓴다.
2. 비공개 API(선택자 문자열 호출, `dlopen`, CGS 함수, 밑줄 키)를 쓰지 않는다.
3. 1.0에는 앱 내 구입이 없다. 상점 화면과 구매 복원은 숨겨져 있고 StoreKit을 시작하지 않는다(고친 것 7번).
4. 무료 알에서는 3% 확률로 특별한 품종(구입 버전에서 팔 품종)이 나온다(2026-11-18). 알은 사는 것이 아니라서 확률 공개(3.1.1의 구매하는 무작위 아이템) 대상은 아니지만 도감 제목 줄 오른쪽 위 "확률에 관하여" 화면(`PetOddsView`)에 모든 확률을 공개한다: 특별한 품종 3%(품종마다 0.33%), 금빛 특별 무늬 5%. 털색은 그 종의 실제 털색만 나온다(판타지 색은 EOLLA-159에서 없앰). 구입 버전에서는 산 품종에도 특별 무늬가 무작위로 붙으므로 상점에도 이 확률을 보여야 한다(3.1.1).
5. 업데이트는 App Store로만 한다(`AppUpdate`, 번들 ID만 보내는 공개 조회 API). 스스로 내려받아 설치하지 않는다(2.4.5(vii)). 새 버전 시스템 알림(EOLLA-234)은 이 앱의 업데이트만 알리고 홍보나 다른 앱 안내는 넣지 않는다. 같은 버전은 7일에 한 번만 알리고 설정의 "업데이트 알림"으로 끌 수 있다(4.5.4). 알림 권한은 돌봄 알림에서 받은 것을 쓰고 새로 묻지 않는다. 새 선물 알림(EOLLA-292, "깜짝 선물이 도착했어요")도 같은 권한을 쓰고, 관리자가 이 사용자의 선물 받는 번호로 보낸 선물이 있을 때만 보낸다. 1.2.0부터는 관리자가 선물을 보낼 때 서버가 Apple 푸시로 보내고(EOLLA-330), 푸시를 받지 못한 선물만 하루 한 번 확인에서 보낸다. 선물이 없는 푸시나 홍보 문구는 보내지 않는다(4.5.4). 알림을 허용하지 않은 사람의 토큰은 서버에 보내지 않는다. 설정의 "선물 알림"으로 앱 안에서도 끌 수 있다(EOLLA-346).
6. Apple 날씨 출처 표시와 법적 고지 링크가 설정에 있다.
7. 위치 권한 문구(`NSLocationUsageDescription`, `NSLocationWhenInUseUsageDescription`)가 한국어, 영어, 일본어, 중국어 간체로 있다. 알림과 위치 권한은 펫이 생긴 뒤에 묻는다.
8. 암호화 신고 `ITSAppUsesNonExemptEncryption`이 NO다(HTTPS만 쓴다).
9. 첫 실행에는 보통 앱처럼 온보딩 창이 뜨고, 메뉴 막대 메뉴에 종료(Cmd+Q)가 있다.
10. 키 입력은 횟수만 센다(`PetWork`). 권한을 묻지 않으므로 키로거로 보일 일은 없지만 심사 메모에 적는다. 펫이 화면에 없어 노트북이 나올 수 없는 동안(알, 부화 중, 숨김)에는 세지 않는다(2.5.14, EOLLA-249). 메뉴 막대의 켜짐 표시는 1.0이 없이 통과해 뺐다(EOLLA-252). 새 측정을 더할 때도 화면에 표시가 없는 동안은 읽지 않는다.
11. 앱 화면에 다른 플랫폼(Windows 등), 베타, TestFlight, "곧 나옴" 같은 말이 없다(2.3.10, 2.1). 번역이 빠진 문구는 화면에 쓰이지 않는 것뿐이다(2026-11-18 점검).
12. 마우스 위치는 전역 이벤트 감시(`NSEvent.addGlobalMonitorForEvents`, 마우스 이동과 끌기만)로 읽는다. 손쉬운 사용이나 입력 모니터링 권한이 필요 없다. 배터리는 IOKit 전원 정보(`IOPSCopyPowerSourcesInfo`), 발열은 `ProcessInfo.thermalState`로 읽는다. 둘 다 공개 API이고 권한이 없다.
13. `PrivacyInfo.xcprivacy`에 구입 내역(PurchaseHistory)이 남아 있다. 1.0과 1.1.0은 구입이 없어 실제로 보내지 않지만 구입 버전에서 다시 쓰고, 신고를 넉넉히 하는 것은 반려 사유가 아니다. App Store Connect 라벨과 같게 둔다.
14. 1.1.0 심사 점검(2026-12-01): Release 빌드가 성공하고, 빌드한 Info.plist에 위치 사용 이유 두 키, `ITSAppUsesNonExemptEncryption` NO, `LSUIElement`가 있다. 바이너리에 개발용 서버 주소(`EOLLA_API_BASE`)가 없고 디버그 창은 열 길이 없다. entitlement는 샌드박스, 바깥 네트워크, 위치, WeatherKit, iCloud 키 값 저장소, 키체인뿐이다. 매니페스트의 이메일, 고객 지원, 기타 진단(사용자와 연결됨)이 11월 30일 게시한 라벨과 같다. 위치는 `kCLLocationAccuracyReduced`로만 받는다. 재설정이 지우는 범위와 업데이트 확인에 보내는 값이 처리방침과 같다. 처리방침 네 언어가 12월 1일 시행이고 장소 문장이 없으며 피드백 절이 있다. 화면 문구는 네 언어가 모두 있다.
16. 공지사항(EOLLA-339): 오른쪽 아래 "공지사항" 링크는 늘 보이고 내용은 서버가 내려 주는 글과 링크뿐이다. 앱 기능을 켜거나 숨은 화면을 여는 데 쓰지 않는다(2.3.1). 새 권한은 없다.
15. 이벤트(EOLLA-338): 위쪽 "이벤트" 버튼은 열린 이벤트가 없어도 늘 보이고, 이벤트 내용과 날짜는 서버가 내려 준다. 앱 안에 날짜로 열리는 숨은 화면이나 콘텐츠는 없다(2.3.1). 보상은 무료이고 이벤트마다 한 번 받는 아이템이며 팔지 않는다. 보상이 보물상자면 다른 상자처럼 칸 설명 창에 확률을 적는다(3.1.1). 심사 중에 이벤트를 보이려면 심사 기간에 걸친 이벤트를 하나 열어 둔다. 바깥 네트워크 권한 말고 새 권한은 없다.
17. 마을(2.0.0): 새 권한, 새 네트워크 요청, 새로 저장하는 개인정보가 없다. 키는 관리 창이 맨 앞일 때 앱 안에서만 받는다(`NSEvent.addLocalMonitorForEvents`). 다른 앱을 쓰는 동안의 키는 보지 않고, 커서를 가두거나 숨기지 않는다. 마을은 앱 안의 코드로 만들며 내려받는 콘텐츠가 없다. 시각과 날씨에 따라 풍경만 바뀌고 숨은 기능이 열리지 않는다(2.3.1). 돌봄 게이지의 도트 그림(당근, 물방울)과 마을의 도형, 무늬는 모두 이 앱을 위해 코드로 그린 것이고 다른 게임의 그림, 이름, 소리를 쓰지 않는다(5.2.1). 하트나 고기처럼 다른 게임의 상태 줄을 떠올리게 하는 모양도 일부러 피했다.

## 구입 버전에서 할 것 (앱 내 구입)

1.1.0도 앱 내 구입 없이 낸다(사용자 결정, 2026-12-01. 유료 앱 계약과 상품이 준비되지 않았다). 아래는 앱 내 구입을 처음 넣는 버전(구입 버전, 번호는 그때 정한다)에서 한다.

1. 인앱 구입 상품 등록(사용자 대기 중): 유료 앱 계약과 상품 10개(품종 9, 전체 해금 1)를 등록하기 전에 제출하면 상점에 가격이 안 뜨고 "상점을 불러오지 못했어요"만 보여 2.1(완성도)로 반려된다. 순서와 상점을 다시 켜는 법(`BreedShop.enabled = true`)은 [app-store-connect-iap.md](app-store-connect-iap.md). 상품은 구입 버전과 함께 심사에 올린다.
2. 다시 확인할 것: 가격은 StoreKit의 `displayPrice`로만 보인다. 구매 복원이 설정과 상점 두 곳에 있다. 유료 품종은 골라서 사는 비소모성 상품이라 돈을 내고 사는 것은 무작위가 아니다. 지금 있는 아홉 품종을 한 번에 여는 전체 해금 묶음(`dev.hidly.eolla.breed.all`)도 비소모성 상품이다.
3. 구입 버전 심사 메모의 2번 문장에 Shop을 다시 넣고, 3번을 구입 안내로 바꾼다.

   "3. In-app purchases: open Shop from the main window, click the price button on a breed, then adopt its egg from the same card. Restore Purchases is in Shop and Settings. The Shop also offers one non-consumable that unlocks all nine current breeds. Eggs are free and never purchased: a free egg has a 3% chance to hatch a breed that is also sold, and the odds are shown at the bottom of Collection. Purchases are never randomized."

## 1.1.0 심사 점검 때 같이 할 것 (EOLLA-185)

1.1.0 심사 점검을 요청받으면 아래를 한다(사용자 결정, 2026-11-27). 2026-12-01 점검에서 1.1.0은 앱 내 구입 없이 내기로 해 위 "구입 버전에서 할 것"은 하지 않았다.

1. 소개 사이트의 장소 기억하기 문구 지우기: eolla-intro의 `feat/EOLLA-185-remove-places` 브랜치에 네 언어의 개인정보 처리방침, 위치 질문, "낯선 곳에서는 조금 낯을 가려요" 카드를 날씨 전용으로 고친 변경이 있다. App Store에 있는 1.0에는 장소 기억하기가 아직 있어서 사이트를 먼저 바꾸면 처리방침이 실제 앱과 어긋난다. 그래서 1.1.0 심사 점검 때 이 브랜치를 `develop`으로 PR을 올려 머지한다(승인 규칙은 AGENTS.md Git 절 2번). 2026-11-30에 eolla-intro PR #2로 `develop`에 머지해 끝냈다.
2. 머지 전에 브랜치를 최신 `develop`과 합쳐 충돌을 풀고, 처리방침의 시행일(Effective)을 머지하는 날로 바꾼다. 2026-11-30에 시행일을 심사 제출일인 2026년 12월 1일로 바꾸고(사용자 결정), 데이터 삭제 절을 1.1의 재설정(모든 펫 기록 삭제, EOLLA-181)에 맞추고, 바뀌기 전 방침(2026-11-24, 2026-11-27 시행)을 처리방침 위쪽 시행일 목록에서 고를 수 있게 남겼다. 그때 브랜치는 `develop`보다 앞서 있기만 해 충돌이 없었다. 12월 1일보다 늦게 머지하면 시행일을 머지하는 날로 다시 고친다. 그 사이 처리방침이 다른 이유로 바뀌었다면 장소 문장(familiar places, Saved Places, Nominatim, 동네 이름)이 다시 들어가지 않았는지 네 언어 모두 본다.
3. 배포 뒤 https://eolla.hidly.dev/privacy/ 에서 장소 관련 문장이 사라지고 날씨와 대략적인 위치 문장은 남아 있는지 확인한다(남은 일 4번과 같은 방법).
4. 앱 쪽은 이미 고쳤다: 위치 사용 이유 문구, 심사 메모 초안 5번, README Privacy. App Store Connect 개인정보 라벨의 대략적인 위치(분석 용도)는 그대로 둔다(Firebase가 IP로 대략적인 위치를 얻기 때문, [analytics.md](analytics.md)).
5. Windows판이 1.1.0보다 먼저 나가면 그동안 처리방침이 Windows판에 없는 장소 기능까지 적고 있게 된다. 실제보다 많이 적는 쪽이라 문제는 없고, 위 1번 머지로 함께 맞춘다.
6. 피드백 보내기(EOLLA-213): 처리방침에 피드백 절을 더한다(2026-11-30 완료: eolla-intro PR #3을 `develop`에 머지했고 https://eolla.hidly.dev/privacy/ 네 언어에 "Mac app feedback" 절이 보이는 것을 확인했다. App Store Connect 라벨도 같은 날 게시했다. 남은 것은 TestFlight 확인). 받는 것(의견, 함께 보내는 진단 값, 고른 사람만 이메일), 쓰는 곳(문제 찾기, 결과 안내), 보관 기간(피드백은 기한 없이, 이메일은 결과를 알리면 바로, 늦어도 90일. 사용자 결정 2026-11-30), 처리 위치(AWS 서울 리전. CloudFront가 요청을 사용자와 가까운 곳에서 받아 넘기지만 저장은 서울에만 한다), 처리 위탁(Atlassian의 Jira에 의견과 진단 값을 이슈로 옮기고, Slack에 의견 앞부분과 진단 값을 알린다. 이메일은 둘 다 옮기지 않는다. 두 회사의 저장 위치에 따라 국외 이전으로 적는다), 지우기 요청 방법을 네 언어로 쓴다. 시행일이 12월 1일이므로 그날 안에 머지하면 시행일은 그대로 둔다. App Store Connect 개인정보 라벨에 이메일 주소와 고객 지원(사용자와 연결됨, 앱 기능)을 더하고 기타 진단 데이터를 사용자와 연결됨으로 바꾼다([analytics.md](analytics.md)). 서버(`api.eolla.hidly.dev`)가 배포되어 실제로 받는지 TestFlight에서 확인한다(배포 전이면 2.1 완성도 반려 위험).

## 새 기능을 만들 때 지킬 것

1. 사용자가 고르기 전에 로그인 항목, 알림, 위치처럼 시스템에 남는 것을 켜지 않는다(2.4.5(iii), 5.1.1).
2. 앱이 보내거나 저장하는 정보가 바뀌면 같은 작업 안에서 [analytics.md](analytics.md)의 라벨, `PrivacyInfo.xcprivacy`, README Privacy, eolla-intro의 처리방침을 함께 고친다.
3. 앱에 자체 코드 입력란(프로모션 코드, 쿠폰, 라이선스 키)을 두지 않는다(3.1.1, EOLLA-346). 숨은 동작, 몰래 여는 메뉴, 원격으로 켜는 기능을 두지 않는다(2.3.1). 개발용 도구는 `#if DEBUG` 안에 둔다.
4. 유료 콘텐츠는 StoreKit으로만 판다. 무작위로 유료 콘텐츠를 주게 되면 확률을 먼저 보여 준다(3.1.1). 보물상자(EOLLA-295)는 특별 품종을 무작위로 주므로 칸 설명 창에 품종마다 확률과 금빛 확률을 적는다. 화면의 확률과 뽑기는 같은 계산이다. 상자는 팔지 않고 선물과 이벤트로만 준다(코드 입력은 EOLLA-346에서 뺌). 상자를 팔게 되면 사기 전에 확률이 보이는지 다시 본다([feature-chests.md](feature-chests.md)).
5. 새 권한이나 entitlement가 필요하면 권한 문구를 지원하는 네 언어(한국어, 영어, 일본어, 중국어 간체)로 쓰고 이 문서의 "문제없음으로 확인한 것"을 고친다.
6. 시스템 권한 창 앞에 직접 만든 안내를 두면 버튼은 "계속"(Continue)이나 "다음"처럼 중립적인 말로 쓴다. "허용", "Allow", "켜 주세요"처럼 허용을 권하는 말을 쓰지 않고, 왜 필요한지만 알린다. 거절한 사람에게는 시스템 설정으로 가는 길만 둔다(5.1.1(iv), 1.0 (34) 반려).
7. 사용자나 사용 데이터를 기기 밖으로 보내는 것은 고르기 전에는 꺼짐으로 두고, 동의 화면의 두 답은 같은 모양으로 둔다(5.1.1(ii)).
8. 메타데이터(이름, 부제, 설명, 키워드, 스크린샷)에 Mac, MacBook, Apple 같은 상표를 제품 이름처럼 쓰지 않는다. "on your Mac"은 상표 지침상 허용되지만 심사에서 문제 삼을 여지를 없애려고 지금은 Mac이라는 말을 아예 쓰지 않고 "화면", "컴퓨터"로 쓴다(5.2.5, 1.0 (34) 반려, 2026-11-24 결정). 스크린샷 안의 글도 같다(맥북은 노트북으로).
9. 기능을 지우거나 화면을 크게 바꾸면 App Store 설명과 스크린샷도 같은 버전에서 고친다(2.3). 1.1.0에서 지운 장소 기억하기가 1.1.1 설명까지 남아 있었다.
