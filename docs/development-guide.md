# 개발 가이드

새 기능을 추가하거나 코드를 바꿀 때 따르는 규칙. 현재 구조는 [architecture.md](architecture.md)를 본다.

## 문서 갱신 규칙

기능을 추가하거나 동작을 바꾸면 **같은 작업 안에서** 문서도 갱신한다. 코드만 바꾸고 끝내지 않는다.

| 이런 변경을 했으면 | 이 문서를 갱신 |
| --- | --- |
| 화면(뷰, 창, 메뉴) 추가, 변경, 삭제 | `architecture.md`의 화면 |
| 파일이나 폴더 구조 추가, 삭제 | `architecture.md`의 구조 |
| 빌드 설정, entitlement, 서명, 최소 OS 변경 | `architecture.md`의 빌드 설정, 한눈에 보기 |
| 의존성(Swift Package 등) 추가 | `architecture.md`의 한눈에 보기 |
| 타깃(테스트 등) 추가 | `architecture.md`의 한눈에 보기, `AGENTS.md`의 스택 명령 |
| 펫 모델, 동작, 성장, 저장 및 작업실 변경 | `pet-development.md`의 해당 절과 작업 기록도 갱신 |
| 알려진 이슈 해결 또는 새로 발견 | `architecture.md`의 알려진 이슈 표 |
| 손쉬운 사용 지원 상태, 접근성 이름이나 글자색 변경 | `accessibility.md`의 표시 상태, 구현한 것, 대비 |
| 사용 통계 이벤트, 사용자 속성 추가나 변경, 새 사용자 동작 | `analytics.md`의 이벤트 표 (새 동작에는 `PetStore.track`으로 이벤트를 단다) |
| 의존성, 개인정보 처리(수집, 전송), 공개 기능 목록 변경 | `README.md`의 Features, Privacy, Tech Stack (나중에 공개할 저장소의 첫 화면이다) |
| 사용자에게 보이는 기능, 펫 동작, 성장, 저장 형식, 리소스 JSON 변경 | `../eolla-windows` 코드도 같이 고쳐 같이 커밋과 푸시하고 `feature-windows.md`의 반영 현황 갱신 (반영 못 하면 "아직 반영되지 않은 변경" 표에 적는다) |
| 코드 규칙, 작업 방식 변경 | 이 문서 또는 `AGENTS.md` |

1. 갱신할 때 `architecture.md` 상단의 **마지막 갱신** 줄도 날짜와 한 줄 요약으로 바꾼다.
2. 새 문서를 `docs/`에 추가하면 `AGENTS.md`의 문서 목록에도 추가한다.
3. `CLAUDE.md`는 `@AGENTS.md`만 담고 있다. 에이전트 지시는 항상 `AGENTS.md`에 쓴다.

## 새 기능 추가 체크리스트

1. `eolla/` 아래에 Swift 파일을 만든다 (동기화 폴더라서 프로젝트 파일 수정은 필요 없다)
2. 뷰라면 파일 끝에 `#Preview`를 둔다
3. 새 시스템 권한(네트워크, 파일 쓰기 등)이 필요하면 빌드 설정을 바꾼다
4. 화면이 있으면 [accessibility.md](accessibility.md)의 "화면을 만들 때 지킬 것"을 확인한다 (버튼 이름, 토글 제목, 장식 숨기기, 글자 대비, 움직임 줄이기)
5. `xcodebuild -project eolla.xcodeproj -scheme eolla -configuration Debug build`로 컴파일 확인. macOS가 그려 주는 화면(유리 효과, 창, 메뉴 막대)을 바꿨으면 Sequoia 15, Tahoe 26, 27에서 실행해 본다([주의할 점](#주의할-점) 3번)
6. `../eolla-windows`에도 같은 기능을 넣고 두 저장소를 같이 커밋한다([AGENTS.md의 두 앱을 함께 고친다](../AGENTS.md))
7. 문서 갱신 ([위 표](#문서-갱신-규칙))

## 구조 규칙

1. 앱 소스는 모두 `eolla/` 폴더에 둔다. 폴더가 `"kind": "folder"`로 타깃에 연결되어 있어서 파일을 넣기만 하면 빌드에 포함된다.
2. `project.xcproj`는 Xcode가 관리한다. 설정 변경은 가능하면 Xcode에서 하고, 직접 고쳤다면 Xcode로 열어 깨지지 않았는지 확인한다.

## 뷰 작성

기존 템플릿의 형태를 따른다.

```swift
struct ContentView: View {
    var body: some View {
        VStack { ... }
            .padding()
    }
}

#Preview {
    ContentView()
}
```

1. 뷰는 `struct`와 `View` 프로토콜로 만든다.
2. 미리보기는 `PreviewProvider` 대신 `#Preview` 매크로를 쓴다.
3. VoiceOver, 음성 명령, 대비 규칙은 [accessibility.md](accessibility.md)를 따른다. 특히 `Toggle("")`처럼 빈 제목을 쓰지 않고, 글자색에 투명도를 곱하지 않는다.
4. 누를 수 있는 곳(버튼, 링크, 카드, 스위치, 메뉴)에는 손가락 커서를 붙인다(웹의 `cursor: pointer`, 사용자 결정 2026-11-17). 버튼에는 `.petPointer()`(`PetUI.swift`)를 `.buttonStyle` 바로 뒤, `.disabled`보다 앞에 붙여 꺼진 버튼에서는 화살표가 되게 한다. `PetPrimaryButton`, `PetSoftButton`, 간식 메뉴는 부품 안에 이미 붙어 있다. 메뉴 막대 메뉴와 확인 창의 시스템 버튼은 macOS 기본을 따른다.

## 화면 용어

화면 문구는 같은 대상을 늘 같은 말로 부른다(사용자 결정, 2026-11-17). 새 문구를 쓰거나 고치기 전에 이 표를 본다. 코드 이름과 주석, 기획 문서는 예전 말("친구", "우리 집")을 써도 된다.

| 대상 | 쓰는 말 | 쓰지 않는 말 |
| --- | --- | --- |
| 사용자가 키우는 캐릭터 | 펫, 현재 펫, 쉬고 있는 펫 | 친구, 지금 친구 |
| 앱 이름 | Eolla (한국어 화면에서도 영어로) | 얼라 |
| 새 알 데려오기(문 앞 알, 다 자란 뒤의 알) | 새 알, 새로운 알, 알 받기(버튼, 사용자 결정 2026-11-18). 다 자란 뒤 새 알 칸의 설명에서만 "주우면", "줍는 즉시"를 쓴다(사용자 문구) | 데려오기(버튼), 맞이하기, 찾아온 알, 문 앞 알 |
| 산 유료 품종의 알 | 알 받기 | |
| 쉬는 펫을 바탕화면에 내기 | 이름 표시하기, 펫 바꾸기 | 데리고 나오기, 우리 집 |
| 바탕화면에서 감추기 | 잠시 숨기기, 다시 보이기, 숨어 있음 | 쉬는 중(쉬고 있는 펫과 헷갈린다) |
| 먹이 | 간식 주기, 물 주기 | 간식, 물(메뉴 항목으로 쓸 때) |
| iCloud | 백업 | 보관(iCloud에 쓸 때) |
| 방향 | 오른쪽 아래 | 우측 하단 |
| 함께 지낸 시간 | 함께한 지 n일 | 함께한지 |

### 화면 문구 쓰는 법

에이전트가 쓴 문구를 사람이 다시 고치는 일이 가장 많았다(2026-11-20). 윤환이 고친 커밋(aa6cf78, 2269e45, 3f6e7e6, aafc111, 2e44a66)에서 정리한 규칙이다. 문구를 처음 쓸 때부터 따른다.

1. 기능만 말한다. 꾸밈말과 은유를 빼고, 동작 원리나 저장 방식 설명은 화면에 쓰지 않는다. 넣을지 애매한 설명 문장은 넣지 않는다.
   1. 전: "{이름} 곁에 알이 하나 굴러왔어요" 후: "어라? 새 알이 도착했어요!"
   2. 전: "약 3km 크기로 뭉갠 대략적인 위치와 ... 익숙한 곳이 돼요." 후: 삭제
2. 상태 표시는 문장이 아니라 짧은 명사로 쓴다. 전: "배고파요", "나와 있어요" 후: "배고픔", "사용 중"
3. 말투는 자리에 따라 나눈다. 설정 항목 설명은 합니다체("자동으로 실행됩니다", "전송합니다"), 펫의 말과 안내는 해요체다. 해요체로 통일하지 않는다.
4. 느낌표는 펫의 말과 반가운 순간에만 쓴다. 설명 문장에는 쓰지 않는다.
5. 결과를 구체적으로 적는다. 어디로 가는지("내 펫 탭"), 무엇을 보내는지("로그와 오류").
6. 쉬운 말과 맞춤법: "우측 하단" 대신 "오른쪽 아래", "함께한지" 대신 "함께한 지".
7. 영어: Mac이므로 Tap, Press 대신 Click. 직역 대신 구어("Charging time!" 대신 "Yay, charging!"). 말풍선은 주어를 분명히("Your Mac is hot, so I'm hot too"). 곧은 따옴표 '.
8. 숨은 동작, 미리 만든 확장, 쓰지 않는 번역 키는 만들지 않는다.

## 다국어

1. 사용자에게 보이는 문구를 추가하거나 바꾸면 `eolla/Localizable.xcstrings`에 같은 키로 `en`, `ko`, `ja`, `zh-Hans` 값을 함께 넣는다. 키는 코드에 적은 한국어 문구다. 형식 지정자가 둘 이상이면 `ja`와 `zh-Hans`도 `%1$lld`처럼 순서를 적는다. 일본어와 중국어에는 복수형이 없어 영어의 plural 변형 대신 한 문장으로 쓴다.
2. `Text`, `Button`, `.help` 등에 문자열 리터럴을 직접 쓰면 자동으로 번역된다. `String` 변수로 넘기면 번역되지 않으므로 `String(localized:)`, `LocalizedStringKey`나 `LocalizedStringResource`를 쓴다.
3. 번역하면 안 되는 글자(로고 등)는 `Text(verbatim:)`을 쓴다.
4. 빌드한 뒤 DerivedData의 `*.stringsdata`에서 추출된 키를 확인할 수 있다. 카탈로그에 없는 키는 영어 환경에서도 한국어로 보인다.
5. 빠진 번역 찾기: `xcodebuild -exportLocalizations -project eolla.xcodeproj -localizationPath <폴더> -exportLanguage en`으로 xliff를 뽑아 `state="translated"`가 아니거나 한국어가 그대로인 항목을 본다. 권한 문구는 `eolla/InfoPlist.xcstrings`에 있다.
5-1. 한 화면에 다른 언어가 섞이지 않게 할 것(2026-11-18 전수 점검에서 정함):
   1. 짧은 낱말을 나열할 때 `", "`를 직접 쓰지 않고 `PetContent.listSeparator`를 쓴다. 일본어와 중국어는 "、"다.
   2. 소개 사이트, 개인정보 처리방침, 이용약관 주소는 `PetContent.site(_:)`로 만든다. 앱 언어에 맞는 페이지(/ko/, /ja/, /zh-Hans/)를 연다.
   3. 언어마다 문장 구조가 다른 문구(조사가 붙는 이름 등)는 `AppLanguage.running`으로 나눠 네 언어를 모두 쓴다(`PetStore.revealLine`, `newEggLines`).
   4. Info.plist 문구(앱 이름, 위치 사용 이유, 저작권)도 `InfoPlist.xcstrings`에 네 언어를 둔다. 저작권은 한국어만 "© 2026 숨은빛청년들"이고 나머지는 "© 2026 HIDDENLIGHTYOUTH"다(사용자 결정, 2026-11-18).
   5. 점검 순서: Release 빌드의 `*.stringsdata`(코드에서 번역 대상으로 뽑힌 키와 위치)를 카탈로그와 대조해 네 언어 번역이 다 있는지 본다. 코드의 한국어 리터럴 중 `*.stringsdata`에 없는 것(번역을 거치지 않는 것)을 찾는다. 콘텐츠 JSON의 이름에 네 언어가 다 있는지 본다. 마지막으로 `scripts/render`로 주요 화면을 `-AppleLanguages "(ja)"`, `"(zh-Hans)"`로 찍어 눈으로 본다.
   6. 글이 넘치지 않게 할 것: 영어와 일본어 번역은 한국어보다 길다. 설명 옆에 놓인 버튼처럼 폭이 정해지지 않은 줄의 버튼은 `PetPrimaryButton(..., padding: 16)`에 `.frame(minWidth:).fixedSize()`를 붙여 글자 길이만큼 넓어지게 한다(버튼 글자는 `lineLimit(1)`). 말풍선처럼 폭이 고정된 곳에 들어갈 문구는 네 언어 중 가장 긴 것을 렌더링해 한 줄에 들어가는지 본다. 설명 글은 두 줄로 내려가도 된다.
6. 영어 문구 규칙(macOS 표기 기준, 2026-11-13):
   1. 버튼, 메뉴 항목, 창과 화면 제목은 단어 첫 글자를 대문자로 쓴다(Title Case): Say Hi, Get a New Egg, Show Pet, Hide Pet, Open Eolla, Friends You've Met.
   2. 설정 항목 이름, 토글, 설명, 상태 한 줄과 상태 표시는 첫 글자만 대문자로 쓴다: Reduce motion, Reset position, Taking a break, Low battery.
   3. 앱 이름은 첫 글자를 대문자로 쓴 Eolla다(사용자 결정, 2026-11-13). 한국어 화면에서도 "얼라"로 옮기지 않고 Eolla로 쓴다(사용자 결정, 2026-11-17). 조사는 "얼라"로 읽은 소리에 맞춘다(Eolla가, Eolla를). 폴더, 타깃, 스킴, 번들 ID와 저장 키는 소문자 eolla 그대로다.
   4. 말투: 짧고 다정하게. please, successfully, 느낌표 남발을 쓰지 않는다. 펫의 말(인사)만 느낌표를 쓴다.
   5. 종 이름과 음식 이름은 메뉴에 그대로 나오므로 Title Case다(Crested Gecko, Fruit Puree). 종이 드러나는 한 줄은 관사가 필요 없게 "Meet Mochi, the Crested Gecko!"로 쓴다.
   6. 펫 이름 무작위 목록은 언어마다 따로 둔다(`PetStore.randomNames`의 키).
8. 앱 언어 고르기: 설정의 "언어"(시스템 설정 따르기, 한국어, English, 日本語, 简体中文, `AppLanguage.swift`). 언어를 더하려면 `AppLanguage`에 case를 더하고(rawValue는 lproj 이름), 두 카탈로그와 콘텐츠 JSON의 `name`에 같은 키로 번역을 넣는다. macOS 앱별 언어와 같은 자리(이 앱의 `AppleLanguages`)에 저장해 시스템 설정의 언어 및 지역과 늘 같다. 지금 화면 언어와 다르면 다시 열지 묻고, 다시 열기 전에 상태를 저장한다. 언어 이름은 늘 그 언어로 적는다(노션, 텔레그램과 같은 방식).
7. 영어 화면 확인: 앱을 `-AppleLanguages "(en)"` 인자로 실행하면 영어로 뜬다(일본어는 `"(ja)"`, 중국어는 `"(zh-Hans)"`). 화면 밖 캡처로 메뉴 막대 창, 관리 창, 설정, 도감, 상점에서 잘리는 글자가 없는지 본다.
9. 일본어와 중국어 문구 규칙(2026-11-18): 펫의 말은 한국어 해요체처럼 다정하게 쓴다(일본어는 です와 ます, 중국어는 구어체). 단계 이름은 일본어 タマゴ, あかちゃん, チビ, おとな, 중국어 蛋, 宝宝, 小家伙, 成年이다([eolla-rules.md](eolla-rules.md) 2절). macOS 용어는 그 언어의 시스템 설정 표기를 따른다(움직임 줄이기는 視差効果を減らす, 减弱动态效果). 가운데점(U+30FB 포함)은 쓰지 않는다.

## 동시성

1. `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`라서 따로 표시하지 않은 타입과 함수는 MainActor에서 돈다.
2. 무거운 작업(파일 처리, 네트워크 디코딩 등)은 `nonisolated`나 `@concurrent`로 명시해 메인 스레드를 막지 않는다.

## 주의할 점

1. 앱 샌드박스가 켜져 있어 기본적으로 네트워크와 임의 파일 접근이 막혀 있다. 기능이 조용히 실패하면 entitlement부터 확인한다.
2. `xcuserdata/`는 `.gitignore`로 제외된다. 팀이 같은 스킴을 써야 하면 스킴을 Shared로 바꿔 `xcshareddata/`에 커밋한다.
3. 개발 Mac에서 된다고 다른 macOS에서도 되는 것은 아니다. EOLLA-156의 간식과 물 글자 뒤집힘은 개발 Mac(27.2.1)과 Sequoia 15에서는 생기지 않고 Tahoe 26.6부터 최신 26.7.3까지 모두 생겼다. 최소 지원 버전(15.0)을 낮출 때는 빌드만 통과했다고 끝내지 않는다. 유리 효과(`petGlass`), 창, 메뉴 막대, 바탕화면 패널처럼 macOS가 그려 주는 부분을 바꾸면 Sequoia 15, Tahoe 26 최신, 27 최신에서 직접 실행해 본다. 실기가 없으면 가상 머신으로 시험한다(EOLLA-156 Jira 댓글에 만드는 방법이 있다). 최소 지원 버전을 더 낮추거나 새 macOS가 나와 지원 범위가 넓어질 때도 같다.
