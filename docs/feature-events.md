# 이벤트 (지운 크리스마스 이벤트와 되살리는 법)

> 마지막 갱신: 2026-11-18, 크리스마스 이벤트 화면을 지운 뒤 되살리는 법을 정리했다.

1.0에는 이벤트가 없다. 크리스마스 이벤트 화면은 커밋 3f6e7e6에서 모두 지웠고, 지운 코드는 그 앞 커밋 0796b75에 그대로 남아 있다. 출시 뒤 어떤 이벤트를 할지 다시 검토할 때 이 문서를 본다. 남은 코드는 없다(2026-11-18 `git grep`으로 확인).

## 1. 지운 것과 이유

1. 사용자 결정(2026-11-18): 출시에서 이벤트를 빼고, 출시 뒤 어떤 이벤트를 할지 다시 검토한다.
2. 이벤트에 보상이나 콘텐츠는 없었다. 2026년 12월 1일부터 25일까지 "펫과 함께 보낼 겨울 이벤트를 준비하고 있어요." 안내만 보여 주는 틀이었다.
3. 지운 것:
   1. 위쪽 버튼 줄의 이벤트 버튼(선물 상자 기호 `gift`)
   2. 이벤트 화면 `eolla/PetEventsView.swift`
   3. 트리 그림 `eolla/Assets.xcassets/ChristmasTree.imageset`
   4. 트리 그림을 만드는 Blender 스크립트 `scripts/render/christmas-tree.py`
   5. `event_opened` 통계
   6. 이벤트 화면에서만 쓰던 번역 문구

## 2. 화면이 어떻게 동작했나

1. 목록: 도감처럼 세 칸 격자에 이벤트 칸을 늘어놓았다. 칸은 상태별 묶음(진행 중, 예정, 종료됨)으로 나뉘고, 묶음 제목 옆에 칸 수를 적었다.
2. 칸: 위에 그림, 아래에 제목, 기간("2026년 12월 1일 ~ 12월 25일", 같은 해면 해를 한 번만), 남은 날("3일 뒤 시작", "5일 남음", "오늘 종료", "종료됨")을 두었다. 오른쪽 위의 상태 표시는 색과 글자를 함께 쓴다(진행 중 초록, 예정 금빛, 종료됨 회색). 끝난 이벤트는 그림이 흑백으로 흐려졌다. 마우스를 올리면 살짝 커졌다(동작 줄이기면 그대로).
3. 자세한 화면: 칸을 누르면 같은 창 안에서 큰 그림, 상태와 기간, 소개 글 순서로 보였다. 왼쪽 위 X나 Esc로 목록으로 돌아갔다.
4. 그림: 붉은 밤 배경, 화면 전체에 천천히 내리는 눈, 아래쪽 눈 언덕 두 겹, 그 위의 트리 그림. 큰 그림은 왼쪽에 "겨울 이벤트"와 "메리 크리스마스"를 두었다.
5. 눈 멈춤: 동작 줄이기(시스템 설정이나 앱 설정)가 켜져 있거나 앱이 뒤에 있을 때(`appearsActive`가 거짓) 눈이 멈췄다.
6. 상태는 날짜가 바뀌면 달라지므로 1분마다 다시 계산했다. 이벤트 목록은 `PetEvent.all`이고, 새 이벤트는 거기에 한 줄과 그림(`PetEventArt`)을 더하는 구조였다.
7. 손쉬운 사용: 그림, 눈, 언덕은 VoiceOver에서 숨기고 글만 읽었다. 칸은 이름이 제목, 값이 "상태, 기간, 남은 날", 힌트가 "자세히 보기"인 버튼 하나로 읽었다.

## 3. 되살릴 파일

```bash
git checkout 0796b75 -- eolla/PetEventsView.swift eolla/Assets.xcassets/ChristmasTree.imageset scripts/render/christmas-tree.py
```

트리 그림을 다시 만들려면 `/Applications/Blender.app/Contents/MacOS/Blender -b -P scripts/render/christmas-tree.py`를 실행한다. `ChristmasTree.imageset`에 투명 PNG(2x)를 쓴다.

## 4. 손으로 다시 이어 붙일 곳

`git show 3f6e7e6`에서 지운 줄을 그대로 볼 수 있다.

1. `eolla/ContentView.swift`의 `PetHomePage`에 `events`를 더한다: `enum PetHomePage { case settings, collection, shop, events, pets }`
2. 위쪽 버튼 줄(`header`)의 상점 버튼 다음에 이벤트 버튼을 더한다: `headerButton("gift", "이벤트") { page = .events }`
3. 화면을 고르는 `switch page`에 한 줄을 더한다: `case .events: PetEventsView { self.page = nil }`
4. 통계:
   1. `PetEventsView`의 칸 누름에 `PetAnalytics.shared.log("event_opened", ["event": event.id, "status": "\(status)"])`가 들어 있다. 파일을 되살리면 함께 돌아온다.
   2. `docs/analytics.md`의 이벤트 표에 한 줄을 다시 넣는다: `` | `event_opened` | 이벤트 칸을 눌러 자세한 화면을 엶 | `event`(이벤트 id), `status`(live, upcoming, ended) | ``
5. `docs/accessibility.md`:
   1. "구현한 것"의 장식 항목을 되돌린다: "장식(단계 점, 진행도 별, 말풍선, 폭죽, 이벤트 화면의 트리 그림과 내리는 눈)은 숨긴다. 이벤트 안내 글은 한 덩어리로 읽고, 눈은 동작 줄이기가 켜져 있으면 멈춘다."
   2. 점검 순서의 위쪽 버튼 목록에 "이벤트"를 다시 넣는다.
6. 함께 고칠 주석: `ContentView.swift`의 화면 틀 주석과 `eollaApp.swift`의 "펼친 화면(상점 등)도 닫는다" 주석에 이벤트를 다시 적는다. 창을 닫으면 펼친 화면을 닫는 동작은 이미 있어서 이벤트 화면에도 그대로 적용된다.
7. `docs/architecture.md`의 파일 표에 `PetEventsView.swift`와 `christmas-tree.py` 줄을 다시 넣는다(0796b75의 표에 있다).

## 5. 번역

지운 문구(한국어 키와 영어):

1. "이벤트" (Events)
2. "크리스마스 이벤트" (Christmas Event)
3. "메리 크리스마스" (Merry Christmas)
4. "겨울 이벤트" (Winter Event)
5. "펫과 함께 보낼 겨울 이벤트를 준비하고 있어요." (A winter event to enjoy with your pet is on its way.)
6. "아직 열린 이벤트가 없어요." (No events yet.)
7. "진행 중" (Live), "예정" (Upcoming), "종료됨" (Ended)
8. "내일 시작" (Starts tomorrow), "%lld일 뒤 시작" (Starts in %lld days)
9. "오늘 종료" (Ends today), "%lld일 남음" (%lld days left)
10. "자세히 보기" (View details)

영어, 일본어, 중국어(간체) 번역은 0796b75의 `eolla/Localizable.xcstrings`에 그대로 있다. `git show 0796b75:eolla/Localizable.xcstrings`로 열어 위 키의 항목을 지금 파일의 정렬된 자리에 옮겨 넣는다. Xcode로 한 번 빌드하면 새로 쓰는 문구가 추출되므로, 옮긴 뒤 빠진 문구가 없는지 확인한다.

## 6. 되살리기 전에 정할 것

1. 이벤트 내용: 안내만 보여 주는 틀로는 다시 열지 않는다. 다음 중 무엇을 줄지 정한다.
   1. 보상(꾸미기, 염색 등, [roadmap.md](roadmap.md)의 꾸미기와 함께)
   2. 기간 한정 품종이나 털색
   3. 계절 음식과 먹이 주기 연결([feature-feeding.md](feature-feeding.md))
2. 기간과 연도: `christmas_2026`의 날짜(2026년 12월 1일부터 25일)가 코드에 박혀 있다. 해마다 하려면 연도를 계산하거나 이벤트 목록을 새로 적는다.
3. 기간이 지나면 저절로 숨길지: 지금 코드는 끝난 이벤트를 "종료됨" 묶음에 흐리게 남긴다. 이벤트가 하나도 진행 중이 아닐 때 위쪽 버튼을 숨길지도 정한다.
4. 심사 메모: 이벤트에 보상이나 기간 한정 콘텐츠가 있으면 [app-review.md](app-review.md)의 심사 메모에 무엇이 언제 열리는지 적는다. 날짜에 따라 열리는 화면은 심사 중에 보이지 않을 수 있어 숨은 기능으로 보이지 않게 설명한다.
