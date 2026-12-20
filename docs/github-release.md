# GitHub 릴리스

`main`에 올라간 버전을 이 저장소의 GitHub Release로 남기는 순서. 사용자가 "릴리스 해줘", "main 릴리스", "깃허브 릴리스 만들어줘"처럼 요청할 때만 한다. 머지나 출시를 했다고 저절로 만들지 않는다.

> 마지막 갱신: 2026-12-21, `v1.2.0`을 심사 중에 사용자 요청으로 Latest로 내고 기록했다. 그 전: 2026-12-04, `v1.1.1`을 내고 빠져 있던 `v1.1.0` 기록을 채웠다(EOLLA-277). 그 전: 2026-11-27, 버전을 1.x.x 세 자리로 쓰는 버전 규칙 절을 더하고 예시 태그를 `v1.1.0`으로 바꿨다(EOLLA-182). 그 전: 2026-11-24, `v1.0`을 다시 내고 사용자 요청으로 심사 대기 중에 Latest로 올렸다(기록 표, 원칙 3번). 그 전: 같은 날 심사를 통과하기 전에 낸 `v1.0`을 철회하고 "심사를 통과한 버전만 낸다"는 원칙(3번)과 확인 순서(2번)를 더했다. 그 전: 같은 날 처음 작성하고 첫 릴리스 `v1.0`을 이 순서로 만들었다.

## 원칙

1. 요청이 곧 승인이다. "릴리스 해줘"라고 하면 태그와 릴리스를 만드는 데까지 묻지 않고 한다. 고치거나 지우는 일은 다시 묻는다.
2. 대상은 늘 `origin/main`의 최신 커밋이다. `develop`이나 `stage`에만 있는 변경은 노트에 넣지 않는다.
3. App Store 심사를 통과한 버전만 낸다. 심사 대기, 심사 중, 반려 상태면 요청을 받아도 만들지 않고 사용자에게 알린다. 반려되면 고친 커밋이 `main`에 들어가 태그가 가리킬 커밋이 바뀌기 때문이다. 미리 내 달라고 하면 Pre-release로 내고, 사용자가 통과한 셈 치고 정식으로 내라고 하면 Latest로 낸다(2026-11-24 `v1.0`).
4. 앱은 App Store로만 배포하므로 첨부 파일(dmg, zip)은 올리지 않는다.
5. 노트는 README와 같이 영어로 쓴다. PR 목록은 GitHub가 만든 한국어 제목을 그대로 쓴다.
6. 노트에도 AGENTS.md의 작성 규칙을 지킨다. 가운데점, 긴 대시, 화살표를 쓰지 않는다. "Generated with ..." 같은 AI 표기는 넣지 않는다.
7. Windows판은 이 순서를 쓰지 않는다. `eolla-windows`에 `v` 태그를 올리면 GitHub Actions가 `eolla-downloads` Release에 exe를 올린다([feature-windows.md](feature-windows.md)의 배포). 사용자가 함께 해 달라고 할 때만 한다.

## 버전 규칙

업데이트마다 버전을 어떻게 올릴지 매번 고민하지 않고, 사용자와 팀이 번호만 보고 업데이트 크기를 알 수 있게 정한 기준이다(팀 결정, 2026-11-27, EOLLA-182). 버전(`MARKETING_VERSION`)은 `1.1.0`처럼 세 자리로 쓴다. 1.1부터 이 규칙을 따르고, 이미 낸 `1.0`과 `v1.0` 태그는 그대로 둔다.

1. 큰 자리(`1.x.x`에서 `2.0.0`)
   1. 디자인 전면 변경(펫 그림체, 서비스 화면)
   2. 핵심 경험 추가나 변경(키우는 방식, 다 자란 뒤의 경험 등)
   3. 이전 버전과 호환되지 않는 변경(예전 버전 앱이 새 기록을 읽지 못하는 저장 형식 변경)
   4. 규모 판단이 애매하면 팀이 함께 정한다
2. 중간 자리(`1.1.x`에서 `1.2.0`)
   1. 새 기능 추가
   2. 새 콘텐츠 추가(펫, 장식품 등)
   3. 계절과 기념일 이벤트
   4. 펫 추가는 큰 자리까지 모아 두지 않고 중간 자리로 바로 낸다
3. 작은 자리(`1.2.0`에서 `1.2.1`)
   1. 버그 수정
   2. 성능 개선
   3. 문구 수정
   4. 이미 낸 버전의 급한 수정
4. 함께 지킬 것
   1. 앞자리를 올리면 뒷자리는 0으로 돌아간다.
   2. 빌드 번호는 버전과 상관없이 올릴 때마다 1씩 올린다. Xcode Cloud가 빌드마다 자동으로 올린다([architecture.md](architecture.md)의 배포).
   3. 같은 출시에 여러 종류가 섞이면 가장 큰 자리를 따른다.
   4. Windows는 베타 동안 따로 번호를 쓰고, 정식 출시 뒤에는 같은 기능이면 Mac과 같은 큰 자리와 중간 자리를 쓴다.
   5. 한 버전이 App Store 심사를 통과하면 그 버전으로는 새 빌드를 올릴 수 없다. 그래서 `main`으로 출시한 뒤에는 `stage`에 처음 올리기 전에 `develop`의 버전부터 올린다. 그 뒤로는 같은 버전으로 `develop`에서 `stage`로 몇 번이든 올려 테스트하고, 빌드 번호만 오른다. 1.1.1을 낸 뒤 버전을 올리기 전에 `stage`에 머지해 1.1.1 (48)이 거절됐다(ITMS-90062, ITMS-90186, 2026-12-04).

## 이름

| 항목 | 값 | 예 |
| --- | --- | --- |
| 태그 | `v` + `MARKETING_VERSION` | `v1.0`, `v1.1.0` |
| 제목 | `Eolla for macOS v버전` | `Eolla for macOS v1.0` |
| 표시 | Latest. TestFlight에만 있는 버전을 내 달라고 하면 Pre-release | |

같은 버전을 다시 내면(빌드 번호만 오른 출시) 태그를 덮지 말고 사용자에게 버전 규칙의 작은 자리를 올려 `v1.1.1`처럼 낼지 묻는다.

## 순서

1. 상태를 본다.

   ```bash
   git fetch --tags origin
   git log origin/main --oneline -5
   git show origin/main:eolla.xcodeproj/project.xcproj | grep MARKETING_VERSION
   gh release list --limit 5
   ```

   1. 버전의 태그가 이미 있으면 멈추고 사용자에게 알린다.
   2. 직전 릴리스가 있으면 그 태그부터 `main`까지가 이번 범위다.

2. App Store 심사를 통과했는지 본다. 번들 ID만 보낸다.

   ```bash
   curl -s "https://itunes.apple.com/lookup?bundleId=dev.hidly.eolla&country=kr"
   ```

   1. 결과가 있고 `version`이 이번 버전이면 `trackViewUrl`을 설치 안내에 넣는다.
   2. 결과가 없거나 버전이 다르면 멈추고 사용자에게 App Store Connect에서 이번 버전이 "판매 준비 완료"나 "개발자 출시 대기"인지 묻는다. 통과했으면 "once it's published there" 문장을 쓴다. 심사 대기, 심사 중, 반려면 만들지 않는다(원칙 3번).
   3. [app-review.md](app-review.md)의 남은 일에 반려 대응이 남아 있는지도 같이 본다.

3. GitHub가 만드는 PR 목록을 받는다. 직전 태그가 있으면 `previous_tag_name`을 붙인다.

   ```bash
   gh api repos/hiddenlightyouth/eolla/releases/generate-notes \
     -f tag_name=v1.1.0 -f target_commitish=main -f previous_tag_name=v1.0 --jq .body
   ```

4. 아래 틀로 노트를 쓴다. 기능 줄은 범위 안 PR과 [architecture.md](architecture.md)의 갱신 기록에서 사용자가 느낄 변화만 골라 넷 안팎으로 묶는다. 코드 이름, 내부 도구, 디버그 창 이야기는 빼고, 직접 확인한 것만 쓴다.

5. 금지 기호를 확인하고 릴리스를 만든다.

   ```bash
   grep -nP '[\x{00B7}\x{318D}\x{2014}\x{2013}\x{2192}\x{2794}]' notes.md
   gh release create v1.1.0 --target <main 커밋 SHA> --title "Eolla for macOS v1.1.0" --notes-file notes.md --latest
   gh release view v1.1.0 --json tagName,name,isDraft,isPrerelease,targetCommitish,url
   ```

   `--target`에는 브랜치 이름 대신 확인한 커밋 SHA를 넣는다. 만드는 사이에 `main`이 움직여도 노트와 태그가 어긋나지 않는다.

6. 최종 답변에 릴리스 주소, 태그와 커밋, 노트에서 뺀 것(아직 `develop`에만 있는 변경 등), 사용자가 확인할 것(App Store 주소 등)을 적는다. 아래 기록 표에 한 줄 더한다.

## 노트 틀

첫 릴리스가 아니면 첫 문단을 "1.1.0 builds on 1.0. This release adds:"처럼 바꾼다.

```markdown
Thank you so much for trying Eolla and for keeping a little pet on your desktop! ❤️

## The short version

(첫 문단: 이 버전이 무엇인지 한두 문장) This release adds:

- **(묶음 이름):** (사용자가 느끼는 변화 두세 문장)
- **(묶음 이름):** ...

(꺼 둔 기능이나 다음 버전 예고가 있으면 한 줄)

## Installing

- **Mac App Store users:** (App Store 주소, 또는 "you'll get this update from the Mac App Store once it's published there.") Requires macOS 15 or later.
- **Building from source:** open `eolla.xcodeproj` in Xcode 27, select the `eolla` scheme and press Cmd+R. Without your own `GoogleService-Info.plist` the app builds and sends no statistics.
- **Privacy:** no tracking and no ads. Anonymous usage statistics can be turned off in Settings, Privacy. Full policy: https://eolla.hidly.dev/privacy/

## What's Changed

<details>
<summary>See the full list of pull requests</summary>

(generate-notes의 `* ...` 줄 그대로)

</details>

(generate-notes의 New Contributors와 Full Changelog 줄 그대로)
```

PR 줄의 `@아이디` 언급 덕분에 릴리스 페이지 아래에 Contributors가 나온다. 지우지 않는다.

## 기록

| 날짜 | 태그 | 커밋 | 범위 | 메모 |
| --- | --- | --- | --- | --- |
| 2026-11-24 | `v1.0` | `e68d5e1` | PR #1부터 #35 | 첫 릴리스. App Store 조회에 아직 없어 설치 안내는 "published there" 문장. 첨부 없음. 같은 날 철회 |
| 2026-11-24 | `v1.0` 철회 | | | 1.0 (34)가 반려되어(EOLLA-38) 릴리스와 태그를 지웠다. 저장소가 비공개일 때라 밖에서 본 사람은 없다. 심사를 통과하면 그때의 `main` 커밋에 `v1.0`을 다시 만든다. 범위는 PR #1부터 그때까지 |
| 2026-11-24 | `v1.0` 다시 | `081e03b` | PR #1부터 #49 | 1.0 다시 제출본(빌드 37)이 심사 대기일 때 사용자가 요청해 Pre-release로 냈다가, 통과한 셈 치고 올리라고 해 같은 날 Latest로 바꿨다(원칙 3번). 앱 소개의 MacBook을 laptop으로, 사용 통계는 고르기 전 꺼짐으로 고쳐 적었다. 통과하면 설치 안내에 App Store 주소를 넣는다. 반려되면 다시 지운다 |
| 2026-12-02 | `v1.1.0` | `e115daa` | PR #50부터 #111 | 이 표에 빠져 있던 줄을 2026-12-04에 채웠다 |
| 2026-12-04 | `v1.1.1` | `46ab3cd` | PR #112부터 #121 | 사용자가 심사 통과를 알려 Latest로 냈다. App Store 조회는 아직 1.1.0이라 설치 안내는 "published there" 문장. EOLLA-275, FB-16, FB-21은 `develop`에만 있어 1.2.0으로 넘겼다 |
| 2026-12-21 | `v1.2.0` | `babe7d4` | PR #122부터 #213 | 심사를 제출한 뒤 Pre-release로 냈다가, 사용자가 정식으로 올리라고 해 같은 날 Latest로 바꿨다(원칙 3번). 설치 안내는 "published there" 문장. 반려되면 고친 `main` 커밋으로 태그를 다시 만들지 사용자에게 묻는다. 보물상자는 노트에 적지 않았다(App Store의 새로운 기능에도 없음) |
