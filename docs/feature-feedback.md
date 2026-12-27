# 피드백 보내기

> 2026-11-30 처음 작성(EOLLA-213). 1.1.0(12월 1일 심사 제출)에 넣는다. 서버는 별도 저장소 `eolla-server`(로컬 `../eolla-server`)에 있다.

## 한 줄 요약

앱 안에서 의견을 써서 보내면, 앱과 macOS 버전, 지금 펫 상태, 주요 설정이 함께 `https://api.eolla.hidly.dev/v1/feedback`으로 간다. 원하는 사람만 이메일을 남겨 처리 결과를 받는다.

## 결정한 것 (사용자 결정, 2026-11-30)

1. 첫 백엔드는 AWS Lambda Web Functions(Node.js 24)로 만들고 `eolla-server` 저장소에 둔다. 배포는 사용자가 `eolla-server/docs/deploy.md` 순서대로 직접 한다.
2. 주소는 `api.eolla.hidly.dev`다. 앞에 CloudFront를 둔다(Web Function 엔드포인트에는 도메인을 바로 붙일 수 없다).
3. 1.1.0에는 받아서 저장하는 데까지만 넣는다. 처리 결과 메일(SES)과 관리 도구는 서버만 고치면 되므로 심사 뒤에 붙인다.
4. Windows는 이번 작업에서 다루지 않는다. "Windows에 아직 반영되지 않은 변경" 표에 적어 둔다(Windows판은 2026-12-01 EOLLA-242로 만들고 표에서 지웠다. 다음에 할 것 6번).
5. 보관 기간: 피드백은 기한 없이 두고, 이메일은 90일 둔다(결과를 알리면 바로 지운다). 바꾸려면 서버 설정(`FEEDBACK_DAYS`, `CONTACT_DAYS`), 처리방침, 이 문서를 같이 고친다.

## 사용 흐름

1. 여는 곳은 세 군데다.
   1. 첫 화면 오른쪽 아래 작은 글자 링크 "피드백"(공식 홈페이지 옆, 2026-11-30 사용자 요청. 처음에 위쪽 버튼 줄에 두었다가 너무 커서 옮겼다). 닫으면 첫 화면이다.
   2. 설정의 "피드백" 카드, "피드백 보내기" 줄의 보내기 버튼. 닫으면 설정으로 돌아온다.
   3. 메뉴 막대의 "피드백 보내기". 관리 창을 열고 피드백 화면을 펼친다. 닫으면 첫 화면이다. 펫이 없는 첫 실행(온보딩)에는 꺼져 있다.
2. 화면(`PetFeedbackView`)은 관리 창 전체에 펼치는 `PetPage`다. 따로 작은 창을 띄우지 않는다.
   1. 안내 한 줄 "Eolla를 쓰면서 불편했던 점이나 바라는 점을 알려주세요".
   2. 입력란(빈칸 안내 "피드백을 입력하세요"). 2,000자까지, 아래에 글자 수를 보인다. 넘으면 붉은 글자 "최대 2,000자까지 입력할 수 있습니다"로 알리고 전송을 막는다.
   3. "처리 결과를 이메일로 받기" 체크박스. 처음에는 꺼져 있다. 켜면 이메일 입력란(빈칸 안내 "이메일 주소")이 나오고, 형식이 틀리면 붉은 테두리와 "이메일 주소가 올바르지 않습니다."로 알린다. 아이디를 치면 `gmail.com`, `naver.com`, `icloud.com`, `daum.net`, `hanmail.net`, `kakao.com`, `outlook.com`, `nate.com`을 붙인 주소를 시스템 추천 목록(`textInputSuggestions`)으로 보이고, "@" 뒤를 치면 그 글자로 시작하는 곳만 남긴다(2026-11-30 사용자 요청).
   4. "함께 전송되는 정보" 접이식 목록(처음 이름은 "앱 정보 전송", 2026-11-30 사용자 요청으로 바꿈). 여닫는 줄 전체가 버튼이다(기본 DisclosureGroup은 꺾쇠와 글자만 눌려 잘 안 눌렸다, 2026-11-30). 펼치면 보낼 값을 묶음(앱, 시스템, 지금 펫, 펫 수, 설정)마다 그대로 보여 준다. 아래에 두었던 안내 "사용자의 앱 정보를 함께 전송하여 빠른 문제 해결에 사용합니다"는 사용자 요청으로 지웠다(2026-11-30).
   5. 전송 버튼(Command-Return). 입력란이 비었거나 이메일을 고르고 형식이 틀리면 꺼진다. 전송 뒤 1분 동안도 꺼지고 왼쪽에 "1분 뒤에 다시 전송할 수 있습니다"가 보인다(EOLLA-223, 앱을 다시 켜도 이어짐).
3. 낙관적으로 처리한다(사용자 결정, 2026-11-30). 서버가 잠들어 있다가 깨는 데(콜드 스타트) 걸리는 시간을 사용자가 기다리지 않게 하려는 것이다.
   1. 전송을 눌러 로컬 대기열에 저장되면 바로 "감사합니다" 화면으로 바뀌고 쓴 글을 비운다. 본문은 "피드백 처리가 완료되면, 결과를 이메일로 전송해드리겠습니다. 참여해 주셔서 감사합니다."(이메일을 남긴 경우)나 "피드백 처리가 완료되면, 추후 업데이트에 반영됩니다. 참여해 주셔서 감사합니다."이고, 버튼은 닫기 하나다.
   2. 실제 전송은 `PetFeedbackOutbox`가 뒤에서 한다. 로컬 저장에 실패하면 "피드백을 저장하지 못했습니다. 다시 시도해 주세요."를 보이고 VoiceOver로 읽어 주며 입력한 글과 이메일을 유지한다. 다시 전송할 수 있고 1분 제한은 시작되지 않는다. 깨진 대기열 파일은 비운 것으로 보고 다음 저장 때 덮는다(EOLLA-284).
   3. 보낼 줄은 앱 컨테이너의 `Application Support/Feedback/outbox.json`에 둔다. 앱을 껐다 켜도 이어서 보낸다(`AppDelegate`가 켤 때 `start`).
   4. 보낼 피드백은 10개까지만 쌓고, 넘으면 가장 오래된 것을 버린다(EOLLA-223). 실패하면 30초, 2분, 8분, 32분, 그다음은 1시간마다 다시 보낸다. 429(시간당 횟수 초과)는 1시간 뒤에 보낸다. 400(서버가 형식을 받지 않음)은 다시 보내도 같으므로 버린다. 14일이 지나도 못 보낸 것도 버린다(이메일을 기기에 오래 두지 않으려는 것).
   5. 피드백마다 `requestId`(UUID)를 붙이고 다시 보낼 때도 같은 값을 쓴다. 서버가 이미 받았는데 답만 못 받은 경우에도 한 번만 저장되고 Jira와 Slack도 한 번만 간다(2026-11-30 실제 서버에서 확인).
4. 쓰던 글(`PetFeedbackDraft`)은 화면을 닫았다 열어도 남고, 앱을 끄면 사라진다.
5. 화면 문구는 사용자가 정했다(2026-11-30, 피드백 화면 문구 정리 문서). 설정 카드와 메뉴 막대 문구, 앱 정보 목록의 항목 이름은 그대로다.

## 받은 피드백 보기

1. 피드백이 오면 서버가 Jira 피드백 전용 스페이스 FB에 이슈를 만든다(2026-11-30, 사용자 결정). 처음에는 작업 스페이스 EOLLA에 만들었으나 작업 카드와 섞여 2026-12-02에 FB로 나눴다(EOLLA-259). 고칠 것만 EOLLA 카드로 만들어 FB 이슈와 연결한다. 그 전에 EOLLA에 있던 피드백은 FB로 옮겼고, 시험으로 보낸 피드백(EOLLA-216~227, 231, 258)은 지웠다. 종류는 `작업`, 라벨은 앱에서 왔다는 `InApp`과 보낸 앱에 따라 `macOS` 또는 `Windows`다. 사람이 직접 듣고 적은 피드백은 `Direct`로 나눈다(라벨 규칙은 [jira.md](jira.md)). 제목은 "피드백: 의견 첫 줄"이다. 본문에 의견과 함께 보낸 정보가 있다.
2. 같은 때 Slack 채널에도 알림이 간다(Jira 링크, 의견 앞 300자, 앱 버전, 기기, 펫, 답장 원함 여부). 이메일은 이슈에도 Slack에도 넣지 않고 "답장 원함" 표시만 넣는다. 이메일은 `eolla-server`에서 `npm run feedback:list -- --emails`로 본다.
3. 계정, 토큰, 다시 만들기는 `eolla-server/docs/deploy.md`의 피드백 보기에 있다.

## 함께 전송되는 정보 목록에 보이는 값

요청 형식의 원본은 `eolla-server/docs/api.md`다. 키를 바꾸면 그 문서와 서버 검사(`src/feedback.ts`)를 같이 고친다.

| 묶음 | 키 | 값 |
| --- | --- | --- |
| 앱 | `platform`, `version`, `build`, `channel` | `macos`, 버전, 빌드 번호, `app_store`, `testflight`, `debug`. 배포 경로는 영수증만 본다(App Store 거래 정보를 묻지 않음, 심사 점검 고친 것 14번) |
| 시스템 | `os`, `model`, `arch`, `language` | macOS 버전(`15.5.0`), 기기 모델 식별자(`sysctl hw.model`, 예: `Mac15,3`), `arm64` 또는 `x86_64`, 시스템 첫 언어 |
| 지금 펫 | `species`, `family`, `color`, `stage`, `activeHours`, `hunger`, `thirst`, `mood`, `rare`, `lucky`, `hatched` | 펫이 없으면 `null` |
| 펫 수 | `raising`, `grown` | 키우는 펫, 다 자란 펫. 기다리는 펫(`waiting`)은 대기 칸을 없애며 뺐다(EOLLA-45). 서버는 없는 키를 건너뛴다 |
| 설정 | `visible`, `size`, `reducedMotion`, `weather`, `workAlong`(값은 새 설정 `workDesk`, EOLLA-355), `cloudSync`, `careReminders`, `launchAtLogin` | 참거짓, 크기는 퍼센트 |
| 그 밖 | `message`, `email`, `locale` | 의견, 고른 사람만 이메일, 앱 화면 언어(`ko`, `en`, `ja`, `zh-Hans`) |

보내지 않는 것: 펫 이름, 위치, 사용 통계 ID, 기기 고유 ID. 사용 통계를 꺼 둔 사람도 보낼 수 있다. 보내기 버튼을 누르는 것이 동의이고, 보낼 값은 화면에 먼저 다 보여 준다.

## 코드

| 위치 | 하는 일 |
| --- | --- |
| `eolla/PetFeedback.swift` | 보낼 값 모으기(`PetFeedback.context`), 요청 본문(`body`, `requestId` 포함), 한 번 보내기(`post`, 쿠키와 캐시를 남기지 않는 세션), 보낼 줄과 다시 보내기(`PetFeedbackOutbox`), 쓰던 글(`PetFeedbackDraft`) |
| `eolla/PetFeedbackView.swift` | 피드백 화면 |
| `eolla/ContentView.swift` | `PetHomePage.feedback`, 닫으면 연 곳으로 돌아가기(`feedbackReturn`), 설정의 "피드백" 카드 |
| `eolla/eollaApp.swift` | 메뉴 막대 "피드백 보내기", `AppDelegate.showFeedback` |

개발 빌드에서는 환경 변수 `EOLLA_API_BASE`(예: `http://localhost:3000`)로 로컬 서버에 보낼 수 있다. Xcode의 Edit Scheme, Run, Arguments, Environment Variables에 넣는다. 로컬 서버는 `../eolla-server`에서 `npm start`로 띄운다(메모리 저장소, 원본 확인 없음). 로컬 `http`로 보내려면 App Transport Security 예외가 필요할 수 있다. 막히면 배포한 주소로 시험한다.

## 개인정보와 심사

1. 개인정보 매니페스트(`PrivacyInfo.xcprivacy`)에 이메일 주소(`EmailAddress`)와 고객 지원(`CustomerSupport`)을 더했다. 둘 다 사용자와 연결됨, 추적 아님, 용도 앱 기능이다. 피드백과 함께 가는 진단 값이 이메일과 묶일 수 있어 기타 진단 데이터(`OtherDiagnosticData`)를 사용자와 연결됨으로 바꿨다. App Store Connect 라벨 값은 [analytics.md](analytics.md)의 "App Store Connect 개인정보 라벨"에 있다.
2. 소개 사이트 처리방침에 "Mac app feedback" 절을 네 언어로 더했다(2026-11-30, eolla-intro PR #3, 시행일 12월 1일 그대로). 받는 것, 보관 기간, 이메일 지우는 때, AWS 서울 리전, Atlassian과 Slack 위탁과 국외 이전, 지우기 요청을 적었고 배포된 페이지에서 확인했다. 같은 날 `develop`에 머지했다([app-review.md](app-review.md)의 1.1.0 심사 점검).
3. 심사 메모 7번에 피드백과 이메일 선택을 적었다([app-review.md](app-review.md)).
4. 바깥 네트워크 권한(`ENABLE_OUTGOING_NETWORK_CONNECTIONS`)은 이미 켜져 있어 entitlement는 바꾸지 않았다. 해시나 암호화를 직접 하지 않아 수출 규정 신고(`ITSAppUsesNonExemptEncryption = NO`)도 그대로다.

## 검증

1. 2026-11-30 Debug 빌드 성공. `eolla-server` 테스트 42개 통과.
2. 2026-11-30 서버를 서울에 배포했다(`eolla-server/docs/deploy.md`의 첫 배포 기록). 실제 주소 `https://api.eolla.hidly.dev`로 저장 201, CloudFront를 거치지 않은 요청 403, 형식 오류 400, 같은 IP 6번째 429, Jira 이슈 생성과 Slack 알림, 같은 `requestId` 두 번째 전송의 중복 처리(이슈와 알림 한 번씩)를 확인했다. 시험으로 만든 Jira 이슈와 서버 항목은 지웠다.
3. 같은 날 처리방침 피드백 절(eolla-intro PR #3)과 App Store Connect 개인정보 라벨 아홉 가지를 게시했다([app-review.md](app-review.md)).
4. 아직 하지 않은 것: 앱 화면에서 실제로 보내기, 감사 화면, 1분 제한, 앱을 다시 켰을 때 다시 보내기, VoiceOver, 네 언어 화면. 모두 TestFlight에서 본다.

## 다음에 할 것

1. 1.1.0 제출(2026-12-01): PR #79(EOLLA-208에서 211)는 2026-11-30에 `develop`에 머지했고, 2026-12-01에 `develop`을 `stage`에 올렸다(PR #90). TestFlight에서 위 4번을 확인한다. 제출할 때 심사 메모 7번(피드백)을 넣는다([app-review.md](app-review.md)의 심사 메모 초안).
2. Slack 웹훅 교체: 지금 웹훅 주소가 대화 기록에 노출되었다. Slack 앱 설정에서 새로 만들고 `eolla-server/docs/deploy.md`의 피드백 보기 절 명령으로 SSM 값을 바꾼 뒤 배포한다.
3. GitHub Actions: 조직 결제 문제로 아직 한 번도 돌지 않았다. 풀리면 `eolla-server` Actions에서 Re-run all jobs로 첫 자동 배포를 확인하고, 권한이 빠졌으면 `infra/github-actions.yaml`에 더한다. 그때까지 서버 배포는 사용자 Mac에서 `npm run deploy`로 한다.
4. AWS 로그인: 지금 루트 계정으로 배포했다. 관리자 권한의 IAM 사용자나 IAM Identity Center 사용자를 만들어 쓴다.
5. 처리 결과 메일과 관리 도구(서버 2단계, `eolla-server/docs/architecture.md`). Jira 이슈를 완료로 옮기면 결과 메일이 가게 잇는다.
6. Windows판 피드백 화면은 2026-12-01에 만들었다(EOLLA-242, `app.platform: "windows"`, `channel: "direct"`, 서버의 번체 `zh-Hant`는 EOLLA-241). 실제 Windows PC에서 보내기 확인이 남았다. 소개 사이트 처리방침의 피드백 절 이름이 "Mac app feedback"이라 Windows도 담도록 고칠지 정한다.
