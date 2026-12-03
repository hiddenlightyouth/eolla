# Windows판 기획

> 2026-11-16, 사용자와 나눈 대화를 정리했다. 기술 구성은 에이전트 제안이고, 결정한 것 절만 사용자가 정했다.
> 2026-11-27, 장소 기억하기(익숙한 곳, 낯가림, 저장된 위치 목록, Nominatim 동네 이름, `places.json`)를 macOS와 같이 지웠다(EOLLA-185). Windows판은 켤 때 남은 `places.json`을 지운다. 날씨 반응과 위치는 그대로다.
> 2026-11-19, 첫 Windows판 코드를 별도 저장소 `eolla-windows`(로컬 `../eolla-windows`)에 만들었다. GitHub Actions의 Windows 러너에서 빌드하고 켜서 화면을 찍는 것까지 확인했고, 실제 PC에서 손으로 조작해 보지는 않았다(아래 구현 상태와 "Windows에 아직 반영되지 않은 변경" 표).

> 2026-12-01, macOS에 먼저 들어간 재설정(EOLLA-235), 판타지 털색 없앰(EOLLA-236), 쓰다듬다 들기(EOLLA-237), 짧은 동작 프레임(EOLLA-238), 상태 한 줄과 내 펫 자리와 용어(EOLLA-239), 이름 바깥 클릭 저장과 12자와 트레이 먹이 줄(EOLLA-240), 피드백 보내기(EOLLA-242)를 Windows에 옮기고 아래 미반영 표에서 지웠다. 11월 25일 이전 줄(튜토리얼, 압축 모델, 잠 모델, 도감, 카드 둘째 줄, 민수님 펫 디자인)은 2026-11-27 따라잡기(EOLLA-164, EOLLA-166)에서 이미 옮겨 함께 지웠다. 남은 것은 걸을 때 멈칫 측정(EOLLA-206)과 실제 PC 손 확인이다. 피드백을 받는 서버는 번체(`zh-Hant`)도 받는다(EOLLA-241).

> 2026-11-27, 자거나 조는 펫을 쓰다듬는 동안 바탕화면 하트는 초당 최대 60장, 절전 모드에서는 최대 30장으로 그린다.

## 한 줄 요약

Windows판은 C# (.NET) 네이티브 앱으로 따로 만들고, 펫 모델과 종족 데이터(JSON)는 macOS판과 함께 쓴다. Microsoft Store 없이 eolla-intro 사이트에서 exe로 배포한다. 파일은 공개 저장소 hiddenlightyouth/eolla-downloads의 GitHub Release에 두고, 사이트의 `/download/windows/`가 그쪽으로 연결한다(2026-11-20). 첫 Windows판에는 스토어를 두지 않고, 나중에 Windows 전용 스토어를 사이트에 만든다.

## 구현 상태 (2026-11-19)

코드 구조와 파일별 역할은 `../eolla-windows/docs/architecture.md`에 있다. 이 문서는 macOS와의 대응과 남은 일을 적는다.

| 기능 | Windows 구현 | 상태 |
| --- | --- | --- |
| 리소스(종족, 모델, 색, 음식 JSON, Pretendard) | `eolla-windows/Resources`. 이 저장소의 `eolla/Resources`를 `scripts/sync-resources.sh`(또는 `.ps1`)로 복사한다 | 만듦 |
| 펫 그리기 | Direct3D 11(Vortice). macOS `PetSceneController`의 노드 구조, 부위와 피벗, 색 공식(`PetTint`), 조명, 카메라 구도를 숫자 그대로 옮겼다 | 만듦, Windows 러너와 Mac 확인용 CPU 렌더러에서 그림 확인 |
| 움직임 | 숨쉬기, 깜빡임, 스스로 고르는 시선, 돌아서기와 거울상, 걷기(실제 속도에 맞춘 걸음 박자, 반대쪽 출발 때 먼저 돌아서기, 앞 기울기), 달리기, 매달리기, 헤엄, 잠, 졸음, 자다 깨면 기지개, 쓰다듬기, 하품과 혀, 추위 떨림, 품종 버릇, 꼬리 떨어지기, 알의 금과 움찔과 흔들림, 부화, 등장, 펫 바꾸기, 단계 오를 때 반짝임. 관리 창 무대는 보이지 않거나 다른 앱을 쓰는 동안 장면 갱신을 통째로 건너뛰어, macOS에서 고친 멈춘 무대의 앞 모델 겹침(EOLLA-30)이 생기지 않는다 | 만듦 |
| 바탕화면 펫 창 | 레이어드 창 + `UpdateLayeredWindow`, 픽셀 알파로 클릭 통과, 끌기, 클릭 인사, 오른쪽 클릭 메뉴, 머리 위 말풍선 | 만듦, 투명하게 뜨는 것은 Windows 러너에서 확인, 마우스 조작은 확인 필요 |
| 돌아다니기 | macOS `DesktopPetController`의 숫자(옆 110, 위아래 55, 초당 45와 110과 28)를 화면 픽셀로 옮김 | 만듦 |
| 성장과 저장 | `%LOCALAPPDATA%\Eolla\habitat.json`. macOS `SavedHabitat`과 바이트까지 같은 JSON(Swift `JSONEncoder`로 만든 기록으로 테스트) | 만듦 |
| 반응 | 유휴 시간(`GetLastInputInfo`), 배터리(`GetSystemPowerStatus`), 발열 대신 CPU 사용률, 화면 잠금, 화면 꺼짐(macOS `screensDidSleep` 대신 `GUID_CONSOLE_DISPLAY_STATE`, 2026-11-24), 시스템 잠자기 | 만듦 |
| 날씨 반응 | 비, 눈, 추위, 더위와 비와 눈 효과. WeatherKit 대신 MET Norway, 위치는 `Windows.Devices.Geolocation` | 만듦(2026-11-21), 실제 PC 확인 필요 |
| 함께 일하기 | 키 누른 횟수(Raw Input)와 블록 노트북. 따라 치기, 빨리 치기, 생각, 기지개, 쉬기 | 만듦(2026-11-21), 실제 PC 확인 필요 |
| 그리기 쉬기와 전원 | 잠금, 화면 꺼짐, 깊은 잠에서 그리기 멈춤(비나 눈이 내리면 깊은 잠에도 그린다), 배터리와 절전 모드(또는 발열)에서 덜 그리기. 그리기 박자는 고해상도 대기 타이머로 맞춘다(기본 해상도의 `Thread.Sleep`은 30장을 21장쯤으로 떨어뜨렸다, EOLLA-25) | 만듦(2026-11-21), 고침(2026-11-24) |
| 먹이와 돌봄 게이지 | 오른쪽 클릭, 트레이, 홈에서 먹이. 배부름 거절, 좋아하는 음식, 열 칸 게이지, 시무룩한 눈물, 먹이와 물 생각 풍선 | 만듦 |
| 트레이 | 메뉴 막대 대신 알림 영역 아이콘과 메뉴. macOS의 알 그림 네 가지와 흔들림, 숨김과 등장, 반김 동작을 프레임별 아이콘으로 표시한다 | 만듦 |
| 관리 창 | WinUI 3. 첫 만남, 홈, 내 펫, 도감, 새 알 확률, 설정 | 만듦, 페이지마다 그려지는 것은 Windows 러너에서 확인, 조작은 확인 필요 |
| 화면 언어 | 한국어, 영어, 일본어, 중국어 간체, 중국어 번체(시스템 따르기 포함). 일본어와 간체는 macOS 번역을 따른다. 번체는 Windows에만 있다(아래 Windows에만 있는 것) | 만듦 |
| 피드백 보내기 | macOS와 같은 화면, 같은 API(`platform: "windows"`, `channel: "direct"`), 같은 보낼 줄 규칙(`FeedbackOutbox`). 보낼 줄은 `%LOCALAPPDATA%\Eolla\Feedback\outbox.json`. iCloud 줄은 보내지 않고 시스템 줄은 Windows 버전과 BIOS 기기 모델이다 | 만듦(2026-12-01, EOLLA-242), 실제 PC 확인 필요 |
| 디버그 창과 점검 기록 | `--debug` 또는 관리 창 Ctrl+Shift+D. `%LOCALAPPDATA%\Eolla\debug.log` | 만듦 |
| 로그인 시 자동 실행 | 레지스트리 Run 키. 첫 만남과 설정에서 고른 사람만 | 만듦 |
| 배포 | GitHub Actions에서 x64, ARM64 빌드와 Velopack 배포 파일. `v` 태그를 올리면 eolla-downloads Release에 자동으로 공개하고 사이트 버튼과 앱 업데이트가 그 파일을 쓴다. 서명 없이 낸다(결정한 것 5번) | 만듦 |

## 결정한 것 (2026-11-16)

1. 배포는 Microsoft Store가 아니라 사이트에서 받는 exe로 한다.
2. 첫 Windows판은 스토어 없이 낸다. 결제, 계정, 구매 복원은 넣지 않는다.
3. 유료 품종은 나중에 Windows에서도 판다. 이때 스토어는 Windows 전용으로 eolla-intro 사이트에 만든다.
4. Mac 앱과 웹 스토어는 연결하지 않는다. Mac 앱에는 웹 스토어 링크나 안내를 넣지 않고, Mac 구매는 지금처럼 StoreKit만 쓴다. Mac과 Windows의 구매는 서로 넘어가지 않는다.
5. 코드 서명 없이 배포한다(2026-11-19 사용자 결정). 사이트에 SmartScreen 경고 넘기는 안내도 두지 않는다(사용자 결정). 이유와 나중에 바꿀 방법은 아래 [서명](#서명).

## 기술 구성 (제안)

### 왜 따로 만드는가

펫이 이미 데이터다. `eolla/Resources`의 `pet-models.json`, `*.family.json`, `foods.json`, `food-models.json`에 칸(cell), 부위, 피벗, 슬롯이 모두 들어 있다. Windows판은 이 JSON을 그대로 읽고, 앱 껍데기와 그리기만 새로 쓴다.

검토했지만 고르지 않은 길은 다음과 같다.

1. Swift on Windows로 로직 공유: SwiftUI, SceneKit, Combine, StoreKit이 없다. `PetStore`가 `ObservableObject`와 Apple 프레임워크에 묶여 있어 실제로 공유되는 양이 적고 도구도 불편하다.
2. Godot나 Unity: 투명 창과 3D는 쉽지만 하루 종일 켜 두는 앱으로는 무겁고, 트레이 아이콘과 결제 연동이 번거롭다.
3. Electron이나 Tauri: 상시 실행 앱에 비해 메모리를 많이 쓴다.

### 구성

1. 앱 껍데기: .NET 11과 WinUI 3(Windows App SDK 2.7). 관리 창, 설정, 도감을 맡는다. 처음에는 .NET 9로 정했지만 2026-11-10에 지원이 끝나, 사용자가 최신 기술로 하라고 해서 .NET 11로 올렸다(2026-11-19). .NET 11은 지원 종료가 .NET 10 LTS와 같은 2028-11-14다.
2. 펫 그리기: 투명한 최상위 창에 Direct3D 11로 직접 그린다(Vortice.Windows 같은 얇은 래퍼). 모델이 축에 맞춘 상자의 모음이라 작은 렌더러로 충분하다. 펫 몸 위에서만 클릭을 받고 나머지는 통과시킨다(`WS_EX_LAYERED`, `WS_EX_TRANSPARENT`를 hit test에 따라 전환). 처음에는 DirectComposition으로 투명도를 주려 했으나, 클릭 통과에 필요한 레이어드 창에 DirectComposition 내용이 보이는지 보장되지 않아 그린 그림을 읽어 `UpdateLayeredWindow`로 올리는 방식으로 바꿨다(2026-11-19, 에이전트 결정). 창이 작아 비용이 작고 읽은 픽셀을 클릭 판정에 그대로 쓴다. 관리 창 무대는 WinUI SwapChainPanel에 그린다.
3. 저장소: 별도 저장소 `eolla-windows`(로컬 `../eolla-windows`)에 둔다(사용자 결정, 2026-11-19, 처음에는 같은 저장소의 `windows/` 폴더로 정했다가 바꿨다). 리소스 JSON의 원본은 `eolla/Resources` 하나이고, `eolla-windows/Resources`는 동기화 스크립트로 만든 복사본이다. eolla를 고칠 때는 두 저장소를 같이 커밋하고 푸시한다([AGENTS.md](../AGENTS.md)).
4. 개발과 확인에는 Windows PC나 가상 머신(Mac에서는 Parallels의 ARM Windows)이 필요하다. Mac에서는 Windows판을 빌드하거나 실행할 수 없다.

### Windows에 아직 반영되지 않은 변경

macOS에 먼저 들어가고 Windows에 못 넣은 변경은 여기에 쌓는다. 비어 있어야 정상이다.

| 날짜 | 변경 | 이유 | 해야 할 일 |
| --- | --- | --- | --- |
| 2026-12-03 | 메뉴 막대의 새 버전 항목을 맨 위에서 Eolla 열기 바로 아래로 옮기고 글자를 기호와 함께 "새 버전 사용 가능"으로 바꿈(EOLLA-273) | Jira 라벨이 macOS뿐이다. App Store 업데이트 알림(EOLLA-234)도 macOS에만 있다 | 위 EOLLA-234 줄을 Windows에 옮길 때 트레이 메뉴에도 같은 자리(열기 바로 아래)와 문구로 둔다 |
| 2026-12-03 | 걷는 고양이와 강아지의 모양(EOLLA-272, FB-17): 걷기 모델에서 머리를 한 칸 들고, 아기와 꼬마 다리를 한 칸 늘리고, 꼬리를 품종마다 둥근 꼬리로 바꿨다(`pet-models.json`의 고양이와 강아지 `-walk` 45개, 나머지 모델과 id는 그대로) | Jira 라벨이 macOS뿐이고 사용자가 Windows는 나중에 하기로 했다(2026-12-03) | 리소스 동기화(`scripts/sync-resources.sh`)로 `pet-models.json` 복사본 맞추기. Windows는 모델 JSON을 그대로 그리고 배율(`PetScene.ViewScale`)도 macOS와 같은 식이라 코드는 고칠 것이 없다. 걷는 모습과 앉은 크기가 그대로인지 화면으로 보기 |
| 2026-12-03 | 일하다 들렸다 놓인 펫이 1분 동안 맥북을 안 함(EOLLA-271, FB-22): 들림(`held`)으로 맥북을 넣을 때는 1분 쉬기(`restAfterClose`)를 걸지 않는다 | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | `PetStore.World.cs`에서 들림으로 맥북을 넣는 곳의 `workRestUntil = now + TypingMeter.RestAfterClose`를 들림이 아닐 때만 걸기 |
| 2026-12-02 | 자는 펫이 그림자 위에 뜬 채 굳음(EOLLA-261): 그리기를 멈출 때 머리 이어 주기(`swapOffset`)를 정리하고, 멈춘 장면에서 모델을 다시 만들 때는 머리를 이어 주지 않는다. `resetPose`가 몸 높이를 0으로 되돌린다 | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | Windows 장면도 잠들 때 그리기를 멈추는지와 자세를 바꿀 때 머리를 이어 주는지 보고, 같으면 멈출 때 이어 주기를 정리하기. 자세 초기화가 폴짝 높이를 남기는지 보기 |
| 2026-12-02 | 잠금 화면 뒤 반기기와 화면을 켜 둔 동안 자는 펫(EOLLA-264): 화면이 켜질 때 잠겨 있으면 반기기를 잠금이 풀린 뒤로 미루고, 그리기는 화면이 꺼지거나 잠겼을 때만 멈춘다(푹 자도 화면이 켜져 있으면 숨쉬기) | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | Windows판 반기기와 그리기 멈춤 조건을 보고, 잠금 화면(세션 잠금) 뒤에서 반기면 풀린 뒤로 미루기. 자는 동안 멈춘다면 화면이 켜져 있을 때는 쉬는 박자로 그리기 |
| 2026-12-01 | 같은 종 털색끼리 구분되게 hex 조정(EOLLA-255): 치즈, 러시안블루, 페르시안, 랙돌, 누렁이, 비숑, 포메라니안 | 라벨이 macOS뿐 | 리소스 동기화로 `cat.family.json`, `dog.family.json` 복사본 맞추기 |
| 2026-12-01 | 걷기와 들림 비율, 들림이 풀리는 경로(EOLLA-212): 고양이와 강아지의 걷는 몸통을 길고 낮게(아기와 꼬마 9칸, 어른 12칸, 높이 머리의 0.65배, 꼬마만 한 칸 도톰), 들림 몸통을 걷기의 60%와 머리 폭의 0.4배로 바꿔 `pet-models.json`을 다시 만들었다. 들고 있는 동안 화면 잠금 해제나 충전 반기기(`cheer`)와 부화 끝이 기분을 기쁨으로 덮어 앉은 모습으로 끌려다니던 것을 막았다 | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | 동기화 스크립트로 `Resources/pet-models.json` 복사본 맞추기. `PetStore`의 반기기와 부화 끝에 들림 조건 더하기 |
| 2026-12-01 | 털색 동그라미 포인터 설명(EOLLA-254): 못 만난 색의 설명을 "아직 못 만난 색상"에서 "잠긴 색상"으로 바꾸고, 앱이 시작할 때 포인터 설명 지연을 0.3초로 줄였다. 도감 칸의 만난 펫 그림을 높이의 82%에서 70%로 줄였다 | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | `Strings.CoatNotFound`의 네 언어 문구를 "잠긴 색상"(Locked color, ロック中の色, 未解锁的颜色)으로 바꾸기. `HomeWindow.Pets.cs` 툴팁이 늦게 뜨는지 재 보고, 늦으면 `ToolTipService.InitialShowDelay`를 같은 0.3초로. 도감 칸 그림이 실루엣보다 너무 커 보이면 같은 비율로 줄이기 |
| 2026-12-01 | 새 알 알림(EOLLA-251): 관리 창 첫 화면의 새 알 칸을 왼쪽 아래에서 오른쪽 위 버튼 줄 아래의 유리 알약(알 그림, "새 알이 도착했어요", 알 받기)으로 옮기고 긴 설명을 뺐다. 새 알이 와 있고 자리가 있으면 메뉴 막대 알 오른쪽 위에 느낌표가 뜬다(숨긴 동안의 빈 알껍데기에는 없음) | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | `HomeWindow.Home.cs`의 새 알 칸을 오른쪽 위 알약으로 옮기고 설명 문구 빼기. 트레이 아이콘에 같은 조건(문 앞 알이 있고 자리가 있음)으로 느낌표 그리기와 툴팁에 "새 알이 도착했어요" 붙이기. 저장 형식은 그대로 |
| 2026-12-01 | 타자 칠 때 그리는 장 수(EOLLA-250): 노트북으로 타자 치는 동안 바탕화면 펫을 전원 연결 60장, 배터리 40장(120Hz가 아닌 화면은 30장), 저전력 30장으로 그린다. 전에는 쉬는 박자(30, 24, 15장)라 빨리 칠 때 몸 튀기가 끊겼다 | Windows는 이번에 고려하지 않기로 했다(사용자 결정, 2026-12-01). Jira 라벨도 macOS뿐이다 | `PetScene.Motion.cs`의 `DesiredFrameRate`에서 타자 치기와 빨리 치기를 같은 박자로 올린다. Windows 그리기 박자는 최대 60장이라 배터리 40장은 고르게 나뉘는지 보고 정한다 |
| 2026-12-01 | 함께 일하기 점검(EOLLA-249): 펫이 알이거나 부화 중, 숨긴 동안, 펫이 없을 때는 키 누른 횟수를 읽지 않고 모아 둔 기록도 버린다. 우클릭 메뉴의 약한 참조 경고는 macOS 코드에만 있는 문제다 | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | Windows판 타이핑 세기에 같은 조건(알, 부화, 숨김, 펫 없음이면 읽지 않고 기록 버림)을 넣는다. 메뉴 막대 체크 항목은 EOLLA-252에서 뺐으니 트레이에도 두지 않는다 |
| 2026-12-01 | 종 카드에서 색 넘겨 보기(EOLLA-39): 도감 칸과 내 펫 어른 카드의 털색 동그라미를 누르면 같은 종의 다른 색 펫이 보인다. 못 만난 색은 빈 테두리로 누를 수 없고, 같은 색이 여럿이면 수를 적고 다시 누를 때마다 차례로 보이며, 금빛 특별 무늬 펫이 있는 색은 금빛 고리를 두른다. 내 펫 어른은 종마다 카드 하나로 모아 누르면 보이는 펫이 나온다 | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | `HomeWindow`의 도감 칸과 내 펫 어른 묶음에 같은 부품(넘겨 보는 순서: 털색 순서와 입양 순서). 저장 형식은 그대로 |
| 2026-12-01 | 내 펫 칸 정리(EOLLA-45): 자리가 꽉 차면 새 알이 오지 않고, 기다리던 문 앞 알도 자리가 차면 지나간다(지나간 알과 지운 펫의 ID는 `removedPetIDs`). 내 펫의 새 알 카드는 자리가 있을 때만 보인다. 합쳐서 자라는 펫이 셋을 넘으면 많이 자란 셋만 남기고 나머지를 지우며, 대기 칸과 "대기 중" 카드, 피드백의 `waiting`을 없앴다 | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | `PetStore.Pets.cs`의 알 방문에 자리 조건, 펫을 데리고 나올 때와 불러올 때 꽉 차면 문 앞 알 지우기, 대기 칸 들이기(`RaisingLimit` 아래 반복)와 대기 펫을 지우기로 바꾸기. `HomeWindow.Pets.cs`의 새 알 카드는 자리가 있을 때만, 대기 카드 빼기. 피드백의 `waiting` 빼기. 저장 형식은 그대로(`waiting`은 읽기만) |
| 2026-12-01 | EOLLA-257: iCloud 합치기에서 나와 있는 자라는 펫도 많이 자란 셋을 고르는 데 같이 넣는다(새 Mac의 알이 오래 키운 펫을 밀어내 지우던 것). 장면 키에 진짜 단계를 넣지 않아 부화와 성장 때 펫 바꾸기 연출이 나오지 않는다 | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | 위 EOLLA-45 반영 때 `PetStore.Pets.cs` 합치기에서 나온 펫도 순위에 넣기. 모습 고르기(EOLLA-204)를 옮길 때 장면 키는 고른 모습만 쓰기 |
| 2026-12-01 | 어른 펫의 모습 고르기(EOLLA-204): 내 펫의 현재 펫이 어른이면 카드 안 아래쪽에 에어팟 듣기 모드 모양의 모습 고르기(고르면 바로 보임), 다른 어른 카드의 VoiceOver 이름에 "아기 모습", "꼬마 모습"(카드 그림 위 표시는 EOLLA-253에서 뺐다), 상점 알 받기 확인 창의 안내 문장 삭제, 고른 모습을 `PetRecord.look`과 `lookChangedAt`으로 저장, 모델과 무대 크기와 인사말만 보이는 단계(`shownStage`)를 따름, 모습이 바뀌면 펫 바꾸기 연출. 같은 날 디버그 펫 지우기가 지운 ID를 `removedPetIDs`에 남김 | Jira 라벨이 macOS뿐이다(AGENTS.md 7번) | Core `PetRecord`에 `look`, `lookChangedAt`(JSON 이름 같게, 비우면 쓰지 않음)과 `ShownStage`를 더하고 모델 이름, 크기, 인사말을 그 값으로. `HomeWindow.Pets`의 현재 펫 카드에 모습 고르기, 카드 접근성 이름의 모습. 상점 확인 창 문장 삭제. 디버그 펫 지우기도 `RemovedPetIDs`에 남긴다 |
| 2026-12-01 | App Store 새 버전 알림(EOLLA-234): 시스템 알림, 같은 버전은 7일에 한 번, 설정 "업데이트 알림" 토글, 위쪽 버튼 글자 "업데이트 준비됨"과 금빛 빛줄기가 도는 테두리 | Jira 이슈 라벨이 macOS뿐이다(Windows 제외, 사용자 결정) | Windows판 업데이트 방식(exe 배포)에 맞춰 같은 7일 간격 알림과 반짝이는 버튼을 둘지 정한다 |
| 2026-11-30 | 걸을 때 멈칫(EOLLA-206): macOS는 창을 정수 pt로 옮기고 남는 소수 자리만큼 장면 안에서 펫을 옮겨 그린다(`DesktopPetController.walkNudge`) | Jira 이슈 라벨이 macOS뿐이다 | Windows에서 걷는 동안 창 위치가 정수 픽셀이나 DIP로 맞춰져 같은 멈칫이 생기는지 측정하고, 생기면 같은 방식으로 남는 자리를 장면에서 옮긴다 |
| 2026-11-19 | Windows판의 손 조작 확인 | Mac에서는 Windows 앱을 실행할 수 없다. 공통 로직 테스트(Mac과 Windows에서 통과), GitHub Actions Windows 빌드(x64, ARM64), Windows 러너에서 앱을 켜 바탕화면 펫과 관리 창 페이지마다 화면을 찍는 확인까지만 했다. 마우스 조작은 확인하지 못했다 | Windows PC에서 클릭 통과, 끌기, 클릭 인사, 쓰다듬기, 오른쪽 클릭과 트레이 메뉴, 먹이, 여러 모니터와 배율, 로그인 시 자동 실행, Velopack 설치와 업데이트를 확인한다. 2026-12-01에 옮긴 것도 같이 본다: 재설정 확인 창과 다시 켠 뒤 빈 도감(EOLLA-235), 판타지 색 펫의 털색 옮기기(EOLLA-236), 쓰다듬다 들기(EOLLA-237), 전원 상태별 짧은 동작 프레임(EOLLA-238), 홈 상태 한 줄과 내 펫 자리(EOLLA-239), 이름 IME 입력과 바깥 클릭 저장과 트레이 먹이 줄(EOLLA-240), 피드백 화면과 실제 전송과 다시 켠 뒤 다시 보내기(EOLLA-242), 크기 초기화 슬라이더(EOLLA-243) |

### macOS 기능을 Windows에서 바꾼 방식

| macOS (지금) | Windows |
| --- | --- |
| `NSPanel` 바탕화면 펫 | 테두리 없는 최상위 도구 창(`WS_EX_TOOLWINDOW`, `WS_EX_TOPMOST`), 레이어드 창과 `UpdateLayeredWindow`로 투명 |
| 메뉴 막대 아이콘과 창 | 알림 영역(트레이) 아이콘과 그 옆에 뜨는 작은 창. 트레이 아이콘은 사용자 정의 뷰를 못 그려서 아이콘을 바꾸는 방식만 된다 |
| 입력 감지 | `GetLastInputInfo`(유휴 시간) |
| `CGEventSource` 키 누른 누적 횟수(함께 일하기) | 저수준 키보드 훅 대신 Raw Input(`RegisterRawInputDevices`, `RIDEV_INPUTSINK`)으로 숨은 창이 키보드 입력을 받아 누른 횟수만 센다. 길게 눌러 반복되는 입력은 한 번으로 센다(누르고 있는 키만 잠깐 구분). 훅은 모든 입력을 늦출 수 있고 보안 프로그램이 키로거로 오인하기 쉬워 쓰지 않았다. 설정에서 끄면 등록을 푼다 |
| `ProcessInfo.isLowPowerModeEnabled` | `SYSTEM_POWER_STATUS.SystemStatusFlag`(Windows 절전 모드). 발열은 CPU 사용률로 대신한 값(`IsHot`)을 같이 본다 |
| `IOKit` 배터리 | `GetSystemPowerStatus` |
| `thermalState` 발열 | 직접 대응하는 API가 없어 CPU 사용률(PDH)로 대신한다 |
| `CLLocationManager`(대략적인 위치) | `Windows.Devices.Geolocation.Geolocator`(`DesiredAccuracyInMeters` 3000). 권한은 Windows 설정의 개인 정보 및 보안, 위치에서 정한다. 거절이면 설정의 "위치 설정 열기"가 `ms-settings:privacy-location`을 열고, 관리 창으로 돌아오면 다시 묻는다 |
| WeatherKit | MET Norway Locationforecast 2.0(`api.met.no`, 2026-11-21). WeatherKit REST는 서명 키를 앱에 넣을 수 없어 서버가 필요하다. Open-Meteo는 무료 사용이 비상업 용도로 묶여 있어(Eolla는 유료 품종을 판다) 고르지 않았다. MET Norway는 키 없이 상업 이용이 되고 CC BY 4.0이라 설정에 "날씨 데이터: MET Norway"와 이용 조건 링크를 보인다(Apple 날씨 표시 자리). 날씨 기호 이름(`lightrainshowers_day`, `heavysnow` 등)을 macOS와 같은 낱말 규칙으로 나눈다. 좌표는 소수 둘째 자리로 줄여 보내고, 앱을 알리는 User-Agent만 붙인다 |
| iCloud 보관 | 없음. `%LOCALAPPDATA%\Eolla\habitat.json`에 로컬로만 저장한다. 저장 JSON 형식은 macOS와 바이트까지 같게 맞춰 나중에 동기화할 여지를 남긴다. macOS에서 온 `cloudSync` 같은 값은 지우지 않고 그대로 다시 쓴다 |
| `SMAppService` 로그인 항목 | 레지스트리 `Run` 키 (MSIX를 쓰지 않으므로) |
| 관리 창 화면(SwiftUI, Liquid Glass) | WinUI 3로 같은 배치와 숫자(여백, 글자 크기, 버튼 높이, 색)를 옮겼다. Windows에는 유리 효과가 없어 macOS 15의 모습(흰색 옅은 바탕과 테두리 캡슐)을 쓴다(사용자 결정, 2026-11-20). SF Symbols 대신 비슷한 모양의 선 그림을 쓰고, 한국어 Pretendard는 굵기마다 그 굵기의 파일을 쓴다. macOS는 한국어 밖에서 시스템 글꼴(SF, 히라기노, 핑팡)을 쓰지만 Windows 기본 글꼴(Segoe, Yu Gothic, YaHei)은 결이 달라, 영어는 Pretendard, 일본어는 Pretendard JP, 중국어는 Noto Sans SC와 TC를 앱에 담았다(사용자 요청, 2026-11-21). 오른쪽 위에 Windows 창 단추가 있어 홈의 버튼 줄은 macOS보다 24 아래(위에서 44)에 놓는다 창 뒤 데스크톱을 흐리게 비치는 바탕(HabitatBackdrop)은 macOS의 투명도 줄이기 모습처럼 불투명한 흑연색이다. Windows 홈 무대는 모델을 바꿀 때 부화와 펫 교체 연출이 시작되기 전의 몸 크기를 기억한다. 창 크기가 바뀌어도 이 크기를 기준으로 카메라 구도를 계산한다. |
| 홈페이지 공유 | 홈에서 Windows 기본 공유 창을 열어 화면 언어에 맞는 홈페이지 주소를 넘긴다 |
| 알림 | 실행 중인 트레이 아이콘에서 Windows 알림을 보낸다. 알림을 누르면 관리 창을 연다. macOS와 같은 설정 키와 돌봄 간격을 쓴다 |
| Xcode Cloud와 App Store 배포 | Velopack으로 `Setup.exe`와 자동 업데이트 파일을 만든다(Sparkle과 같은 역할). GitHub Actions가 만들어 `v` 태그 때 eolla-downloads Release에 올리고, 사이트의 `/download/windows/`가 그 파일로 연결한다. 패키지 id는 `dev.hidly.eolla`라 설치 폴더(`%LOCALAPPDATA%\dev.hidly.eolla`)가 펫 기록 폴더(`%LOCALAPPDATA%\Eolla`)와 겹치지 않는다. 앱을 지워도 펫 기록은 남는다 |
| `NSWorkspace` 동작 줄이기 | Windows 설정의 애니메이션 효과(`SPI_GETCLIENTAREAANIMATION`)가 꺼져 있으면 줄인다. 다만 일반 PC의 로컬 세션에서만 따른다. 원격 데스크톱과 Windows Server는 성능 때문에 이 값이 기본으로 꺼져 있어, 따르면 펫이 전혀 움직이지 않았다(2026-11-19, EC2 점검) |
| `NSWorkspace` 잠자기와 깨어남, 화면 잠금 | `WM_POWERBROADCAST`, `WM_WTSSESSION_CHANGE`(숨은 창이 받는다) |
| 화면 공유에서 숨기기(`sharingType`) | `SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE)`(Windows 10 2004 이상) |
| Firebase 사용 통계 | Windows 설치판은 소개 사이트 Worker를 통해 GA4 웹 스트림에 사용 시간을 비롯한 이벤트를 보낸다. 설정의 개인정보에서 끌 수 있다. macOS는 Firebase SDK를 쓴다 |
| 상점(StoreKit) | 없음(결정한 것 2번). 무료 알에서 3%로 나오는 유료 품종은 macOS와 같이 나온다 |
| 노트북 화면 빛(`PetLaptop`의 방향광, 펫만 비춤) | 없음. Windows 렌더러는 macOS와 같은 고정 조명 셋만 쓴다. 대신 화면 면을 조명 없이 밝은 색으로 그려 켜진 화면으로 보이게 했다 |

macOS에서 끌 때 펫 화면을 두 번째 창으로 옮기는 처리(EOLLA-162, 창 정렬 앱이 펫을 창으로 보던 문제)는 Windows에 넣지 않는다. Windows판은 `SetCapture`와 `SetWindowPos`로 직접 옮겨 Aero Snap과 FancyZones가 보는 시스템 이동 루프를 타지 않기 때문이다.

### 서명

서명 없이 낸다(2026-11-19 사용자 결정, 결정한 것 5번).

1. 서명이 없으면 처음 설치할 때 SmartScreen이 "Windows의 PC 보호"로 한 번 막는다. 사용자가 "추가 정보"와 "실행"을 눌러야 설치된다. 브라우저가 "자주 받지 않는 파일"이라고 한 번 더 물을 수도 있다.
2. 업데이트 때는 경고가 없다. Velopack이 앱 안에서 직접 내려받아 브라우저가 붙이는 인터넷 표시(Mark of the Web)가 없기 때문이다.
3. 서명하지 않는 이유(2026-11-19 확인):
   1. Azure Artifact Signing은 한국이면 회사만 가입할 수 있고, 개인 개발자는 미국과 캐나다 거주자만 된다. 사업자등록 없이 개인으로 진행하므로 쓸 수 없다.
   2. 개인이 살 수 있는 인증서(Certum, SSL.com 등)는 해마다 10만 원대 이상이 든다. 2023년 6월부터 키를 토큰이나 업체 클라우드에만 둘 수 있어 CI에서 쓰려면 클라우드 서명 요금이 더 붙는다. 2026년 3월부터 인증서 유효 기간은 최대 약 15개월이다.
   3. 서명해도 내려받은 사람이 쌓여 평판이 생기기 전까지는 경고가 뜰 수 있다.
4. 나중에 바꿀 방법:
   1. 사업자등록을 하면 Azure Artifact Signing(회사)을 쓴다. 가장 싸고 GitHub Actions와 Velopack이 바로 지원한다.
   2. Microsoft Store는 개인 등록이 무료이고, 스토어에 올린 MSIX는 Microsoft가 무료로 서명한다. 다만 MSIX 패키지로 바꾸고 업데이트를 스토어에 맡겨야 한다(결정한 것 1번과 다르므로 사용자가 정한다).
   3. 인증서를 사면 CI의 서명 단계를 그 업체 방식(클라우드 서명)으로 바꾼다. 지금 CI에 있는 pfx 비밀 값 방식(`WINDOWS_PFX_BASE64`)은 새로 사는 인증서와 맞지 않는다.

### 움직임 로직의 차이

`PetScene.swift`의 `tick`에 있는 돌기, 걸음, 시선, 꼬리 넘기기, 그림자 같은 매 프레임 계산은 C#으로 옮겨 써야 한다. 두 판이 어긋나지 않도록 다음을 지킨다.

1. 옮기기 전에 동작 규칙을 `docs/pet-development.md`에 숫자 단위로 정리한다.
2. 앞으로 새 동작은 가능하면 코드보다 종족 JSON 데이터로 표현한다.

### 구현 순서

위험이 큰 것부터 한다. 2026-11-19에 6번의 배포 설정까지 코드를 만들었고, 2026-11-20에 사이트 다운로드 버튼과 자동 공개를 붙였다(실기 확인은 남음. 서명은 하지 않기로 했다).

1. JSON 모델 렌더링과 투명 클릭 통과 창
2. 성장 시간과 로컬 저장
3. 트레이 아이콘
4. 관리 창
5. 컴퓨터 상태 반응
6. 서명과 Velopack 배포, 사이트 다운로드 버튼 활성화

## 나중에 만들 Windows 스토어

### 위치: eolla-intro 사이트

eolla-intro는 이미 Cloudflare Workers의 정적 자산으로 배포되고, `wrangler.jsonc`의 Worker 스크립트(`main`, `worker/downloads.js`)가 Windows 다운로드(`/download/windows/`)와 사용 통계 중계(`/collect`)를 처리한다. 같은 Worker에 `/api/*`를 더하면 코드가 처리하고 나머지는 지금처럼 정적 페이지로 나간다. 구매 목록은 Cloudflare D1에 둔다. 별도 서버를 띄우지 않는다. 사이트의 three.js 펫 그리기(`src/pet/scene.ts`)로 품종 미리 보기도 바로 만들 수 있다.

API 코드는 사이트 안의 `worker/` 같은 폴더로 나눈다. 따로 저장소를 두는 방법도 있지만 혼자 개발하는 지금 규모에서는 나누지 않는다.

### 구조

1. `/store/`: 품종 목록과 미리 보기. 결제 서비스의 결제 창을 띄운다.
2. `/api/webhook`: 결제가 끝나면 결제 서비스가 호출한다. 서명을 검증하고 D1에 구매를 기록한다. 같은 요청이 두 번 와도 문제없게 만든다(결제 서비스가 재시도한다).
3. `/api/login`: 이메일로 인증 코드를 보낸다(Resend 같은 발송 서비스).
4. `/api/entitlements`: Windows 앱이 호출한다. 구매 목록에 Ed25519로 서명해 돌려준다. 앱에는 공개키만 넣어서 인터넷이 없어도 목록을 믿는다.
5. Windows 앱의 상점 버튼은 `/store/`를 브라우저로 열고, 돌아오면 구매 목록을 다시 받는다. 구매 복원은 같은 이메일로 다시 로그인하는 것이다.
6. exe는 고쳐서 잠금을 풀 수 있다. 품종 가격에 비해 복제 방지에 더 들이지 않는다.

### 결제 서비스와 가격 문제

해외 결제와 세금을 대신 처리하는 판매 대행 서비스(Paddle, Lemon Squeezy)는 수수료가 대략 5%에 건당 약 50센트다. 지금 품종 가격(990원, 1,500원, `docs/app-store-connect-iap.md`)으로 하나씩 팔면 수수료가 대부분을 가져간다. 그래서 다음 중 하나를 고른다.

1. 묶음이나 패스 판매: "고양이 품종 전부" 같은 묶음을 3,900원에서 9,900원 사이로 판다. 수수료 비중이 10%에서 20% 수준이 된다. 개인으로 전 세계에 판다면 이쪽을 권한다.
2. 국내 결제 대행사(토스페이먼츠, 포트원): 고정 수수료가 없어 소액에 유리하지만 사업자등록과 통신판매업 신고가 필요하고, 해외 결제와 세금은 따로 처리해야 한다.

스토어를 열 때 사이트의 개인정보 처리방침(이메일 수집)과 이용약관(환불 규정)도 고친다. 사이트는 영어, 한국어, 일본어, 중국어 간체 네 언어라(2026-11-18) 결제 페이지도 같은 언어로 낼지 정한다.

## Windows에만 있는 것

macOS에 아직 없는 것. macOS에 넣을지는 사용자가 정한다.

1. 중국어 번체 화면(2026-11-19, 사용자 점검 목록). macOS `Localizable.xcstrings`는 사용자가 따로 작업 중이라 건드리지 않았다. macOS에 넣으려면 카탈로그에 zh-Hant를 더하고, 콘텐츠 JSON 이름에도 zh-Hant를 더한다(지금 Windows는 번체 이름이 없으면 간체 이름을 쓴다).
2. 출시판에서도 열리는 디버그 창(`--debug`). macOS 디버그 창은 개발 빌드에만 있다(App Store 심사 지침 2.3.1). Windows는 스토어 심사가 없고, Mac에서 Windows를 실행할 수 없어 실제 PC 점검에 필요해 출시판에도 둔다. 실행 인자나 단축키를 알아야만 열린다.

## Mac 앱과의 관계 (조사한 내용)

Mac과 Windows 구매를 잇지 않기로 했지만, 나중에 다시 볼 때를 위해 조사한 내용을 남긴다. 2026-11-16 웹 검색 기준이며, 실제로 하기 전에 App Review Guidelines 원문을 다시 확인한다.

1. 계정 연결(가이드라인 3.1.3(b), 여러 플랫폼 서비스): 웹이나 다른 플랫폼에서 산 콘텐츠를 계정 로그인으로 Mac 앱에서 쓰게 할 수 있다. 같은 상품을 Mac 앱에서도 앱 내 구입으로 팔아야 하고, 앱 안에서 웹 구매를 안내하면 안 된다. 심사 담당자에 따라 해석이 갈린 사례가 있다. 소셜 로그인을 넣으면 Sign in with Apple도 넣어야 한다.
2. 외부 결제 링크: 2025년 5월 법원 명령 이후 미국 App Store에서는 앱 안에 외부 결제 버튼과 링크를 넣을 수 있다. 다른 나라에서는 별도 허가가 없으면 여전히 금지다.
3. 직접 만든 코드로 Mac 앱에서 품종 열기: 가이드라인 3.1.1이 라이선스 키나 코드 같은 자체 수단으로 기능을 여는 것을 금지한다. 하지 않는다.
4. Apple 오퍼 코드: 비소모성 상품에도 쓸 수 있고 macOS 15부터 지원한다. 무료 배포용(이벤트, 선물, 리뷰어)이며 돈을 받고 파는 용도가 아니다. 비소모성 무료 코드가 "이 프로모션은 사용할 수 없습니다"로 실패한다는 개발자 보고가 있어 쓰기 전에 TestFlight에서 시험한다. IAP 프로모션 코드는 2026-03-26부터 새로 만들 수 없다.

## 정해야 할 것

1. 첫 Windows판에서 유료 품종을 어떻게 보일지. 지금은 macOS 1.0처럼 상점 없이, 도감에서 못 만난 종과 같은 그림자로 보인다(2026-11-19 에이전트 선택, 바꿀 수 있음)
2. 스토어를 만들 때 가격 방식(묶음이나 패스, 또는 사업자등록 후 국내 결제 대행사)
3. 스토어를 만들 때 결제 서비스(Paddle 또는 Lemon Squeezy). 개인 판매자 가입 조건과 한국 정산 지원을 확인한다
4. 로그인 방식(이메일 인증만, 또는 소셜 로그인 추가)
