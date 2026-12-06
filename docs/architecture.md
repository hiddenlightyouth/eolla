# 아키텍처

코드의 현재 상태를 기록한 문서다. 기능을 추가하거나 동작을 바꾸면 같은 작업 안에서 이 문서도 갱신한다 ([문서 갱신 규칙](development-guide.md#문서-갱신-규칙)).

> 마지막 갱신 2026-12-06. 펫 우클릭 메뉴에 "아이템" 하위 메뉴를 더해 가진 음식 아이템을 이름과 남은 개수로 보이고 바로 먹인다(EOLLA-292, `PetContextMenu`, `PetStore.menuFoods`). 사용 통계 `item_used`에 `source`(items, menu)를 더했다.

> 이전 갱신 2026-12-05. 걷다가 앉는 0.78초 동안 걷던 몸통을 그대로 보여 주다가 거의 앉았을 때 앉은 몸통으로 바꾼다. 전에는 앉은 몸통을 걷는 몸 길이로 최대 2배 늘여 등 무늬가 같이 늘어나, 점박이처럼 얼룩이 큰 털은 앉는 동안 몸이 더 칠해져 보였다(EOLLA-293). 맥북을 꺼낼 때는 앉는 중인 부위를 앉은 뒤의 자리로 잰다. 걷다 멈추는 순간 맥북을 꺼내면 걷던 앞발 앞에 맥북이 놓여, 앉고 나면 앞발이 맥북 앞으로 튀어나왔다(EOLLA-294). 저장하는 값은 없다.

> 이전 갱신 2026-12-05. 아이템에 지급별 획득 경로와 관리자 이름 및 설명을 표시한다. 관리 창 펫을 끌어 돌리는 각도는 목표로만 두고 보이는 각도가 프레임마다 임계 감쇠 스프링으로 따라간다. 놓을 때 속도는 마지막 0.1초 동안 간 거리로 재고, 5초 뒤 돌아올 때는 천천히 출발해 천천히 멈춘다. 끄는 동안과 관성 동안은 무대의 60장 한도를 넘어 화면 최대(ProMotion 120장)로 그리고, 돌려 본 동안은 스스로 몸을 돌리지 않는다. 모든 장면의 프레임 시각은 불린 시각 대신 그 프레임이 화면에 나올 시각(`CADisplayLink.targetTimestamp`)으로 센다(EOLLA-291).

> 이전 갱신 2026-12-05. 메뉴 막대 메뉴의 물 주기 아래에 "날씨에 반응하기" 체크 항목을 두어 설정 화면을 열지 않고 날씨 반응을 바로 켜고 끈다. 설정의 같은 토글과 같은 값(`preferences.weather`)을 쓰고 펫이 없으면 꺼진다(EOLLA-290).

> 이전 갱신 2026-12-05. 새 알 확률 화면의 종족별 확률 칸 제목을 "일반 품종의 종족별 확률 살펴보기"로 바꿔, 0%인 종족도 특별 품종(3%)으로는 나올 수 있음을 분명히 했다. 이미 도착한 새 알(문 앞 알)이 있으면 품종 묶음 끝에 "이미 도착한 새 알은 품종이 정해져 있습니다. 위 확률은 그다음 알부터 적용됩니다."를 보인다. 문 앞 알은 찾아온 순간 품종이 정해지고 만난 품종에도 들어가서, 화면 확률은 그다음 알의 것이다. 뽑기와 저장은 바꾸지 않았다(EOLLA-274).

> 이전 갱신 2026-12-05. 온보딩에서 iCloud를 고르면 기존 펫을 먼저 복원하고, 빈 기록이 확인되거나 10초 뒤 나오는 "알 받기"를 눌러야 첫 알을 받는다(EOLLA-282). 펫을 재설정하면 날씨 조회를 멈추고 복원되면 날씨 설정을 따른다(EOLLA-283). 피드백은 로컬 저장 직후 완료를 알리고 저장에 실패하면 초안을 유지한다(EOLLA-284).

> 이전 갱신 2026-12-05. 바탕화면에서 먹이까지 걷는 동안 창이 따라간다(`DesktopPetController.mealWalk`). 끝날 때 창을 한 번에 옮기지 않아 앉는 순간 튀지 않고, 창이 갈 수 있는 만큼만 걷는다(`mealRoom`, EOLLA-288).

> 이전 갱신 2026-12-05. 먹고 앉는 순간의 깜빡임을 고쳤다. 자세가 바뀔 때의 눌림은 0에서 시작해 눌렸다 펴지고, 앉기 보간이 있을 때는 빠진다. 먹은 뒤 반응이 끝나면 바로 앉는다(EOLLA-287).

> 이전 갱신 2026-12-05. 관리 창 펫을 위아래로도 끌어 한 바퀴 돌릴 수 있고, 놓고 5초 뒤 제 방향으로 돌아온다. 위아래 각도는 `sway`와 `turn` 사이의 `tumble` 노드가 몸 가운데를 축으로 준다(EOLLA-286).

> 이전 갱신 2026-12-05. 물그릇 위치를 표시 중인 펫의 행렬을 바꾸지 않고 계산한다. 걷기 자세 측정용 노드와 음식 도형을 재사용한다(EOLLA-285).

> 이전 갱신 2026-12-05. 새 알 알약의 좌우 여백을 맞췄다(EOLLA-278). 알 그림이 46pt 칸 가운데 약 25pt만 차지해 왼쪽 여백(약 19.5pt)이 오른쪽(약 7.5pt)의 두 배 넘게 보였다. 그림은 46pt로 그리되 자리는 알 폭(26pt)만 잡고, 좌우 여백을 위아래와 같은 15pt로 두어 알과 알 받기 버튼이 알약 끝에서 같은 거리에 놓인다(`newEggNotice`).

> 이전 갱신 2026-12-04. 앱 버전을 1.2.0으로 올렸다(`MARKETING_VERSION`, EOLLA-277). 1.1.1이 App Store 심사를 통과해 그 버전으로는 새 빌드를 올릴 수 없다(ITMS-90062, ITMS-90186). 버전을 올리기 전에 stage에 머지해 1.1.1 (48)이 거절됐다. main으로 출시한 뒤에는 stage에 처음 올리기 전에 develop의 버전을 먼저 올린다.

> 이전 갱신 2026-12-03. 펫을 누른 뒤 다른 창으로 넘어가면 반응이 그 자리에서 굳던 것을 고쳤다(EOLLA-275). 관리 창 펫을 눌러 반짝임이 퍼지는 중에 다른 창이나 앱을 누르면 무대가 멈추면서 반짝임이 공중에 남았다. 이제 장면을 멈출 때 한 번 나온 효과(반짝임, 하트, 거품)를 지우고 날씨, 알 둘레 깜빡임, 생각 풍선은 남긴다(`PetEffects.clearBursts`, `settleTransitions`). 바탕화면 펫은 놓기 이벤트를 놓치면 누르는 중으로 굳어 창 영역의 클릭을 가로채고 걷지 않을 수 있었다. 누르는 중인데 왼쪽 버튼이 1초 넘게 떼어져 있으면 놓은 것으로 본다(`DesktopPetController.refreshMouseRouting`, `looseSince`).

> 이전 갱신 2026-12-03. 들린 고양이, 강아지, 도마뱀이 짧고 통통하던 것과 걷는 도마뱀이 앉은 모습과 다른 동물처럼 보이던 것을 고쳤다(FB-16). 들림 모델(`scripts/models/poses.mjs`의 `walkPose`, 들림)이 몸통을 걷기 몸에 비율을 곱하지 않고 귀를 뺀 머리 폭에서 정해 늘 세로가 길고, 턱 아래 털 구름을 빼고, 고양이와 도마뱀 꼬리를 보는 쪽 옆구리로 늘어뜨린다. 걷는 도마뱀은 고양이와 강아지의 목, 어깨, 가슴 다듬기를 함께 쓰고, 낮은 몸과 옆에 붙인 다리, 등 무늬, 한 칸 짧고 뒤통수를 깎은 머리(`trimWalkHead`)로 만든다. 모델을 만들 때 들림 몸통 세로가 가로보다 길지 않으면 실패한다. 바뀐 것은 들림 모델 49개와 도마뱀 걷기 모델 4개뿐이고 모델 id와 저장 값은 그대로다. 자세한 것은 [pet-development.md](pet-development.md)의 작업 기록.

> 이전 갱신 2026-12-03. 걷는 고양이와 강아지가 도마뱀처럼 보이던 것을 고쳤다(EOLLA-272, FB-17). 걷기 모델(`scripts/models/poses.mjs`의 `walkPose`)에서 고양이와 강아지만 머리를 한 칸 들고, 아기와 꼬마 다리를 한 칸 늘리고(웰시코기 제외), 막대처럼 곧게 서 있던 꼬리를 품종마다 다른 둥근 꼬리(고양이 `walkTail`, 강아지 `DOG_TAILS`, `shapes.mjs`의 `roundTail`)로 바꿨다. 몸통 길이와 앉기, 잠, 들림 모델은 그대로다. 새 꼬리의 뒤 끝이 예전 꼬리를 넘지 않아 바탕화면 배율(`viewScale`)과 앉은 모습의 크기도 그대로다. 모델 id와 저장 값은 바뀌지 않는다.

> 이전 갱신 2026-12-03. 일하다 들렸다 놓인 펫의 맥북(EOLLA-271, FB-22). 타자 치는 펫을 들면 맥북을 내려놓는데, `PetStore.updateWork`가 이것을 3분 멈춤으로 덮은 것과 같이 보고 1분 쉬기(`TypingMeter.restAfterClose`)를 걸어, 놓은 뒤 계속 쳐도 1분 동안 맥북을 꺼내지 않았다. 도마뱀은 꼬리가 60초 뒤 다시 자라서 "꼬리가 없으면 맥북을 안 한다"는 피드백으로 왔다. 이제 들려서 내려놓은 경우에는 쉬지 않고, 놓은 뒤 키 입력이 이어지면 다음 확인(1초 안)에 다시 꺼낸다. 저장하는 값은 없다.

> 이전 갱신 2026-12-03. v1.1.1 버전별 점검(EOLLA-265). Sequoia 15.7.7과 Tahoe 26.6.2 가상 머신에서 돌려 세 가지를 고쳤다. 관리 창이 닫힌 동안 새로 생긴 유리 버튼(새 알 알약, "업데이트 준비됨", 바탕화면에서 알을 깨운 뒤의 간식과 물)은 Tahoe 26에서 글자와 기호가 위아래로 뒤집혀 그려졌다(EOLLA-268, EOLLA-156과 같은 원인). 관리 창이 화면에 보이지 않는 동안에는 `petGlass`가 유리 효과 대신 반투명 재질을 쓰고, 창이 다시 보이면 유리 효과를 새로 만든다(`PetWindowVisibility`, 환경 값 `petGlassVisible`). 설정 카드 안쪽을 왼쪽 정렬로 바꿔 알림 거절 안내가 가운데로 쏠리지 않게 했고, 시스템 창에서 거절했는데 요청이 오류로 끝나면 권한을 다시 읽어 실패 문구 대신 거절 안내를 보인다(EOLLA-267). 설정의 "업데이트 알림"에서 설명 문구를 뺐다(EOLLA-266). 1.1.0 뒤에 머지된 EOLLA-261, EOLLA-264 코드도 다시 읽어, 먹이까지 걸어간 바탕화면 펫이 0.12초에 걸쳐 내려앉지 않고 한 프레임에 떨어지던 것을 고쳤다(EOLLA-269, `resetPose` 전에 몸 높이를 읽는다). 앱 버전을 1.1.1로 올렸다(`MARKETING_VERSION`, EOLLA-270). 자세한 것은 [pet-development.md](pet-development.md)의 작업 기록.

> 이전 갱신 2026-12-02. 자는 펫이 그림자 위에 뜬 채 굳던 것을 고쳤다(EOLLA-261). 푹 잠드는 순간 앉은 모델이 잠 모델로 바뀌며 머리 이어 주기(`swapOffset`)가 7칸 넘게 생기는데, 같은 틱에 그리기도 멈춰(`PetStore.renderRest`) 그 높이가 자는 내내 남았다. 그때는 푹 자면 그리기를 멈췄고, EOLLA-264 뒤로는 화면이 꺼지거나 잠길 때 멈추는데 화면 자동 끄기가 10분이면 잠드는 순간과 겹쳐 같은 일이 생긴다. 그리기를 멈출 때 남은 이어 주기를 정리하고(`PetSceneController.settleSwap`), 멈춘 장면에서 모델을 다시 만들 때는 갱신되지 않은 `presentation`으로 머리를 맞추지 않는다. `resetPose`는 몸 높이를 0으로 되돌린다. 자세한 것은 [pet-development.md](pet-development.md).

> 이전 갱신 2026-12-02. 잠금 화면 뒤 반기기와 화면을 켜 둔 동안 자는 펫(EOLLA-264). 화면이 켜질 때 잠금 화면이 떠 있으면 반기기를 미뤘다가 잠금이 풀리고 펫이 다시 그려지기 시작한 뒤(0.4초) 반긴다(`PetStore.welcomeAfterUnlock`, `welcomeWhenShown`). 전에는 잠금 화면 뒤에서 2초 동안 반기고 끝나, 비밀번호로 푸는 사람은 폴짝을 보지 못했다. 그리기는 화면이 꺼지거나 잠겼을 때만 멈춘다(`renderRest`). 화면이 켜져 있으면 10분 넘게 입력이 없어 푹 자도 쉬는 박자로 숨을 쉰다. 자는 동안 앱 CPU는 0%에서 3.0%가 된다(27.2.1, 5K 모니터, 전원 연결).

> 이전 갱신 2026-12-01. stage 점검으로 찾은 두 문제를 고쳤다(EOLLA-257). iCloud 합치기에서 나와 있는 펫을 자란 정도와 상관없이 먼저 남겨, 새 Mac에서 받은 알이 다른 Mac에서 오래 키운 펫을 밀어내 지웠다. 이제 나온 펫도 자라는 중이면 많이 자란 셋을 고르는 데 같이 넣고, 남으면 계속 나와 있다(`merged`). 장면 키(`PetRecord.sceneKey`)에 진짜 단계가 들어 있어 알이 깨거나 단계가 오를 때도 펫 바꾸기 연출이 부화 연출과 성장 카메라 전환을 덮었다. 이제 키에는 고른 모습만 넣는다.

> 이전 갱신 2026-12-01. 걷기와 들림 비율과 들림이 풀리는 경로(EOLLA-212). 고양이와 강아지의 걷는 몸통을 길고 낮게, 들림 몸통을 넓게 바꿨고, 들고 있는 동안 화면 잠금 해제나 충전 반기기와 부화 끝이 들림을 덮지 않는다. 자세한 것은 [pet-development.md](pet-development.md). 그 전: 털색 동그라미 포인터 설명(EOLLA-254). 포인터 설명(`.help`)이 macOS 기본값으로는 너무 늦게 떠서 앱이 시작할 때 `NSInitialToolTipDelay`를 0.3초로 등록한다(`AppDelegate.applicationWillFinishLaunching`). 앱의 모든 포인터 설명이 같이 빨라진다. 못 만난 털색 동그라미의 포인터 설명과 VoiceOver 이름은 "아직 못 만난 색상"에서 "잠긴 색상"으로 바꿨다. 도감 칸의 만난 펫 그림은 옆 칸 실루엣보다 너무 커 보여 그림 높이의 82%에서 70%로 줄였다(`SpeciesCard`). 자세한 것은 [feature-coat-browsing.md](feature-coat-browsing.md).

> 이전 갱신 2026-12-01. 새 알 알림(EOLLA-251). 관리 창 첫 화면의 새 알 칸을 왼쪽 아래에서 오른쪽 위 버튼 줄 아래의 유리 알약으로 옮기고, 문구를 "새 알이 도착했어요"와 알 받기만 남겼다(`newEggNotice`). 긴 설명을 만들던 `PetStore.newEggLines`는 지웠다. 같은 조건(`PetStore.menuBarNewEgg`)으로 메뉴 막대 알 오른쪽 위에 느낌표를 띄워 관리 창을 열기 전에도 알이 온 것을 알린다(숨긴 동안의 빈 알껍데기에는 없음). 알을 받거나 알이 지나가면 사라지고, 새로 저장하는 값은 없어 저장 형식과 iCloud는 그대로다.

> 이전 갱신 2026-12-01. 메뉴 막대의 함께 일하기 체크 항목을 뺐다(EOLLA-252). 1.0이 이 항목 없이 심사를 통과해 둘 필요가 없다. 켜고 끄기는 설정의 토글에서만 하고, 알, 부화 중, 숨김, 펫 없음 동안 세지 않는 동작은 그대로다. 사용 통계 `menu_bar_action`의 work_along_on, work_along_off도 없어졌다.

> 이전 갱신 2026-12-01. 타자 칠 때 그리는 장 수(EOLLA-250). 노트북으로 타자 치는 동안(`typing`, `fast`) 바탕화면 펫을 쉬는 박자로 그려 빨리 칠 때 통통 튀는 몸이 끊겨 약해 보였다. 이제 전원 연결 60장, 배터리 40장(120Hz가 아닌 화면은 30장), 저전력 모드 30장으로 그린다. M4 Pro MacBook Pro에서 잰 앱 CPU는 30장 4%, 40장 5%, 60장 12.5%이고, 120장으로 올려도 60장과 같아 더 올리지 않았다.

> 이전 갱신 2026-12-01. 함께 일하기와 우클릭 메뉴 점검(EOLLA-249). 함께 일하기는 기본 켜짐 그대로지만 펫이 알이거나 부화 중, 숨긴 동안, 펫이 없을 때는 키 누른 횟수를 읽지 않고 모아 둔 기록도 버린다(`PetStore.updateWork`, `TypingMeter.reset`). 메뉴 막대 메뉴에 "함께 일하기" 체크 항목을 두어 켜져 있는지 보이고 바로 끌 수 있다(설정의 같은 토글과 같은 값). 펫 우클릭 메뉴(`PetContextMenu`)는 항목의 target이 약한 참조라 Release 빌드에서 "weak reference will always be nil" 경고가 났다. 부르는 두 곳(`PetSceneView`, 안내 화면 `openMenu`)이 메뉴가 닫힐 때까지 `withExtendedLifetime`으로 붙잡는다.

> 이전 갱신 2026-12-01. 내 펫 칸 정리(EOLLA-45). 자리가 꽉 차면 새 알이 오지 않고, 기다리던 문 앞 알도 지나간다(`eggVisits`, `bringOut`, `merged`). 내 펫의 새 알 카드는 첫 화면처럼 자리가 있을 때만 보이고 "자리가 없어요" 문구는 지웠다. iCloud 합치기로 자라는 펫이 셋을 넘으면 많이 자란 셋만 남기고 나머지는 지운다(`merged`, 지운 ID는 `removedPetIDs`). 대기 칸과 흐린 "대기 중" 카드, 피드백의 "기다리는 펫"을 없앴고, 옛 기록의 `waiting`은 불러올 때 같은 규칙으로 정리한다.

> 이전 갱신: 2026-12-01. 종 카드에서 색 넘겨 보기(EOLLA-39). 도감 칸과 내 펫 어른 카드의 이름 아래 털색 동그라미를 누르면 같은 종의 다른 색 펫이 보인다(`PetCoatPicker.swift`). 같은 색이 여럿이면 다시 누를 때마다 차례로 보인다. 금빛 특별 무늬 펫이 있는 색은 금빛 고리를 두른다. 가진 적 없는 색은 빈 테두리다. 내 펫의 어른은 종마다 카드 하나로 모아(`PetSpeciesCard`) 카드를 누르면 보이는 펫이 나온다. 저장 형식은 그대로다. 자세한 것은 [feature-coat-browsing.md](feature-coat-browsing.md).

> 이전 갱신: 2026-12-01. 어른 펫의 모습 고르기(EOLLA-204). 현재 펫이 어른이면 내 펫의 현재 펫 카드 안에서 바탕화면에 보일 모습을 아기, 꼬마, 어른 가운데 고르고 바로 보인다. 상점 알 받기 확인 창의 안내 문장은 뺐다. 고른 모습은 펫마다 `PetRecord.look`과 `lookChangedAt`으로 저장하고 iCloud로 합칠 때 나중에 고른 쪽을 따른다. 모델, 무대 크기, 인사말만 보이는 단계(`shownStage`)를 쓰고 성장, 도감, 통계는 진짜 단계 그대로다. 나와 있는 펫의 모습이 바뀌면 펫 바꾸기 연출을 한다(`PetSceneView.petKey`, `PetRecord.sceneKey`). 같은 날 디버그 펫 지우기가 지운 ID를 `removedPetIDs`에 남겨 iCloud 합치기에서 되살아나지 않게 고쳤다(`markRemoved`, 재설정과 같이 씀). 자세한 것은 [feature-pet-look.md](feature-pet-look.md).

> 이전 갱신: 2026-12-01. 도감의 "확률에 관하여" 링크를 맨 아래에서 제목 줄 오른쪽 위로 옮겼다(EOLLA-233). `PetPage`가 제목 줄 오른쪽 끝에 둘 것(`trailing`)을 받는다. 같은 날 관리 창 이름을 고치는 동안 입력란 바깥을 누르면 Enter처럼 저장하고 끝낸다(EOLLA-232). macOS는 빈 곳을 눌러도 입력란이 커서를 놓지 않아, 입력하는 동안만 창 안의 마우스 누름을 지켜본다(`ContentView.watchOutsideClicks`, `NSEvent.addLocalMonitorForEvents`). 누른 동작은 그대로 이어진다. Windows는 나중에 따로 한다.

> 이전 갱신: 2026-11-30, 가상 머신 버전별 점검(Sequoia 15.7.7, Tahoe 26.6.2)에서 찾은 넷을 고쳤다. macOS 15에서 튜토리얼을 시작하면 앱이 꺼지던 것(길이 0인 키프레임, `ClickRipple`, EOLLA-211), 온보딩 알이 받은 뒤의 알과 다른 색이던 것(`PetRecord.paintName`, EOLLA-208), 메뉴 막대의 간식 주기가 줄 수 없을 때도 켜져 빈 하위 메뉴가 열리던 것(EOLLA-209), 배경화면을 눌러 데스크탑을 볼 때 바탕화면 펫까지 치워지던 것(펫 창 `.stationary`, EOLLA-210). 이어서 2026-12-01까지 Sequoia 15.0에서 15.7.3, Tahoe 26.0에서 26.6.1, macOS 27.0의 버전마다 같은 시나리오를 돌려 모두 정상이었다(새 문제 없음, [pet-development.md](pet-development.md) 작업 기록).

> 이전 갱신: 2026-11-30, 피드백 보내기(EOLLA-213). 같은 날 낙관적 처리로 바꿨다: 전송을 누르면 바로 감사 화면을 보이고 `PetFeedbackOutbox`가 뒤에서 보내며 실패하면 다시 보낸다. 화면 문구는 사용자가 정한 대로 바꿨다. 설정의 "피드백" 카드와 메뉴 막대의 "피드백 보내기"가 관리 창에 피드백 화면(`PetFeedbackView`, `PetHomePage.feedback`)을 펼치고, 의견과 함께 앱과 macOS 버전, 기기 모델, 지금 펫 상태, 주요 설정, 고른 사람만 이메일을 첫 백엔드 `eolla-server`(`https://api.eolla.hidly.dev/v1/feedback`)로 보낸다. 개인정보 매니페스트에 이메일 주소와 고객 지원을 더했다. 자세한 것은 [feature-feedback.md](feature-feedback.md). 그 전: 2026-11-30, 프레임 끊김 전수 조사(EOLLA-206, EOLLA-207). 걸을 때 창이 정수 pt로만 옮겨져 네 프레임에 한 번 멈칫하던 것을 장면 안에서 남은 소수 자리만큼 옮겨 그려 고쳤다(`DesktopPetController.walkNudge`). 쉬거나 잘 때의 짧은 동작(하품, 혀, 기지개, 떨림, 몸이 크게 도는 시선, 자세 맞추기, 자다 뒤척임)은 하는 동안만 잠깐 최대로 그리고(`boost`), boost가 잠의 낮은 박자보다 앞선다. 그 전: 2026-11-30, 쓰다듬기가 끝나기 전에 펫을 들어 옮기면 끝나는 순간의 기뻐하기가 들린 상태를 덮어써, 들고 있는데도 앉아서 꼬리를 흔들던 것을 고쳤다(EOLLA-205). 들면 쓰다듬기를 바로 마치고 기뻐하지 않는다(`PetStore.finishPetting(react:)`). 튜토리얼 칭찬의 폴짝(`guideHop`)도 들린 동안은 하지 않는다. 그 전: 2026-11-27, 자거나 조는 펫을 쓰다듬는 동안 바탕화면 하트는 초당 최대 60장, 절전 모드에서는 최대 30장으로 그린다(EOLLA-202). 그 전: 2026-11-27, 장소 기억하기를 지움(EOLLA-185). 익숙한 곳과 낯선 곳, 낯가림(`shy`), 저장된 장소 화면, 동네 이름 찾기, 설정 토글, 관련 사용 통계를 뺐다. 날씨 반응은 그대로 대략적인 위치를 쓴다. 이전 버전이 이 Mac에 남긴 칸별 머문 시간(`eolla.places.v1`)은 저장소를 열 때 지운다. 그 전: 2026-11-27, 화면 말투와 용어 통일(EOLLA-155). 장소, 동기화, 어른, 사용 중, 로그인, 구입, 클릭, 색상, 품종으로 맞추고 설정 화면 문구는 합니다체로 바꿈. 정한 말은 [development-guide.md의 화면 용어](development-guide.md#화면-용어)에 있다. 그 전: 2026-11-27, 앱 버전을 세 자리 1.1.0으로 바꾸고 버전 규칙을 [github-release.md](github-release.md#버전-규칙)에 둠(`MARKETING_VERSION`, EOLLA-182). 그 전: 2026-11-27, 설정의 재설정을 모든 펫 기록 삭제로 바꿈(EOLLA-181). 붉은 글자 버튼 "재설정"을 누르면 확인 창(`PetResetSheet`)이 뜨고, 앱 언어의 "재설정"(Reset, リセット, 重置)을 입력해야 실행된다. 다 자란 펫과 도감, 문 앞 알, 기억한 장소까지 지우고(`PetStore.abandon`), 지운 ID는 다 자란 펫까지 `removedPetIDs`에 남겨 iCloud로 합쳐도 되살아나지 않는다(`merged`의 `retained`). 크기, 알림, 백업 같은 설정과 동의는 남는다. 그 전: 2026-11-27, 판타지 털색 없앰(EOLLA-159). 새 알은 그 종의 실제 털색만 받고(`PetContent.randomColor`), `colors.json`과 새 알 확률 화면의 "특별한 색" 줄, 도감의 판타지 색 점을 지웠다. 이미 판타지 색(파랑, 보라, 분홍, 청록, 초록)을 가진 펫은 기록을 읽을 때 색상이 가장 가까운 실제 털색으로 옮긴다(`PetContent.resolveColor`, `PetStore.migrated`). 그 전: 2026-11-27, 내 펫 화면에서 현재 펫이 아래 원래 묶음에도 "사용 중"으로 남고, 펫을 바꿔도 아래 카드 자리가 그대로임(`PetMyPetsView`, EOLLA-160). 그 전: 2026-11-27, 앱 버전을 1.1로 올림(`MARKETING_VERSION`, EOLLA-179). 그 전: 2026-11-27, 바탕화면 펫을 화면 끝으로 끌면 macOS 타일링과 Rectangle 같은 창 정렬 앱이 펫을 창으로 보고 맞출 자리를 띄우던 것 수정(EOLLA-162). 끌기가 시작되면 펫 화면을 같은 자리의 두 번째 창으로 옮겨 그 창을 움직이고, 누른 창은 제자리에 둔다(`DesktopPetController.handOff`). 새 창이 처음 그리기 전 빈 한 프레임은 누른 창에 남긴 스냅샷으로 덮는다(`PetSCNView.afterFrames`). 그 전: 2026-11-26, 관리 창을 닫아 둔 채 먹이를 주면 Tahoe 26에서 간식과 물 글자가 위아래로 뒤집히던 것 수정(EOLLA-156). `PetCareRow`가 먹는 동안 유리 버튼을 빼지 않고 투명하게 두고 먹는 중 문구를 위에 겹친다. 숨긴 버튼은 눌리지 않고 VoiceOver와 키보드 이동에서도 빠진다. 그 전: 2026-11-25, 펫 다루는 법 튜토리얼(EOLLA-46). 알이 깨거나, 알이 아닌 펫으로 아직 튜토리얼을 못 본 채 켜면 관리 창이 어두워지며 카드가 뜬다(`PetGuideView`, `PetStore.guideDue`, `beginGuide`). 인사, 쓰다듬기, 끌어서 옮기기, 우클릭 메뉴, 배고픔과 목마름을 차례로 해 보고, 단계를 마칠 때마다 폭죽과 체크와 칭찬이 나온다. 관리 창 오른쪽 아래 링크는 공식 홈페이지와 튜토리얼, 개발자 소개는 설정 맨 아래로 옮겼다. 우클릭 메뉴는 `PetContextMenu`로 떼어 바탕화면과 튜토리얼이 같이 쓴다. 같은 날 고양이와 강아지가 푹 잘 때 단색이 되고 앞발이 얼굴을 뚫던 것 수정(EOLLA-34). 잠 머리는 바닥 줄의 주둥이 양옆 밝은 칸만 몸 색으로 칠하고(`poses.mjs` `floorBelly`), 잠 꼬리 끝 색은 종족 파일의 `tailTipPaint`를 쓰고, 앞발은 앞발 자리 위로 가장 앞에 나온 머리 블록 바깥에 놓고, 코가 앞발보다 낮아지면 머리를 덜 묻는다. 모델을 만들 때 앞발이 머리를 뚫거나 포유류 잠 머리의 밝은 칸이 앉은 머리의 15%보다 적으면 실패한다. 같은 날 모델 파일 압축(EOLLA-43). `pet-models.json`을 칸 종류 표와 이어지는 칸 묶음 형식으로 바꿔 12.3MB에서 2.2MB로(`scripts/models/build.mjs`의 `compact`, `VoxelModel.init(from:)`), 모델 풀기 약 4배 빠름, 모양은 같음. Windows판은 아직 예전 형식을 읽어 리소스 동기화를 미룬다. 같은 날 문서와 코드가 맞지 않던 곳 정리(EOLLA-44): 모델 206개와 들림 자세, 도마뱀 종 둘, 먹이 모델 여섯, 개인정보 매니페스트 항목, 클릭 판정 검사 모델 수, 네 단계와 1분 저장, 새 알 종 뽑기, 관리 화면 쉬는 동작 간격, 확률 화면(`PetOddsView`) 줄. 같은 날 순간의 끊김 줄이기(EOLLA-42). 바탕화면 장면이 걷기, 잠, 들림 자세 모델과 다음 단계 모델(`PetRecord.nextModelID`, `PetSceneView.upcoming`)을 백그라운드에서 미리 풀고(`PetSceneController.predecode`), 부위 도형은 한 프레임에 자세 하나씩 만든다(`preparePoses`). 펫이 바뀐 뒤 10에서 17ms 멈추던 것이 2ms 안팎으로, 알이 깨거나 자라는 프레임이 10에서 19ms에서 2ms 안팎으로 줄었다(모습은 같음). 그 전: 2026-11-24, 켜 둔 동안 드는 비용 줄이기(EOLLA-41). 다 자란 알의 느낌표 말풍선 오르내림을 Core Animation으로 옮겨 알이 기다리는 동안의 CPU를 약 3%에서 0%로(`EggCallBubble`, 모습은 같음), 알림 권한이 허용이 아니면 10분 동안 다시 묻지 않고 보낸 알림이 없으면 지우기 호출을 건너뜀(`PetCareNotifications`), 화면이 잠기거나 꺼지거나 시스템이 잠든 동안 날씨 요청을 미뤘다가 풀리면 바로 받음(`WeatherWatcher.resting`). 같은 날 내 펫 카드의 둘째 줄을 모든 카드에서 "종, 단계"로 통일(EOLLA-31, `PetSwitchCard.kind`). 같은 날 도감에 아기와 꼬마도 오름(EOLLA-26). 종은 아기부터 드러나고(`PetStage.revealsSpecies`), 도감에 오를 펫은 `PetStore.dexPets`(알이 아닌 모든 내 펫, 나온 펫 먼저, 그다음 최근에 나온 순서) 한곳에서 정한다. 칸 그림은 지금 단계 모습이고 털색 점은 그 종의 모든 도감 펫 색이다. 같은 날 실행할 때 TestFlight 여부(`DebugAccess.check`, App Store 거래 정보)를 묻지 않고 사용 통계를 켠 사람만 `PetAnalytics.begin`에서 확인(심사 재점검, EOLLA-38). 같은 날 관리 창 무대가 부화 직후의 아기와 새로 나온 알을 크게 보이던 것 수정(`PetSceneController.fit`이 0.6배, 0.01배로 줄어든 연출 중의 몸을 재서 카메라를 다가간 채 기억했다. 이제 몸의 크기와 기울기를 빼고 잰다). 설정 문구 정리: 크기 버튼 "초기화", 맨 아래 "재설정하기", 사용 통계 설명에서 "고르기 전에는 꺼져 있습니다." 삭제, 함께 일하기의 키 입력 안내는 설명 밑 "개인 정보 보호에 관하여"(i 표시) 작은 창으로 옮김(`PrivacyNoteButton`). 같은 날 App Store 심사 반려 대응(EOLLA-38). 위치 안내 버튼을 "권한 허용하기"에서 "계속"으로 바꾸고 안내와 거절 문구를 허용을 권하지 않는 말로 바꿨다(5.1.1(iv)). 사용 통계는 고르기 전에는 꺼짐이고 온보딩의 "사용 통계를 보낼까요?" 단계나 설정에서 켠 사람만 Firebase를 설정해 보낸다(5.1.1(ii), `PetAnalytics.begin`). 함께 일하기 줄에 키 입력 횟수만 센다는 설명을 넣었다(2.5.14). 알림을 거절한 사람에게 "알림 설정 열기"를 둔다(`PetCareNotifications.openSettings`). 같은 날: iCloud 합치기에서 펫이 빠지거나 알로 되돌아가던 문제 수정(EOLLA-29). 같은 ID의 기록을 모두 합친 뒤 자리를 정하고(`merged`, `ownedPets`), 이미 데려온 ID의 문 앞 알은 버리고, 저장 전에 디스크와 iCloud에 먼저 와 있던 변경을 합치고(`save`, `receiveCloud`), 도감의 모르는 종도 손상으로 보고(`isValid`), 모르는 털색은 그대로 두고(`PetPalette.recognizes`), 이름은 나중에 고친 쪽을 따르고(`renamedAt`), 처음부터 다시는 비운 개체를 ID로 남기고(`removedPetIDs`, `legacyResetAt`), 부화는 시작한 알에만 적용한다. 같은 날 관리 창 무대가 멈춘 채(앱이 뒤에 있거나 다른 화면이 덮음) 부화하거나 펫이 바뀌면 앞 알이나 앞 펫이 새 모델과 겹쳐 남던 것 수정(EOLLA-30, `PetSceneController.rebuild`, `settleTransitions`). 같은 날: 비와 눈이 내리는 동안은 졸거나 자도 쉬는 박자(15장)로 낮추지 않고, 푹 자도 그리기를 멈추지 않는다(EOLLA-25, `refreshFrameRate`, `updateRendering`). 그 전: 2026-11-22, 먹다가 들려도 먹이를 준 뒤 5초 동안은 다시 줄 수 없음(`PetStore.mealResting`, 들려 있을 때도 막음), 자거나 졸다가 먹이를 받으면 깨어나는 순간 뒤에 먹기(`PetSceneController.mealWake`). 같은 날: 브랜치 전략에 `stage` 추가(작업 브랜치, `develop`, `stage`, `main` 순서, `stage`는 TestFlight 내부 테스트, `main`은 App Store, 배포 절에 Xcode Cloud 워크플로 둘). 그 전: 2026-11-20, 출시 후 다듬기. 쉬는 동작과 추위 떨림이 걷기로 끊겨도 다음 때를 이어서 센다(`momentAt`, `shiverAt`), 자세와 맥북 자세를 0.3초에 걸쳐 옮기기(`settle`, `workBlend`), 걸음 박자를 실제 속도에 맞추기(`DesktopPetController.stridePace`), 자다 깨면 기지개, 단계가 오르면 바탕화면에서도 반짝임, 알 흔들림을 매번 다르게, 커서가 있는 화면 기준으로 가두기, 자리를 비우거나 화면이 잠기면 그리기 멈춤(`PetStore.renderRest`), 배터리와 저전력 모드에서 덜 그리기(`PetPower`), 전역 마우스 감시는 프레임 구동이 없을 때만, 온보딩 성장 안내 한 줄, 장소 지우기 확인, 새 알 확률 화면의 설명과 "지금 종족별 확률"(`PetContent.familyOdds`), 알 모습이면 늘 알 문구, 걸을 때 앞 기울기 0.12(`walkTilt`), 관리 창 새 알 칸은 문 앞 알이 와 있고 자리가 있을 때만(`takeDoorEgg`, `ensureDoorEgg`). 그 전: 2026-11-19, 바탕화면 펫의 위아래 오르내리기 삭제(옆으로만 걷는다, 바다거북 포함, `walkingUp`과 장면의 `climbing` 삭제), 추위 떨기를 처음 한 번 크게와 1에서 2분마다 작게로(고개 숙임), 맥북 치기 중 5에서 8분마다 3에서 5초 쉬기(기지개나 갸웃, `TypingMeter.breakEvery`), 디버그 창 상태 탭 성장 막대 아래로 "지금 단계 유지하기" 토글을 옮김(전에는 관리자 탭 맨 아래). 같은 날: 펫이 숨어 있으면 먹이를 줄 수 없게 함(`PetStore.canFeed`, 관리 창 간식과 물, 메뉴 막대 먹이 꺼짐, Windows판과 같이). 같은 날 Windows판: 원격 데스크톱 움직임 줄이기, 디버그 창, 일본어와 중국어 간체, 번체([feature-windows.md](feature-windows.md)). 같은 날: Windows판은 코드 서명 없이 배포하기로 함(사용자 결정, [feature-windows.md](feature-windows.md)의 서명). 같은 날: Windows판을 .NET 11과 Windows App SDK 2.7로 올림([feature-windows.md](feature-windows.md)의 구성). 같은 날: Windows판 첫 코드를 별도 저장소 `eolla-windows`에 만듦(Direct3D 11 펫, 레이어드 바탕화면 창, 트레이, WinUI 3 관리 창, macOS와 같은 저장 JSON, Velopack 배포). macOS 앱 동작은 바꾸지 않았다. 대응과 남은 일은 [feature-windows.md](feature-windows.md). 그 전 갱신: 2026-11-18, 다국어 전수 점검(카탈로그, 컴파일러가 뽑은 키, 코드의 한국어 리터럴, 콘텐츠 JSON, 날짜와 숫자 형식, 일본어와 중국어 화면 렌더링을 모두 확인. 상태 표시와 종과 단계를 잇는 쉼표를 일본어와 중국어에서 "、"로 바꿈(`PetContent.listSeparator`). 개인정보 처리방침, 이용약관, 소개 사이트, 공유 주소가 앱 언어의 페이지를 엶(`PetContent.site`). 저작권 문구를 언어별로. 네 언어로 온보딩, 홈, 내 펫, 설정, 저장된 위치, 말풍선을 렌더링해 넘침을 점검: 설정 위치 안내의 버튼이 영어와 일본어에서 잘리던 것을 글자 길이만큼 넓어지게 고침(`PetPrimaryButton`의 `padding`), 영어 말풍선 "Who's in there?"를 짧게). 같은 날: 출시 전 심사 점검(위치 권한을 `requestWhenInUseAuthorization`으로 묻는데 `NSLocationWhenInUseUsageDescription`이 없어 같은 문구로 더함, 두 위치 문구의 기본값을 영어로. 디버그 창과 Cmd+D 메뉴를 `#if DEBUG` 안으로 옮겨 Release판에서 아예 빠짐. 코드에서 쓰지 않는 옛 번역 키 18개 삭제). 같은 날: 1.0 출시용 상점 숨김(앱 내 구입 승인이 늦어 1.0은 구입 없이 내고 1.1에서 상품 10개와 함께 낸다, 사용자 결정. 상점 스위치 `BreedShop.enabled = false`로 위쪽 상점 버튼, 설정의 구입 복원, 도감 유료 칸의 돈 기호와 상점 링크를 숨기고 StoreKit을 시작하지 않음, 개발 빌드는 디버그 창 관리자 탭 토글로 켜 봄), 도감 맨 아래 "확률에 관하여" 링크와 새 알 확률 화면(`PetOddsView`, 맨 아래 안내 글을 대신함), 도감 위쪽 진행 별과 종 수 삭제, 크리스마스 이벤트 되살리기 문서([feature-events.md](feature-events.md)). 같은 날: 이벤트 화면 삭제(위쪽 버튼, `PetEventsView`, 트리 그림과 그 Blender 스크립트, `event_opened` 통계, 나중에 다시 만든다. 지운 코드는 커밋 0796b75에 있다), 새 알 칸 문구 "어라? 새 알이 도착했어요!"와 버튼 "알 받기"(내 펫 화면의 문 앞 알 카드도 "알 받기"). 같은 날: 자라는 펫 셋 넘지 않기(알 받기 전에 iCloud 기록과 먼저 합치고, iCloud를 켠 새 Mac은 첫 기록을 받기 전까지 알 받기를 막아 "iCloud에서 펫을 불러오는 중이에요"를 보임. 그래도 두 Mac 기록을 합쳐 넘치면 많이 자란 셋만 자리에 두고 나머지는 `SavedHabitat.waiting`에서 기다리며 내 펫 화면에 흐린 "자리를 기다려요" 카드로 보이고, 나온 펫이 어른이 되어 자리가 나면 많이 자란 순서로 저절로 들어옴, 사용자 결정). 같은 날: 출시 전 버그 점검(알 두 개를 이어 깨우면 둘째가 안 깨지던 것, 이름을 비운 채 바꾸면 빈 이름으로 남던 것, 결제 승인 대기 안내, 구입 복원 결과 표시와 오류 띠 지우기, 결제 중 상점 다시 불러오기가 진행 표시를 지우던 것, 위치 다시 시도와 권한 허용 버튼이 아무 일도 안 하던 것, 옮긴 적 없는 펫이 앞 창의 모니터로 건너뛰던 것, 경도 0 바로 아래 칸이 익숙한 곳이 되지 않던 것, iCloud 합칠 때 다른 Mac에서 더 자란 시간이 사라지던 것, 다시 시작한 뒤 옛 펫과 옛 문 앞 알이 돌아오던 것, 다시 데리고 나온 어른에게 다 자람 순간이 또 나오던 것). 같은 날: 알일 때 함께한 시간 멈춤(눌러 깬 때 `hatchedAt`부터 세고, 알 카드는 "알 속에서 자라는 중"이나 "깨워 주길 기다려요", 관리 화면은 알일 때 시간 줄을 숨김), 문 앞 알은 찾아온 때가 아니라 받은 때를 데려온 때(`adoptedAt`)로 적음. 같은 날: 전체 해금 묶음 상품, 무료 알에서 유료 품종 3%(종족 고르기 전에 굴림, 첫 알 제외, 금빛 별 없음), 상점 칸 성장 단계와 털색 번갈아 보이기와 털색 고르기, 도감 맨 아래 새 알 안내, 새 알 칸 문구와 확인 없이 데려오기, 내 펫 맨 위 현재 펫과 성장 완료 종별 묶음, 출시 전 점검(그림 캐시 112MiB와 창 닫을 때 비우기, 창을 닫으면 펼친 화면도 닫기, 이벤트 눈은 앱이 앞에 있을 때만, iCloud 올리기 15분 간격, 이전 버전과 합칠 때 lucky 지키기). 같은 날: 일본어와 중국어(간체) 지원(화면 문구, 권한 문구, 종과 털색과 음식 이름, 설정의 언어 목록, 일본어와 중국어 화면은 Apple 기본 글꼴). 그 전: 2026-11-17, 영어 번역 다듬기(빠져 있던 단계 이름 "Grown" 추가, 시간 표시 복수형, Mac에 맞게 Tap과 Press를 Click으로, 어색한 말풍선 문장 정리). 그 전: 저장된 장소 화면 정리(설명 문구, 좌표, "머문 시간" 제목, 동네 이름 안내 삭제, "지금 여기"를 "현재 장소"로). 그 전: App Store 심사 준비([app-review.md](app-review.md)): 로그인 시 자동 실행을 첫 실행에 저절로 등록하지 않고 온보딩에서 묻는다(새 단계 "로그인할 때 함께 시작할까요?"), 설정의 개인정보 카드에 개인정보 처리방침과 이용약관 링크(Firebase가 없는 빌드에서도 보임), TestFlight판의 숨은 디버그 열기(버전 글자를 Option과 함께 7번 클릭)를 빼서 디버그 창은 개발 빌드 전용, 개인정보 매니페스트에 기기 ID와 대략적인 위치(분석) 추가. 그 전: 설정의 장소 기억하기 아래 "저장된 장소 확인하기"(기억한 칸의 동네 이름, 지금 여기와 익숙한 곳 표시, 머문 시간을 오래 머문 곳부터 보여 주는 `PetSavedPlacesView`, 동네 이름은 목록을 열 때만 Apple에 물어 찾고 저장하지 않음). 앱 최적화 2차(바탕화면 펫 창의 클릭 통과 값을 바뀔 때만 써서 매 프레임 생기던 창 서버 트랜잭션을 없앰, 걷기 상태를 `DesktopMotion`으로 따로 발행해 관리 창이 걸음마다 다시 그려지지 않게, 장면의 지난 모델 도형과 도감 그림 렌더러를 놓아 줌, 쉬는 동안 같은 노드 값을 다시 쓰지 않음). 그 전: 출시 전 최적화(쉬는 동안 그리기 30장, 자는 동안 15장, 1초 타이머 common 모드, 저장 1분 간격, 창을 닫으면 모델 캐시 비움, 타자 칠 때 모든 펫이 거북이 자세로 가던 버그 수정), 첫 만남 연출(알이 포인터 쪽으로 기울고 누르면 콩닥), 시무룩할 때 눈물, iCloud 올리기 보호(첫 내려받기 전, 읽을 수 없는 기록, 같은 내용), 관리 창 무대는 앱이 앞에 있을 때만 움직임, 바탕화면 펫 2배 안티앨리어싱, 도감 진행 별은 왼쪽부터. 배고프거나 목마르면 생각 풍선과 함께 시무룩한 모습(처진 눈꺼풀 `eyesDroop`, 떨군 고개, 느린 걸음), 디버그 창 "펫 지우기", 상점의 바꾸기 안내를 내 펫 화면으로. 누를 수 있는 곳(버튼, 링크, 카드, 스위치, 메뉴, 무대의 펫)에 손가락 커서(`petPointer`, `pointerStyle(.link)`), 내 펫 카드의 "사용하기" 글자 삭제(카드를 누르면 바로 바뀐다). 내 펫 카드의 함께한 시간을 가장 큰 단위 하나로 줄이고 영어 단수형(1 day, 1 hour, 1 minute)을 더함, 사용하기 글자가 잘려 보이던 것 수정. 관리 창 이름 연필을 한 번 누르면 바로 커서가 잡히게 수정(입력란이 생긴 뒤 한 박자 늦게 포커스). 내 펫 카드 정리(성장까지 남은 시간 대신 함께한 시간, 다 자란 펫은 종 이름만, 나온 펫의 "바탕화면에 있어요" 삭제, "데리고 나오기"를 옅은 "사용하기"로, 문 앞 알 카드 "새로운 펫이 찾아왔어요!"와 기호 없는 "사용 가능" 표시). 영어 화면의 돌봄 게이지 이름 칸을 넓혀 Fullness가 꺾이지 않게, 설정 크기 슬라이더 양 끝 기호를 발자국으로, 공유 버튼을 출시 뒤 App Store 주소로 바꿀 일을 알려진 이슈에 기록. 영어로 보일 때 화면 글꼴을 Apple 기본 글꼴(San Francisco)로(`PetFont.system`), 관리 창 오른쪽 위 버튼 줄 끝에 둥근 공유 버튼(`ShareLink`, Eolla 홈페이지 주소), 오른쪽 아래에 "개발자 소개"(hidly.dev)와 "Eolla 소개"(eolla.hidly.dev) 글자 링크. 그 전: 화면 문구 정리(내 펫 카드 표시 "사용 중", "사용 가능", "비어 있음", 설정의 자동 실행과 사용 통계 설명), 관리 화면 상태 표시를 기호 없는 글자로, 이벤트 화면을 크리스마스 분위기로(Blender로 렌더링한 트리 그림 `ChristmasTree`, `scripts/render/christmas-tree.py`). 설정 설명대로 오류도 보낸다(`app_error`, MetricKit 진단 `PetDiagnostics`, 개인정보 매니페스트에 진단 셋 추가). 이벤트 화면을 도감 같은 격자와 자세한 화면으로(상태 진행 중, 예정, 종료됨과 기간 표시). 내 펫 묶음 이름을 "성장 중", "성장 완료"로. 앱 최적화: 펫 모델 파일을 처음에 모두 풀지 않고 필요한 모델만 그때 푼다(`PetSceneController.model`, 0.4초 멈춤 제거). 그 전: 펫 바꾸기 개편(관리 창 "내 펫" 화면, 메뉴 막대 펫 바꾸기와 "문 앞" 문구 제거, 다 자란 펫 다시 데리고 나오기, 바꿀 때 줄어들고 튀어나오는 연출, iCloud 겹침 정리). 사용 통계(Firebase Analytics, `PetAnalytics`)를 더했다. 켜 둔 시간을 상태별로 재서 30분마다 보내고, 펫 성장, 먹이, 상점, 설정 변경 같은 이벤트와 사용자 속성을 남긴다. 설정에 개인정보 카드("사용 통계 보내기")를 더했다. Firebase 13.2.0 패키지와 `GoogleService-Info.plist`(프로젝트 `eolla-hidly`)를 넣었다. 설정 파일은 git에 올리지 않고 Xcode Cloud는 `ci_scripts`가 환경 변수로 만든다([analytics.md](analytics.md)). 이전 변경(2026-11-16): 자세가 바뀔 때 머리 자리 이어 주기와 꼬리를 뺀 가운데 맞추기(돌아설 때 옆으로 튀던 것 수정), 이전 변경(2026-11-15): 디버그 창 탭 넷(상태, 동작, 환경, 관리자)과 이름표 묶음, 놓아 둔 자리 둘레에서 위아래로도 돌아다니기(사다리 타듯 등을 보이며 오르내림), 고양이와 강아지 C자 잠 자세, 도감 그림 캐시 제한과 렌더러 재사용, 입력 검사 타이머 통합, 저장과 화면 갱신 중복 감소, 날씨 요청 취소, 상점 조회 중복 방지, 메뉴 막대 애니메이션 취소 보완.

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
| 버전 | `MARKETING_VERSION 1.2.0`, `CURRENT_PROJECT_VERSION 1` |
| 외부 의존성 | Firebase Analytics(`firebase-ios-sdk` 13.2.0의 `FirebaseAnalytics`, 사용자 결정 2026-11-17). Swift Package로 넣었다([analytics.md](analytics.md)) |
| 엔트리 | `eolla/eollaApp.swift` (`@main struct eollaApp`) |

## 구조

| 위치 | 역할 |
| --- | --- |
| `eolla/eollaApp.swift` | 앱 진입점, 메인 창, 메뉴 막대, 앱 수명 관리(`AppDelegate`: store 소유, 창이 열려 있을 때만 Dock에 나타나게 하는 전환), Debug 펫 작업실 |
| `eolla/HabitatBackdrop.swift` | 창 뒤 데스크톱 합성, 어두운 반투명 배경. 투명도 줄이기나 대비 증가를 켜면 불투명한 바탕 |
| `eolla/ContentView.swift` | 첫 만남과 관리 화면, 상태 표시(`PetStatusTags`), 오른쪽 위 새 알 알약(`newEggNotice`), 설정, 도감(털색 점 `CoatDot`), 창 크기(`HabitatStyle.window`), 종족 제목 줄(`PetFamilyHeading`) |
| `eolla/PetGuideView.swift` | 펫 다루는 법 튜토리얼(`PetGuideView`, 단계 `GuideStep`, 단계 표시 `GuideMark`, 가짜 커서 연출 `GuideDemo`, 클릭 물결 `ClickRipple`, EOLLA-46). 관리 창 전체를 어둡게 덮는 카드다. 아래 [튜토리얼](#튜토리얼-eolla-46) 절 |
| `eolla/AppUpdate.swift` | App Store 새 버전 확인. 켤 때와 1시간마다 Apple 공개 조회 API(`itunes.apple.com/lookup`)에 번들 ID만 보내 버전을 견준다. 잠자기에서 깨어날 때(20초 뒤)와 앱을 앞으로 가져올 때(관리 창 열기 등)도 확인하되, 마지막 응답에서 15분이 안 지났으면 건너뛴다(`checkIfStale`). 전에는 6시간마다만 봐서 켜 둔 앱이 새 버전을 늦게 알았다(FB-28, EOLLA-289). 확인이 잦아져도 시스템 알림은 아래 7일 규칙을 따른다. 지금 지역의 App Store를 먼저 보고 없으면 기본 App Store를 본다. 이 Mac의 macOS에서 설치할 수 없는 버전은 알리지 않는다. 새 버전이 있으면 관리 창 위쪽("업데이트 준비됨"), 메뉴 막대의 Eolla 열기 바로 아래("새 버전 사용 가능"), 설정의 버전 아래에 알리고 누르면 App Store 앱의 이 앱 페이지를 연다. 알림을 허용한 사람에게는 시스템 알림도 보낸다(EOLLA-234, 제목 "새 버전을 사용할 수 있음", 본문 "App Store에서 (버전) 버전으로 업데이트할 수 있어요!", `PetCareNotifications.sendUpdate`, 식별자 `eolla.update`, 누르면 App Store). 같은 버전은 7일에 한 번만 다시 알리고 더 새 버전은 바로 알린다(`update.alertedVersion`, `update.alertedAt`). 보내지 못하면 기록하지 않고 다음 확인 때 다시 해 본다. 설정 알림 카드의 "업데이트 알림"(`update.alerts`, 이 Mac에만 저장)을 끄면 시스템 알림 없이 위 표시만 남는다. 이 줄은 제목과 스위치만 있고 설명 문구는 없다(EOLLA-266, 사용자 결정 2026-12-03). 따로 떠 있는 창과 관리 창 안의 안내 시트는 만들어 봤다가 뺐다(사용자 결정, 2026-12-01) |
| `eolla/UpdateShineBorder.swift` | 위쪽 "업데이트 준비됨" 버튼의 반짝이는 테두리. 옅은 금빛 테두리 위로 빛줄기가 2.4초에 한 바퀴 돈다(초당 30번). 움직임 줄이기나 다른 화면을 펼친 동안은 멈춘 금빛 테두리다 |
| `eolla/PetAnalytics.swift` | 사용 통계(Firebase Analytics). Firebase 패키지와 `GoogleService-Info.plist`가 있을 때만 켜지고, 개발 빌드는 `-FIRDebugEnabled` 인자가 있을 때만 보낸다. 켜 둔 시간을 1분마다 상태별로 모아 30분마다 `app_uptime`으로 보내고, 사용자 속성(펫 단계, 설정 상태 등 23개)과 설정 변경(`setting_changed`)을 남긴다. 광고 신호는 거절한다. 이벤트 목록은 [analytics.md](analytics.md) |
| `eolla/GoogleService-Info.plist` | Firebase 설정 파일(프로젝트 `eolla-hidly`, 번들 ID `dev.hidly.eolla`). 앱 번들에 들어가고 `PetAnalytics`가 이 파일이 있을 때만 Firebase를 켠다. git에 올리지 않는다(`.gitignore`, 나중에 공개할 저장소) |
| `ci_scripts/ci_pre_xcodebuild.sh` | Xcode Cloud가 빌드 전에 부른다. 비밀 환경 변수 `GOOGLE_SERVICE_INFO_PLIST_BASE64`에서 `GoogleService-Info.plist`를 만든다. 값이 없으면 아카이브를 멈춘다 |
| `eolla.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` | Swift Package 버전 고정(Firebase 13.2.0과 딸린 패키지). 커밋한다 |
| `eolla/PetDiagnostics.swift` | 오류 보고. MetricKit 진단(강제 종료, 멈춤, CPU 과다)을 받아 사용 통계로 보낸다(`app_crash`, `app_hang`, `app_cpu_exception`). 앱이 잡은 오류는 `PetAnalytics.error`의 `app_error`([analytics.md](analytics.md) "오류 보고") |
| `eolla/PetFeedback.swift` | 피드백 보내기(EOLLA-213). 보낼 진단 정보 모으기(`PetFeedback.context`: 앱, 시스템, 지금 펫, 펫 수, 설정), 요청 본문(`requestId` 포함)과 한 번 보내기(`post`, `https://api.eolla.hidly.dev/v1/feedback`, 개발 빌드는 `EOLLA_API_BASE`로 바꿀 수 있음), 보낼 줄과 다시 보내기(`PetFeedbackOutbox`, 낙관적 처리, `Application Support/Feedback/outbox.json`, 전송 뒤 1분 제한과 최대 10개, EOLLA-223), 쓰던 글(`PetFeedbackDraft`). 형식의 원본은 `eolla-server/docs/api.md`. [feature-feedback.md](feature-feedback.md) |
| `eolla/PetFeedbackView.swift` | 피드백 화면(`PetHomePage.feedback`). 입력란(2,000자), "처리 결과를 이메일로 받기" 체크박스와 이메일 입력란, "함께 전송되는 정보" 접이식 목록, 이메일 도메인 추천, 전송을 누르면 바로 감사 화면(낙관적 처리) |
| `eolla/PetCoatPicker.swift` | 종 카드에서 같은 종의 다른 색 펫을 넘겨 보는 부품(EOLLA-39). 넘겨 보는 순서(`PetCoats`)와 털색 동그라미 줄(`PetCoatPicker`). 도감 칸과 내 펫 어른 카드가 쓴다 |
| `eolla/PetMyPetsView.swift` | 내 펫 화면(관리 창 "내 펫", `PetHomePage.pets`). 맨 위 "현재 펫"(지금 바탕화면에 나와 있는 펫 하나), "성장 중" 묶음(자리 n/3, 나머지 자라는 펫, 문 앞 알 "사용 가능"은 자리가 있을 때만, 빈 자리 "비어 있음"), "어른" 묶음을 카드로 보여 준다. 어른 묶음은 종마다 카드 하나(`PetSpeciesCard`)이고 종 순서는 도감과 같다(사용자 요청, 2026-11-17). 카드 안 털색 동그라미로 같은 종의 다른 색 펫을 넘겨 보고, 누르면 보이는 펫이 나온다(EOLLA-39. 전에는 펫마다 카드를 두고 품종마다 작은 제목을 달아 어른이 많으면 끝없이 길었다). 현재 펫은 아래 원래 묶음(자라는 중이면 성장 중, 어른이면 그 종)에도 "사용 중" 카드로 남는다(EOLLA-160. 전에는 아래에서 빠져 유일한 어른을 꺼내면 "어른 1" 아래가 비었다). 아래 카드는 입양한 순서(같으면 ID 순서)라 펫을 바꿔도 자리가 그대로이고 "사용 중" 표시만 옮겨 간다. 어른 수는 펫 수다. 카드에는 이름, 종과 단계(모든 카드가 "종, 단계"이고 알은 단계만, EOLLA-31. 전에는 다 자란 펫이 종 이름만이라 현재 펫 칸의 어른은 단계가 보이지 않았다), 그 펫과 함께한 시간(가장 큰 단위 하나만, `togetherShortLabel`, 예 "함께한 지 5일", 알은 시간 대신 "알 속에서 자라는 중", 깨우길 기다리는 알은 "깨워 주길 기다려요")을 적는다. 성장까지 남은 시간은 보이지 않는다(사용자 결정, 2026-11-17). 나와 있는 펫 카드에는 "사용 중" 표시만 두고, 다른 카드에는 글자 없이 손가락 커서만 보인다("사용하기" 글자는 2026-11-17에 뺐다). 문 앞 알 카드 제목은 "새 알이 도착했어요"이고 "사용 가능" 표시에는 기호가 없다. 다른 카드를 누르면 바로 데리고 나온다(`PetStore.bringOut(id:source:)`). 다 자란 펫도 다시 데리고 나온다(docs/feature-friends.md 5절). 현재 펫이 어른이면 카드 안 아래쪽 모습 고르기(`PetLookPicker`, 에어팟 듣기 모드 모양)에서 고른 모습이 바로 바탕화면에 보인다(`PetStore.setLook`, [feature-pet-look.md](feature-pet-look.md)). 다른 어른 카드에 붙이던 "아기 모습", "꼬마 모습" 표시는 뺐고 VoiceOver 이름에만 남는다(EOLLA-253). 고르기 트랙은 카드보다 살짝 어두운 홈이고 반투명 흰 알약 하나가 용수철로 옮겨 가며, 현재 펫 카드 그림은 앞 그림과 겹쳐 바뀐다(2026-12-01) |
| `eolla/PetOddsView.swift` | 새 알 확률 화면(도감 제목 줄 오른쪽 위 "확률에 관하여", EOLLA-233). 유료 품종(`PetFamily.paidChance`), 특별 무늬(`PetRecord.rareOdds`)와 "종족별 확률"(`PetContent.familyOdds`, 무료 품종이 있는 모든 종족을 늘 보이고 무료 품종을 다 만나 지금 나오지 않는 종족은 0%, 사용자 요청 2026-11-27. 전에는 나올 수 있는 종족만 "지금 종족별 확률"로 보였다)을 코드 값에서 계산해 보여 준다. 종족별 확률은 일반 품종 안의 값이라(합이 일반 품종 확률) 칸 제목이 "일반 품종의 종족별 확률 살펴보기"다. 이미 도착한 새 알이 있으면(`eggArrived`) 그 알은 정해져 있고 위 확률은 그다음 알부터라고 알린다(EOLLA-274). 설명 문구는 합니다체다. 색상은 실제 색상 100% 한 줄이다(판타지 색은 EOLLA-159에서 없앰) |
| `eolla/PetShopView.swift` | 상점 화면. 유료 품종을 종족별 칸으로 보여 주고 사기, 산 품종의 알 받기, 구입 복원, 상점 오류와 다시 시도를 맡는다 |
| `eolla/LivingPetView.swift` | 관리 화면의 독립 동작 펫(`LivingPetView`, 짧게 누르면 반기고 끌면 좌우와 위아래로 3D로 돌려 본다(EOLLA-286). 누르기와 끌기는 `PetSCNView`의 `onTap`, `spins`가 나눈다, EOLLA-281), 도감과 상점이 쓰는 멈춘 그림(`PetPortrait`, 화면 밖에서 한 번 그려 모델과 색마다 기억, 그림자와 특별 무늬 지원. `blend`를 켜면 그림이 바뀔 때 새 그림이 나올 때까지 앞 그림을 두고 겹쳐 바꾼다. 내 펫 카드만 켠다) |
| `eolla/PetStore.swift` | ObservableObject 상태, 여러 친구(쉬는 친구 `resting`, 문 앞 알 `doorEgg`, 자리 셋, 친구를 바꿀 때 순간 상태 비우기, docs/feature-friends.md), iCloud 합치기(`merged`, 같은 ID의 기록을 모두 합친 뒤 자리를 정함, 키우던 친구를 잃지 않음, `resetAt`과 `removedPetIDs`, 이름은 `renamedAt`), 저장 전 먼저 온 변경 합치기(`save`, `applyMerged`), 저장 검사(`isValid`), 상태 표시(`statusTags`, `PetStatusTag`), 성장 시간, 입력, 발열, 날씨, 먹이(`feed`, `PetMeal`), Codable 저장, 바탕화면 펫만 보는 걷기 상태(`DesktopMotion`, `motion`) |
| `eolla/PetScene.swift` | 모델 JSON 해석, SceneKit 렌더링, 부위별 동작과 색, 매 프레임 자세를 계산하는 움직임(`tick`, 화면 박자에 맞춘 초당 60번: 방향 돌기, 화면 위치에 따른 방향과 스스로 고르는 시선(정면, 반대쪽, 위, 아래), 정면을 지날 때 꼬리를 몸 뒤로 넘기며 왼쪽 거울상으로 바꾸는 3D 돌기, 걸음과 달리기, 수면 중 쓰다듬으면 눈을 감고 하트로 반응하기, 걷기와 식사 뒤 앉기, 들렸다 내려앉기, 잠에서 일어나 앉기, 매달리기와 꼬리 떨어지기(도마뱀만, 모델의 `sheds`), 바닥 그림자), 입 위치에 맞춘 물그릇과 혀로 물 마시기, 관리 창 무대에서 끌어 돌려 보기(`beginSpin`, `spin(by:)`, `endSpin`: 도는 동안 거울상을 바꾸지 않고, 놓으면 관성으로 조금 더 돌다가 2.5초 뒤 가까운 쪽으로 제 방향에 돌아옴, 먹는 중과 모델이 바뀔 때는 버림), 자세 모델 캐시, PetSCNView 표면 hit test |
| `eolla/DebugPanel.swift` | 디버그 패널과 Cmd+D 명령. 개발 빌드(DEBUG)에서만 열린다(`DebugAccess.allowed`). 창(`Window` id `debug`)과 Cmd+D 메뉴는 `eollaApp`에서 `#if DEBUG` 안에 있어 Release판에는 없다(2026-11-18). 심사 빌드도 sandbox 환경이라 TestFlight판의 숨은 열기 동작은 뺐다(2026-11-17, App Store 심사 지침 2.3.1). TestFlight 설치 여부(`DebugAccess.testFlight`, 앱 영수증 종류가 ProductionSandbox이거나 AppTransaction 환경이 sandbox)는 사용 통계의 `build_channel`에만 쓴다. 440 x 600 창에 탭 넷(`debug.tab` 기억). 상태(성장 막대, 게이지, 상태 한 줄, 지금 단계 유지하기 `debugHoldGrowth`, 시간 조절, 만난 날), 동작(동작, 기분, 맥북, 꼬리), 환경(날씨, 위치 권한, 배터리, 먹이, 포만감과 수분, 돌봄 알림), 관리자(종족별 종 바로 고르기, 숨긴 바다거북 포함, 색, 문 앞 알, 특별 무늬, 설정 기본값, 유료 전부 열기 `BreedShop.debugUnlockAll`, 경계 보기). 묶음마다 이름표를 달고 버튼은 `FlowRow`로 줄을 바꾼다. 1초마다 다시 그리는 타이머는 상태 탭에 하나뿐이다 |
| `eolla/BreedShop.swift` | 유료 품종 상점(StoreKit 2). 품종마다 비소모성 상품(`dev.hidly.eolla.breed.<종>`)과 지금 있는 아홉 품종을 한 번에 여는 전체 해금 묶음(`dev.hidly.eolla.breed.all`, `bundleSpecies`, 2026-11-18), 구매, 복원, 환불 반영(`Transaction.updates`, `currentEntitlements`). 화면은 `PetShopView`다. 상점 스위치 `enabled`(코드 상수, 1.0은 `false`)와 `isOpen`(스위치나 개발 빌드의 디버그 토글 `debugShowShop`)이 상점을 보일지 정한다. 아래 "상점 스위치" 절을 본다. 개발 중에는 `eolla.storekit`을 스킴의 StoreKit Configuration으로 골라 시험한다. 시험용 가격은 털색 셋인 품종 990원, 넷인 품종 1,500원이다(2,000원을 넘기지 않는다, 사용자 결정 2026-11-14). 실제 가격은 App Store Connect에서 같은 값으로 정한다(등록 절차는 [app-store-connect-iap.md](app-store-connect-iap.md)). 스킴에 이 파일이 StoreKit Configuration으로 연결돼 있다 |
| `eolla/PetContent.swift` | 종족 데이터 읽기(`PetFamily`, 유료 품종 `product`, 식성 `diet`, 개발자 전용 숨긴 종족 `hidden`: `families`는 보이는 종족만, `allFamilies`는 전부), 음식 데이터(`PetFood`), 성장 단계(`PetStage`), 종 뽑기와 종 이름, 분류 이름 |
| `eolla/PetWeather.swift` | WeatherKit 현재 날씨 받기(`WeatherWatcher`), 날씨 분류(`PetWeather`), 위치 권한 상태(`LocationAccess`) |
| `eolla/PetUI.swift` | 화면 공통 부품: 유리 효과(`petGlass`, 관리 창이 보이지 않는 동안은 반투명 재질로 두고 창의 보임 상태는 `PetWindowVisibility`가 읽는다, EOLLA-268), 펫 무대 바탕(`PetStageBackground`), 도감과 상점 칸의 오른쪽 위 표시(`PetCardBadge`, 12pt), 폭죽(`PetFireworks`, 기본은 세 군데 44조각씩, `light`는 가운데 14조각. Canvas를 `drawingGroup`으로 Metal에서 그린다), 주요 버튼(`PetPrimaryButton`, 글자는 한 줄이고 `padding`을 주면 글자 길이만큼 넓어질 수 있다), 보조 버튼(`PetSoftButton`), 돌보기 줄(`PetCareRow`), 단계별 펫 크기(`stageFill`). 무채색이고 색은 펫에게만 있다 |
| `eolla/MenuBarIcon.swift` | 메뉴 막대 알 아이콘(보통, 금 간 알, 숨긴 동안의 빈 알껍데기, 자는 동안의 z, 새 알이 와 있으면 오른쪽 위 느낌표. 빈 알껍데기에는 없음, `PetStore.menuBarNewEgg`, EOLLA-251)을 18pt 벡터로 그리는 템플릿 이미지와 VoiceOver 설명. 가끔 하는 움직임(`MenuBarMotion`: 데굴, 움찔, 폴짝)과 숨기기, 보이기 전환(윗부분이 날아가고 다시 닫힘)의 장면 목록 |
| `eolla/PetBattery.swift` | 배터리 읽기(IOKit 전원 정보, 권한 없음). 내장 배터리의 잔량과 전원 연결. 데스크톱 Mac은 없음 |
| `eolla/LaunchAtLogin.swift` | 로그인 시 자동 실행 등록과 해제(`SMAppService.mainApp`), 시스템 상태 읽기와 로그인 항목 설정 열기 |
| `eolla/AppLanguage.swift` | 앱 언어 고르기(시스템 설정 따르기, 한국어, English, 日本語, 简体中文). 이 앱의 `AppleLanguages`에 저장하고 다시 열어 적용. `running`이 지금 화면 언어이고 rawValue가 콘텐츠 JSON의 언어 키다 |
| `eolla/PetWork.swift` | 맥북 보기 상태(`PetWork`: 치기, 빨리, 생각, 5에서 8분마다 짧게 쉬기. 기지개는 FB-21에서 뺐다)와 키 누른 횟수만 세는 `TypingMeter`(권한 없음, 어떤 키인지 모름), 맥북 규칙의 숫자. 설정의 같이 일하기(`PetPreferences.workAlong`, 기본 켜짐)를 끄면 횟수도 읽지 않는다. 설정 줄에 키 누른 횟수만 센다는 설명이 있다(EOLLA-38) |
| `eolla/PrivacyInfo.xcprivacy` | 개인정보 매니페스트. 추적 없음, 수집 데이터는 제품 상호작용, 구입 내역, 기기 ID, 대략적인 위치(분석 용도)와 충돌, 성능, 기타 진단(앱 기능 용도), 피드백의 이메일 주소와 고객 지원(앱 기능 용도, EOLLA-213). 이메일 주소, 고객 지원, 기타 진단은 사용자와 연결됨(피드백에 남긴 이메일과 묶일 수 있음), 나머지는 연결 안 함. 사유 신고 API 둘(UserDefaults `CA92.1`, 시스템 가동 시간 `35F9.1`) |
| `eolla/Resources/Fonts/Pretendard-LICENSE.txt` | Pretendard 글꼴의 SIL Open Font License 원문. 앱 번들에 같이 담는다 |
| `eolla/PetLaptop.swift` | 같이 일할 때 꺼내는 블록 맥북(바닥판, 경첩으로 여닫는 뚜껑, 빛나는 코드 줄, 얼굴을 비추는 화면 빛(방향광. 점광원은 디버그 실행의 Metal 검증에서 멈춰 쓰지 않는다), 뚜껑의 알 스티커) |
| `eolla/Resources/foods.json` | 음식 목록(이름, 간식과 마실 것, 모델 이름) |
| `eolla/Resources/food-models.json` | 음식 블록 모델 여섯(귀뚜라미, 과일 퓨레, 채소, 물그릇, 생선, 뼈 간식). `scripts/food-models.mjs`로 만든다 |
| `eolla/Resources/lizard.family.json` | 도마뱀 종족 데이터: 분류, 이름, 단계별 모델 규칙, 종 둘(볏도마뱀붙이, 목도리도마뱀)과 비중, 없앤 종을 옮기는 표(`retired`), 식성(먹는 음식과 종마다 좋아하는 음식) |
| `eolla/PetEffects.swift` | 반짝임, 비와 눈, 하트, 거품 같은 겹침 효과. 모델과 무관하게 재사용하며 클릭 판정에서 제외. 먹이 블록의 클릭 제외 마스크(`foodMask`)도 여기 둔다 |
| `eolla/DesktopPetController.swift` | 투명 NSPanel, 표면 기준 마우스 라우팅, 드래그와 화면 안 위치 보정, 놓아 둔 자리 둘레 옆으로 돌아다니기(110pt 안, 위아래 오르내리기는 2026-11-19에 뺐다), 클릭 통과는 값이 바뀔 때만 쓴다(`passThrough`) |
| `eolla/Resources/pet-models.json` | 알, 도마뱀(아기, 꼬마, 어른 두 종), 고양이(무료 셋, 유료 넷)와 강아지(무료 셋, 유료 다섯), 바다거북(개발자 전용)의 단계 셋, 앉기, 걷기, 잠, 들림(`-hold`, 바다거북 제외) 자세, 총 206개 모델(강아지 96, 고양이 84, 도마뱀과 알 17, 바다거북 9). 칸 종류 표와 이어지는 칸 묶음으로 적은 압축 형식이라 약 2.2MB다(2026-11-25, EOLLA-43, 전에는 12.3MB). 모델마다 품종 버릇(`quirk`)을 담는다. 모델마다 단계(`stage`)와 품종 털색(`coat`)을 담는다. 눈꺼풀(감은 눈) 부위 포함. 생성물이라 직접 고치지 않는다 |
| `scripts/models/build.mjs` | 펫 모델 생성 입구. 종족 파일의 앉은 모델에 걷기, 잠, 들림 자세, 감은 눈, 혀를 더해 `pet-models.json`을 쓴다 (`node scripts/models/build.mjs`) |
| `scripts/models/face.mjs` | 얼굴 공식(점 눈, 진한 볼, 감은 눈). 값 하나를 고치면 모든 종족에 반영된다 |
| `scripts/models/voxel.mjs`, `shapes.mjs` | 블록 쌓기 도구와 여러 종족이 같이 쓰는 부품(꼬리 선, 둥근 꼬리, 발, 기울기) |
| `scripts/models/poses.mjs` | 앉은 모델에서 걷기와 C자 잠 자세를 만든다(머리는 그대로 옮기고 몸통, 다리, 꼬리를 새로 쌓음). 걷는 고양이와 강아지의 품종 꼬리(`DOG_TAILS`, `breedTail`)도 여기 있다 |
| `scripts/models/species/*.mjs` | 종족 파일(`egg`, `lizard`, `cat`, `dog`, `turtle`). 새 종족은 여기에 파일을 더하고 `build.mjs`의 목록에 넣는다 |
| `scripts/models/mammal.mjs` | 네 발로 앉는 포유류 공용 몸(둥근 머리, 몸통, 앞다리 armL/armR, 뒷다리, 둥근 발). 고양이와 강아지가 같이 쓴다 |
| `eolla/Resources/cat.family.json`, `dog.family.json` | 고양이, 강아지 종족 데이터(품종, 모델 이름 규칙, 먹이) |
| `scripts/friend-rough-draft.mjs` | 코끼리, 거북이 러프 생성기(앱에는 아직 없음) |
| `scripts/models/species/turtle.mjs`, `eolla/Resources/turtle.family.json` | 사용자 개인 캐릭터 바다거북(대모거북). 숨긴 종족이라 디버그 창에서만 고른다. 쉬기, 헤엄, 잠 자세를 직접 만들고 앱은 헤엄 걸음(`gait: swim`)과 거품 버릇을 쓴다 |
| `scripts/food-models.mjs` | 음식 블록 모델 생성기 |
| `scripts/check-pet-hit-testing.swift` | 모든 모델(`PetSceneController.modelIDs`, 지금 206개)의 표면 판정, 투명 여백, 숨긴 모델, 효과와 먹이의 클릭 제외 검증 |
| `scripts/fixtures/test-turtle.family.json` | 데이터만으로 새 종족이 들어오는지 확인하는 시험용 종족(앱에는 넣지 않음) |
| `scripts/check-pet-state.swift` | 별도 임시 저장소를 쓰는 성장, 저장, 먹이, 날씨 분류, 지운 장소 기록 정리 검증 프로그램 |
| `references/pet/` | 후속 행동 이식을 위한 원본 TypeScript 참고 코드 |
| `eolla/Assets.xcassets/` | 알 모델로 만든 AppIcon, AccentColor 자리 |
| `eolla/Localizable.xcstrings` | 화면 문구의 한국어, 영어, 일본어(`ja`), 중국어 간체(`zh-Hans`) 번역 (String Catalog) |
| `eolla/InfoPlist.xcstrings` | 앱 이름, 위치 사용 이유, 저작권 번역(네 언어). 앱 이름은 모든 언어에서 "Eolla". 저작권은 한국어만 "© 2026 숨은빛청년들"이고 나머지는 "© 2026 HIDDENLIGHTYOUTH"(사용자 결정, 2026-11-18) |

1. 동기화 폴더 아래 Swift와 JSON은 프로젝트 파일을 직접 수정하지 않고 타깃에 포함한다.
2. 앱은 SwiftUI, AppKit, SceneKit과 Foundation을 사용한다. 외부 패키지는 사용 통계용 Firebase Analytics 하나이고 웹뷰는 없다.
3. `PetStore`는 시간과 시스템 입력을 기분으로 바꾼다. `PetSceneController`는 모델 ID, 색, 기분과 움직임 설정만 받는다.
4. 모든 관리 화면과 바탕화면은 같은 store를 관찰한다. 각 SceneKit 장면은 독립적이다.
5. 모델의 원본과 확장 방법은 [펫 개발 문서](pet-development.md)를 읽는다.

## 화면

관리 창의 아이템 버튼(`PetItemsView`, EOLLA-292)은 왼쪽(폭 440)에 종류 단추와 보유 아이템 카드, 오른쪽에 현재 펫의 착용 모습을 표시한다. 종류 단추 줄과 무대의 윗변, 제목 줄 버튼과 무대의 오른쪽 변이 맞는다. 종류 단추 줄은 고정이고 카드만 넘긴다.

1. 데이터: `eolla/Resources/items.json`이 종류(`categories`: 머리, 목, 몸통, 다리, 음식, 기타), 치장(`outfits`), 소모 아이템(`consumables`)을 정한다. 종류 단추는 모든 종류를 이름만으로 보이고(수는 VoiceOver로만 읽고 빈 종류는 옅은 글자), 종류가 없거나 모르는 아이템은 기타에 넣는다. "전체"는 종류마다 제목을 붙여 나눠 보인다.
2. 치장: 종류가 입는 자리다. 자리마다 하나씩 동시에 입는다(`PetRecord.worn`, 자리에서 받은 기록 id로). 같은 아이템을 또 받으면 기록과 카드가 하나 더 생긴다. 카드를 누르면 입거나 벗는다. 크기는 입은 칸에만 있어 포인터를 올리면 칸 아래에 나오는 크기가 다른 점 세 개(작게, 중간, 크게, `PetSizeDots`)로 고른다. 우클릭 메뉴의 "크기"로도 고른다.
3. 소모 아이템: 슈퍼푸드는 지급 묶음마다 카드에 남은 수를 적고 카드를 누를 때마다 하나씩 쓴다. 배고픔과 목마름을 모두 가득 채우고 먹는 모습을 보인다(`PetStore.useConsumable`, 효과 `fill-needs`). 설명은 "모든 배고픔, 목마름 해결"이다. 배부름 제한은 받지 않고 먹이를 줄 수 없을 때는 쓰지 않는다. 남은 수는 받은 묶음(`consumables`)에서 쓴 기록(`consumableUses`)을 빼서 센다. 효과마다 쓸 수 있는 조건을 먼저 보고(`PetStore.useBlock`) 맞을 때만 뺀다. 이 버전이 모르는 효과와 내용 없는 상자는 목록에서 빠진다.
4. 칸: 게임 가방처럼 네 열의 정사각형 칸(`PetItemSlot`)에 그림과 짧은 표시만 둔다. 왼쪽 아래 "사용 중", 오른쪽 아래 남은 기간의 가장 큰 단위(2일, 4시간, 30분, 만료)나 소모 아이템 수(3개)다. 무기한은 적지 않는다. 그림은 투명한 가장자리를 잘라 칸 가운데에 놓는다. 포인터를 올리면 칸 오른쪽에 설명 창(`PetItemTooltip`, 그림자 없음)이 뜬다: 이름, 종류, 사용 중이나 못 쓰는 까닭, 획득 경로, 관리자 설명(없으면 기본 설명), 기한, 사용 가능(입을 수 있는 종), 획득일, 소모 아이템은 남은 개수. 칸에는 숨기기와 지우기 버튼, 입은 칸은 아래 줄 대신 크기 점이 나온다(우클릭 메뉴와 VoiceOver 동작도 같다. VoiceOver는 칸의 값과 설명으로 같은 내용을 읽는다). 지우기는 확인을 받고 되돌릴 수 없다. 기한이 지난 아이템(남은 수가 있는 소모 아이템 포함)과 숨긴 아이템은 아래 토글을 켜야 보인다. 설명 창의 설명은 다섯 줄, 상자 확률은 여섯 줄까지이고 전체 확률은 오른쪽 클릭 "확률 보기" 창에서 본다.
5. 무대: 펫만 둔다. 머리에 쓰는 아이템이 하나라도 있으면 머리 위를 늘 비워 입고 벗을 때 펫 크기가 바뀌지 않고, 없으면 펫을 가운데에 둔다. 펫은 숨쉬기와 둘러보기 없이 가만히 앉아 있고(`PetSceneView.still`) 누르기에는 반응하지 않는다. 끌어 돌린 각도는 그대로 두고, 돌린 동안만 오른쪽 위에 되돌리기 버튼(아이콘만)이 나온다.
6. 선물함과 코드: 위쪽 선물함 버튼은 받을 선물 수를 표시한다. 받을 선물은 서버에 하루에 한 번만 묻고(`PetGiftInbox`, 켤 때, 1시간마다, 깨어날 때 24시간이 지났는지 본다) 이 Mac에 목록을 기억한다. 선물함의 새로 고침은 바로 묻는다. 새로 고침 중에도 창 크기와 줄 위치가 바뀌지 않고(단추 자리 28pt 고정), 받을 선물이 없으면 창 가운데에 "받을 선물이 없어요"를 둔다. 관리자 메시지는 선물함 줄과, 받은 뒤에는 아이템 설명 창에 아이템 종류와 상관없이 같은 말풍선(`PetGiftMessage`)으로 보인다. 메시지는 받은 기록(`PetOwnedOutfit.message`, `PetOwnedConsumable.message`)에 저장한다. 저절로 확인해 새 선물을 찾으면 "깜짝 선물이 도착했어요" 알림을 보내고(돌봄 알림 권한), 누르면 아이템 화면을 열고 하루 규칙과 상관없이 바로 다시 묻는다. 개발 빌드도 실제 서버를 쓰고, 환경 변수 `EOLLA_API_BASE`로 다른 서버를 고를 수 있다. 업데이트가 필요한 선물은 내용을 흐리게 하고 기호와 "앱 업데이트 필요" 글자를 적는다(누르면 App Store). 프로모션 코드 입력란 아래에 선물 받는 번호를 "고유 정보:"로 작게 보이고 누르면 복사한다("클립보드에 복사됨").
8. 저장: 아이템 기록(받은 치장, 소모 아이템 묶음과 쓴 기록, 지운 기록, 숨기기, 선물 받는 번호)은 펫 기록과 다른 키(`eolla.items.v1`)에 이 Mac과 iCloud 모두 따로 둔다(`SavedItems`). 아이템 세부 번호는 2이며 펫 기록은 1이다. 이전 버전 앱이 펫 기록을 통째로 올려도 아이템은 잃지 않는다. 두 기록 모두 세부 번호(`revision`)를 붙이고, 이보다 큰 기록을 만나면 1.2 이후 앱은 덮지 않고 "앱을 업데이트하면 다시 동기화합니다"를 보인다. 아이템 기록은 세부 번호를 먼저 본다(`SavedItems.read`). 이 Mac의 아이템 기록이 더 새로우면 펫은 그대로 읽고 아이템만 잠근다(`itemsLocked`). 깨진 아이템 기록은 원본을 보관하고 덮는다. 보물상자 쓴 기록은 알 id와 결과를 담아, 사라진 알을 되살리거나 상자를 돌려준다(`refundedUses`). 따로 만든 선물 번호는 모두 남긴다(`giftIDs`). 입은 것은 자리마다 바꾼 때(`PetRecord.wornAt`)로 합친다. 받은 아이템은 이 Mac에 저장된 뒤에만 받은 것으로 보고, 실패하면 선물을 남겨 다시 받게 한다(서버의 받기는 같은 기록을 다시 준다).
7. 디버그 패널의 아이템 탭에서 받기, 기록마다 기한 조정, 입기와 크기, 슈퍼푸드 개수, 선물함 확인 주기와 알림을 바꾼다.
9. 보물상자(EOLLA-295, [feature-chests.md](feature-chests.md)): 효과 `open-chest`인 소모 아이템이고 `chest` 정의가 나올 품종과 비중, 금빛 확률, 상자 색을 정한다(`PetChest`). 번들에는 특별 품종만 나오는 `rare-chest`가 있고, 관리자는 선물에 정의 전체(`definition`)를 담아 커스텀 상자를 보낸다(받은 기록에 담겨 iCloud로 옮겨 간다). 칸을 누르면 아이템 화면을 덮는 여는 화면(`PetChestOpeningView`)이 상자만 보이고, 누르면 상자가 눌리고 뚜껑 틈으로 빛이 샌다. 뚜껑이 열린 뒤 다 자란 펫이 화면 가운데로 곧게 달려와 앉고 이름이 나온다(약 2.6초, 건너뛰기 없음). 나온 알은 성장 중 자리로 가고 나온 펫이 없으면 바로 나온다. 자라는 펫이 셋이면 열지 않고 "성장하지 않은 펫의 최대 수를 초과해 보물상자를 열 수 없어요. 하나의 펫이라도 모두 성장시켜 주세요!"를 알린다. 확률은 칸 설명 창에 품종마다 적는다(`PetChestOddsList`). 모르는 종이나 털색이 든 상자는 열지 않고 업데이트를 안내한다.

| 화면 | 구현 | 설명 |
| --- | --- | --- |
| 온보딩 | `PetOnboardingView` | 펫이 없을 때의 첫 화면. 알 도착, iCloud 동기화 동의, 로그인 시 자동 실행 동의("로그인할 때 함께 시작할까요?", 직접 열게요와 자동으로 시작, 2026-11-17), 사용 통계 동의("사용 통계를 보낼까요?", 같은 모양의 보내지 않기와 보내기 버튼, 기본 단축키 없음, Firebase가 든 빌드에서만, EOLLA-38), 이름 짓기(캡슐 입력란과 주사위). 첫 알은 무료 품종만 뽑는다(`drawSpecies(allowPaid: false)`). 자동 실행은 "자동으로 시작"을 고른 사람만 시작하기를 누를 때 등록한다. 주요 버튼은 밝은 캡슐(계속, iCloud와 동기화, 자동으로 시작, 시작하기), 아래에 단계 점 다섯(Firebase가 없는 빌드는 넷). 단계마다 제목, 본문, 버튼이 차례로 나타났다가 사라지고, 알은 처음 내려앉은 뒤 끝날 때까지 남는다. 알은 창 안의 포인터 쪽으로 몸을 기울이고, 누르거나 이름을 칠 때 콩닥 뛴다. 끝나면 바탕화면에 나온 알이 한 번 콩닥한다(연출 1번, 2026-11-17). iCloud를 골랐는데 첫 기록을 아직 확인하지 못했으면 "iCloud에서 펫을 불러오는 중이에요"와 동기화 상태를 보이며 기다린다. 기존 펫이 내려오면 그 펫으로 마치고, 버튼은 "이 Mac에만"(동기화를 끄고 받음)과 "다시 시도"이며 10초 뒤 "다시 시도"가 "알 받기"로 바뀐다(EOLLA-282) |
| 관리 | `ContentView`, `LivingPetView` | 오른쪽의 현재 캐릭터는 독립적으로 움직인다. 왼쪽 위에 함께한 시간, 큰 이름(48pt), 상태 표시를 두고 왼쪽 아래에 돌봄 게이지(`PetNeedGauge`)와 돌보기 버튼을 둔다. 상태 표시는 펫이 하는 짧은 말 한 줄이다. 기호와 캡슐은 쓰지 않는다(`PetStatusTags`, 문구는 사용자가 정함, 2026-11-27, EOLLA-155). 상태가 여럿이면 우선순위 맨 앞 하나만 보인다(`statusTags`가 하나만 준다. 여러 줄로 쌓던 것은 너무 많이 떠서 같은 날 뺐다. 그 전에는 "졸림"처럼 짧은 낱말을 쉼표로 이은 한 줄이었다). 순서는 지금 하는 일이나 기분("간식 먹는 중", 배터리가 부족하면 "체력이 방전될 위기", "졸려요…", "밖에 비가 오고 있어요" 등), 배고픔("집사님, 너무 배고파요"), 목마름, 둘 다 없으면 "히히! 집사님이 저를 사랑하나 봐요!"(10분 안에 쓰다듬음)나 "오늘은 무슨 일이 생길까요?"다. 부화와 다 자람("저도 이제 어른이 되었어요!")은 밝은 글자, 나머지는 옅은 글자다. 새 알(문 앞 알)이 와 있고 자리가 있으면 오른쪽 위 버튼 줄 아래에 유리 알약이 뜬다: 그 알의 색으로 그린 알 그림, "새 알이 도착했어요", 알 받기 버튼(`newEggNotice`, EOLLA-251). 좌우 여백은 위아래와 같은 15pt이고 알 그림은 알 폭만큼만 자리를 잡는다(EOLLA-278). 누르면 확인 없이 바로 데려온다(사용자 결정 2026-11-17). 한 줄 높이라 가장 작은 창에서도 키 큰 어른 펫의 귀와 닿지 않는다. 전에는 왼쪽 아래 동작 밑에 제목과 지금 펫이 내 펫 탭에 보관된다는 두세 줄 설명이 있는 칸이었다(사용자 결정 2026-12-01로 바꿈). 자라는 펫이 세 마리면 알이 오지 않는다(EOLLA-45). 상점의 알 받기 버튼은 자리가 없으면 꺼지고 "자라는 펫이 이미 3마리예요"라고 적는다. 인사 버튼은 없고 알 깨우기는 유지한다. 위쪽 내 펫, 도감, 상점, 설정 버튼은 이름을 함께 표시한다. 이벤트 버튼과 화면은 뺐다(사용자 결정, 2026-11-18, 나중에 다시 만든다). 도움말은 뺐다(사용자 결정, 2026-11-17). 버튼 줄 맨 오른쪽에는 둥근 공유 버튼이 있어 macOS 공유 메뉴로 Eolla 홈페이지 주소(https://eolla.hidly.dev/)를 보낸다. 오른쪽 아래 구석에는 옅은 글자 링크 "공식 홈페이지"(https://eolla.hidly.dev/, 앱 언어에 맞는 주소)와 "튜토리얼"(알이면 숨김, 2026-11-27에 "튜토리얼 다시 보기"에서 줄임)을 둔다(사용자 요청 2026-11-17, EOLLA-46에서 "Eolla 소개"를 "공식 홈페이지"로 바꾸고 "개발자 소개"를 설정 맨 아래로 옮김). App Store에 새 버전이 있으면 버튼 줄 왼쪽에 금빛 기호의 "업데이트 준비됨" 버튼이 나온다(`AppUpdate`, 2026-12-01에 "새 버전 업데이트"에서 바꿈). 버튼 테두리에 금빛 빛줄기가 돈다(`UpdateShineBorder`, EOLLA-234). 창은 1000x700이 가장 작은 크기이고 그보다 크게 늘릴 수 있다(`windowResizability(.contentMinSize)`). 무대는 가장 작은 창에서 540x560이고 창을 늘리면 같은 비율로 커진다. 앱 창에는 날씨 입자를 그리지 않는다 |
| 설정 | `PetSettingsView` | 크기 슬라이더 양 끝에는 작은 발자국과 큰 발자국 기호를 둔다(사용자 요청, 2026-11-17). 크기를 바꾸면 붉은 글자의 초기화 버튼이 나온다. 함께 일하기, 날씨에 반응하기, 돌봄 알림은 기본 켜짐이다. 움직임 줄이기, 화면 캡처 시 펫 숨기기, 함께 일하기, 날씨에 반응하기의 중복 설명은 제거했다. iCloud에 백업하기, 펫을 잃어버렸어요 문구를 사용한다. 바깥 세상 카드에는 날씨에 반응하기만 있다(장소 기억하기는 EOLLA-185에서 지움). iCloud에는 지금 동기화와 오류 시 다시 시도 버튼이 있다. 권한 및 오류 안내는 유지한다. 구입 복원의 설명은 "구매 내역을 복원합니다"다. 알림 카드와 보관 카드 사이에 개인정보 카드가 있고 "사용 통계 보내기"(고르기 전에는 꺼짐이지만 설명에는 적지 않는다, `PetAnalytics`, Firebase가 든 빌드에서만, EOLLA-38)와 그 아래 "개인정보 처리방침", "이용약관" 글자 링크(https://eolla.hidly.dev/privacy/, /terms/, `PetSettingsView.privacyPolicy`, `terms`)를 둔다. 링크는 늘 보인다(App Store 심사 지침 5.1.1(i), 2026-11-17). 설명은 "앱을 켜 둔 시간, 쓰는 기능, 오류를 익명으로 Eolla 개발팀에 보냅니다."이고(권하는 말투를 뺐다, EOLLA-38), 로그인 시 자동 실행의 설명은 "Mac이 켜지면 Eolla가 자동으로 실행됩니다."다(사용자 결정, 2026-11-17). Firebase가 든 빌드에서만 보인다. 함께 일하기의 설명은 "타이핑하는 동안 펫도 노트북을 꺼내 같이 일합니다."이고, 그 밑의 작은 "개인 정보 보호에 관하여"(i 표시, `PrivacyNoteButton`)를 누르면 "키를 누른 횟수만 세며, 어떤 키를 눌렀는지는 읽지도 보내지도 않습니다."를 작은 창으로 보여 준다(2.5.14, 사용자 요청 2026-11-24). 카드 아래 붉은 글자 버튼은 "재설정"이다(`HabitatStyle.danger`, EOLLA-181). 누르면 확인 창(`PetResetSheet`)에서 "모든 펫을 재설정할까요?"와 지워지는 것을 보이고, 앱 언어의 "재설정"을 입력해야 붉은 "재설정" 버튼이 켜진다(입력란에서 Return도 됨, 취소는 Esc). 맨 아래에 앱 버전을 작게 보이고 그 아래에 옅은 글자 링크 "개발자 소개"(https://hidly.dev/, EOLLA-46에서 관리 창 오른쪽 아래에서 옮김)를 둔다. 숨은 동작은 없다. 새 버전이 있으면 그 아래에 "새 버전이 나왔어요 (버전)"과 업데이트 링크를 둔다. |
| 도감 | `PetCollectionView`, `SpeciesCard` | 세 열의 캐릭터 카드. 알이 아닌 모든 내 펫(나온 펫, 쉬는 펫, 다 자란 펫)이 오르고 칸에는 그 종에서 나온 펫이나 가장 최근에 나온 펫을 지금 단계 모습으로 그린다(`PetStore.dexPets`, EOLLA-26). 만난 종과 미발견 종의 그림자 모두 움직이지 않는 그림(`PetPortrait`)이고 털색 동그라미로 그 종의 다른 색 펫을 넘겨 본다(EOLLA-39, [feature-coat-browsing.md](feature-coat-browsing.md)). 종, 이름, 만난 날짜와 사용 중 표시를 유지한다. 몇 번 만났는지 숫자 대신 날짜 아래에 털색 점을 둔다(사용자 의견, 2026-11-17). 위쪽의 진행 별과 "n / 17종"은 뺐다. 제목 줄 오른쪽 끝에 옅은 글자와 꺾쇠의 "확률에 관하여" 링크(EOLLA-233, 전에는 맨 아래 가운데)(칸의 "상점" 링크와 같은 모양)가 있고, 누르면 도감 안에서 새 알 확률 화면(`PetOddsView`)으로 바뀐다(사용자 요청, 2026-11-18. 예전의 맨 아래 안내 글을 대신한다. 처음의 색 막대와 큰 숫자 카드는 시끄럽다는 의견으로 설정과 같은 무채색 묶음 목록으로 바꿨다). 확률 화면은 품종, 색상, 무늬 순서의 묶음 셋이고 줄마다 이름, 설명, 오른쪽 끝 확률이다: 일반 품종 97%와 특별 품종 3%, 실제 색상 80%와 특별한 색 20%, 금빛 특별 무늬 5%. 품종마다(아홉 각 0.33%)와 색마다(다섯 각 4%, 이름 앞 작은 색 점)의 세부 확률은 "품종별 확률", "색별 확률" 줄을 눌러야 펼쳐진다(접어 둠, 사용자 요청 2026-11-18). 맨 아래 안내 문장("새 알은 무료입니다…")은 2026-11-27에 뺐다(사용자 결정, EOLLA-155). 숫자는 코드 값(`PetFamily.paidChance`, `PetRecord.rareOdds`)과 유료 품종 수에서 계산해 따로 고칠 곳이 없다. 그 종의 실제 털색마다 동그라미 하나이고 만난 색은 그 색으로 채우고 못 만난 색은 빈 테두리다. 포인터를 올리면 색 이름이 보이고, 누르면 그 색 펫이 칸에 보인다(`PetCoatPicker`). 칸 번호(12pt), 사용 중 표시(`PetCardBadge`), 유료 돈 기호(22pt)를 키웠다. 미발견 종은 그림자다. 아직 만나지 못한 유료 품종은 그림자에 이름을 적고, 오른쪽 위에 금빛 돈 기호(원화 지역은 원, 그 밖은 달러), 이름 아래에 글자와 꺾쇠뿐인 "상점" 링크를 둔다(사고 받는 일은 상점이 맡는다). 밤하늘 배경과 색 번짐은 제거했다 |
| 상점 | `PetShopView`, `ShopCard` | 맨 위에 전체 해금 묶음 칸("모든 품종 한 번에", 가격 버튼)을 둔다. 가격을 받았고 아홉 품종을 다 갖지 않았을 때만 보인다. 유료 품종이 있는 종족마다 세 열의 칸. 아기, 꼬마, 어른 그림(`PetPortrait`, 단계가 클수록 크게)을 겹쳐 두고 아기, 꼬마, 어른을 2초씩 차례로 짧은(0.2초) 전환으로 바꿔 자라는 모습을 보여 주고, 모든 칸이 같은 순간에 함께 바뀐다(흐림 전환은 잔상, 사라진 뒤 나타나기는 깜빡임, 칸마다 어긋남은 화면이 어수선해 뺐다. 사용자 의견 2026-11-18). 왼쪽 위 알약에 지금 단계, 그림 아래 점 셋. 한 바퀴마다 다음 털색으로 바뀌고 이름 아래 털색 동그라미를 누르면 그 색에 멈춰 그 색으로 알을 받는다(고르지 않으면 무작위, 사용자 요청 2026-11-18). 동작 줄이기나 앱이 뒤에 있으면 어른에 멈춘다 이름만 적는다(털색 수는 뺐다). 사지 않은 품종은 가격만 적힌 버튼, 산 품종은 금빛 "알 받기"(자리가 없으면 꺼짐)와 오른쪽 위 "구매함" 표시(`PetCardBadge`)다. 사면 색 블록 폭죽이 터지고(`PetFireworks`, 움직임 줄이기에서는 없음) 자리가 있으면 알을 받을지 묻는다. 위에 구입 복원, 상점을 불러오지 못하면 안내와 다시 시도를 둔다. 가격을 받지 못한 동안은 "구입할 수 없음"으로 버튼이 꺼진다(옅은 바탕에 회색 글자). 안내 글과 우리 집 자리 수는 두지 않는다(사용자 결정) |
| 피드백 | `PetFeedbackView` | 첫 화면 오른쪽 아래 글자 링크 "피드백"(공식 홈페이지 옆), 설정의 "피드백" 카드, 메뉴 막대의 "피드백 보내기"로 연다(EOLLA-213). 입력란, 처리 결과 메일 선택(처음 꺼짐), 함께 전송되는 정보 목록을 보여 주고, 전송을 누르면 바로 감사 화면으로 넘어간 뒤 뒤에서 보낸다(낙관적 처리). 닫으면 연 곳(설정이나 첫 화면)으로 돌아간다. [feature-feedback.md](feature-feedback.md) |
| 튜토리얼 | `PetGuideView` | 관리 창 전체를 어둡게 덮는 카드(EOLLA-46). 아래 [튜토리얼](#튜토리얼-eolla-46) 절 |
| 메뉴 막대 | `PetMenuView` | macOS 기본 메뉴. 맨 위에 Eolla 열기, 새 버전이 있으면 그 바로 아래에 아래 화살표 기호와 "새 버전 사용 가능"(누르면 App Store, EOLLA-273, 2026-12-03에 맨 위의 "새 버전 (버전) 업데이트"에서 옮기고 바꿈. 메뉴를 열면 처음 눈이 가는 자리라서), 잠시 숨기기(숨긴 뒤 다시 보이기), 간식 주기, 물 주기, "날씨에 반응하기" 체크 항목(설정의 같은 토글과 같은 값, 펫이 없으면 꺼짐, EOLLA-290), 피드백 보내기(EOLLA-213, 펫이 없으면 꺼짐), 종료를 제공한다. 펫 바꾸기와 새 알은 메뉴 막대에 두지 않고 관리 창(내 펫, 첫 화면 새 알 칸)에서만 한다(2026-11-17). 간식은 종별 음식 하위 메뉴다. 알, 먹는 중, 펫이 숨어 있을 때는 먹이를 비활성화한다(`PetStore.canFeed`). 별도 3D 장면을 만들지 않는다 |

모든 화면의 손쉬운 사용 대응(VoiceOver 이름과 동작, 음성 명령 이름, 대비)은 [accessibility.md](accessibility.md)에 모아 둔다.

관리 화면은 기존 흑연색 배경과 Pretendard를 사용한다. 앱이 영어로 보일 때는 Pretendard 대신 Apple 기본 글꼴(San Francisco)을 쓰고 자간은 글꼴에 맡긴다(`PetFont.system`, 사용자 결정 2026-11-17). 일본어와 중국어도 Pretendard에 가나와 한자가 없어 기본 글꼴을 쓴다. 줄 높이 150%는 같다. 이름이 있는 탐색 버튼과 돌보기 버튼에는 macOS 26의 유리 효과를 사용하고 macOS 15에서는 반투명 재질로 대신한다. 메뉴 막대 메뉴는 시스템 외형을 따른다.

관리 화면의 `LivingPetView`는 종, 색, 성장 단계만 공유하고 일시적인 기분과 걷기, 들기, 먹기, 맥북 동작은 공유하지 않는다. 부화는 같은 실제 기록을 따른다. 앱이 비활성화되거나 다른 페이지에 가려지면 장면과 독립 동작 작업을 멈춘다. 관리 창의 날씨 입자(`WindowWeather`)와 버튼 강수 장식은 버벅임 때문에 제거했다. 저절로 폴짝 뛰던 동작도 뺐고, 가만히 숨 쉬고 둘러보다가 2에서 34초(평균 18초)마다 하품, 혀 날름, 기지개, 품종 버릇 가운데 하나를 한다(바탕화면은 15에서 115초). 반대쪽으로 돌아서는 시선은 쓰지 않는다. 누르면 반짝임과 함께 한 번 폴짝 뛴다. 4초 안에 다시 누르면 갸웃, 그다음부터는 깜빡이며 살짝 돌아앉는다(바탕화면과 같은 `greetLevel`). 관리 화면 무대만 4배 안티앨리어싱(`crisp`)이다.

## 튜토리얼 (EOLLA-46)

쓰다듬기처럼 해 보지 않으면 모르는 조작을 관리 창에서 한 번 알려 준다(사용자 요청, 2026-11-25). macOS만 있고 Windows는 아직 없다([feature-windows.md](feature-windows.md)).

1. 언제 뜨나: 지금 펫이 알이 아니고 `PetPreferences.guideSeen`이 `true`가 아니면 뜬다(`PetStore.guideDue`). 1초 tick(`checkGuide`)이 본다. 막 깨어난 아기(`hatchedAt` 15초 안)는 깬 뒤 4.5초에, 그 밖에는 조건이 맞은 지 1.5초 뒤에 띄운다. 그래서 알이 깨는 순간과, 이 기능이 생긴 버전으로 업데이트한 뒤 알이 아닌 펫으로 처음 켤 때 뜬다. 알, 첫 만남 화면, 저장소를 읽지 못한 때(`canPersist` 거짓)에는 뜨지 않는다.
2. 띄우기(`beginGuide`): 펼쳐 둔 화면(`homePage`)을 닫고, 관리 창이 닫혀 있으면 연다(`PetStore.showHome`, `AppDelegate.showHome(from: "guide")`). 그동안 바탕화면 펫은 숨는다(`PetStore.desktopShown`, `DesktopPetController.sync`). `visible` 설정은 건드리지 않아 끝나면 그대로 다시 나온다. 관리 창 무대의 `LivingPetView`는 멈춘다.
3. 끝내기(`endGuide`): 끝까지 했든 건너뛰었든(건너뛰기, Esc, 창 닫기) `guideSeen`을 `true`로 남기고 저장한다. 설정이라 iCloud를 합칠 때는 이 Mac의 값이 남는다(`merged`). 다시 보려면 관리 창 오른쪽 아래 "튜토리얼"를 누른다.
4. 화면: 검은 막(62%) 위의 652pt 카드(좌우 여백 48, 위 40, 아래 36). 위쪽 단계 표시(12pt 작은 점 다섯, 숫자와 연결선 없음. 지금 단계는 옅은 테두리, 마치면 안이 차고 체크가 그려짐), 제목, 한 줄 설명, 556x250 무대, 아래 버튼 줄(왼쪽 건너뛰기, 오른쪽 다음). 글자를 줄이고 여백을 넓혀 달라는 사용자 의견(2026-11-25)으로 설명은 짧은 한 문장이고, 문구는 사용자가 정했다. 첫 카드는 제목 "튜토리얼", 설명 "{이름}을(를) 다루는 방법을 직접 따라하며 배워볼까요?", 버튼 시작하기다. 이름이 들어가는 설명은 `GuideStep.detail(name:)`이 언어마다 짓고 한국어는 받침에 맞춰 조사를 고른다(`PetStore.hasBatchim`).
5. 가짜 커서는 화살표나 마우스 그림 없이 유리 렌즈 같은 동그라미 하나다(`GuideCursor`, 28pt, 사용자 결정 2026-11-25). 옅은 빛이 도는 안쪽, 왼쪽 위에서 빛을 받는 테두리와 반사광, 가운데 작은 흰 점, 은은한 바깥 빛이 있고, 누르면 통통 튀듯 0.82배로 줄며 가운데 점이 빛난다. 끌기에서는 머리 위(목덜미)에 있다.
   단계(`GuideStep`): 클릭하여 인사하기(실제로 누르면 마침, 가짜 커서가 누를 때마다 가운데에서 빛이 번쩍하고 흰 고리 둘이 어긋나 퍼지며 사라진다(`ClickRipple`). 우클릭 단계는 같은 물결이 금빛이다), 쓰다듬기(실제로 쓰다듬으면 마침, 커서가 좌우로 샥샥 오감), 끌어서 옮기기(커서가 목덜미를 잡아 들면 바탕화면과 같은 들림 자세(`PetMood.held`)로 매달려 버둥거리고, 잠깐 버둥댄 뒤 좌우로 옮겨져 내려앉는 연출. 들린 동안은 말풍선을 숨긴다. 다음 버튼), 밥과 물 주기(우클릭 메뉴를 열면 마침, 가짜 커서가 눌리며 금빛 물결이 퍼짐), 배고픔과 목마름(생각 풍선과 시무룩한 모습을 직접 보여 줌. 무대 장면은 `briskThoughts`라 풍선이 곧바로 뜨고 2.2초마다 쉬지 않고 고기와 물방울을 번갈아 보인다. 다음 버튼), 마무리("이제 시작해볼까요?", 설명 없음, 끝내기). 펫은 발아래 말풍선(꼬리가 위를 향함, `SpeechBubble(tailUp:)`)으로 단계의 말("저를 쓰다듬어 주세요" 등)을 한다. 끌기 연출에서는 말풍선도 펫과 함께 옮겨진다.
6. 무대의 펫은 `PetSceneView`(바탕화면 조작 없음, `displayOnly`)이고 저장소의 실제 상태를 따른다: 누르면 `PetStore.greet`, 좌우로 문지르면 `PetStore.rub`(무대 위의 커서, `onContinuousHover`), 우클릭은 바탕화면과 같은 메뉴(`PetContextMenu`)다. 간식을 주면 실제로 먹고 게이지가 찬다(`feed`, 무대에서 끝나면 `finishMealOffDesktop`). 숨겨 둔 펫도 튜토리얼 동안은 먹이고 쓰다듬을 수 있다(`PetStore.petShown`). 졸거나 자는 시간이어도 무대에서는 깨어 있는 모습이다.
7. 실제 조작은 `PetStore.guideEvent`(인사, 쓰다듬기)로 화면에 알린다. 단계를 마치면 펫 둘레에서 작은 폭죽(`PetFireworks(light:)`, 한 번에 14조각, 1초)이 터지고 체크가 그려지며, 펫이 "좋아요!", "잘했어요!", "헤헤, 좋아요" 가운데 하나를 말하고 폴짝 뛴다(`guideHop`). 1.3초 뒤 다음 단계로 넘어간다. 다음 버튼으로 넘겨도 같다. 밥과 물 주기에서 먹이를 줬으면 다 먹을 때까지 기다렸다 넘어간다(먹는 채로 넘어가면 배고픔 단계가 한참 비어 보였다).
8. 손쉬운 사용: 카드는 모달(`isModal`)이고 뒤 화면은 VoiceOver에서 숨긴다. 단계가 바뀌면 제목과 설명을, 마치면 "좋아요, 다음 단계"를 읽는다. 마우스로 하는 단계에도 다음 버튼이 있다(Return). 건너뛰기는 Esc다. 움직임 줄이기에서는 커서 연출, 끌기 연출, 폭죽이 없고 체크는 바로 나타난다.
9. 디버그 창 동작 탭: "튜토리얼"은 본 기록과 상관없이 바로 띄우고, "튜토리얼 기록 지우기"는 `guideSeen`을 비워 1.5초 뒤 저절로 뜨게 한다.

## 앱 수명

앱을 굳이 보고 있을 필요가 없고 조작은 메뉴 막대에서 다 되므로, 창은 처음에만 보여 주고 그 뒤로는 앱이 꺼진 것처럼 물러난다(사용자 결정, 2026-11-12). 실제로는 계속 돌고 있다.

1. 앱은 Dock 아이콘 없이 시작한다(`INFOPLIST_KEY_LSUIElement`). 펫이 없는 첫 실행에만 보통 앱으로 바꾸고 온보딩 창을 띄운다(`defaultLaunchBehavior`). 펫이 있으면 창 없이 메뉴 막대와 바탕화면 펫만 뜬다. 지난번에 열려 있던 창도 되살리지 않는다(`restorationBehavior(.disabled)`).
2. 관리 창(또는 Debug 창)이 열려 있는 동안에만 Dock과 앱 전환기에 나타난다. 창을 모두 닫으면 Dock에서 사라진다. `AppDelegate.updatePolicy`가 창이 key가 되거나 닫힐 때 `NSApp.setActivationPolicy`를 `.regular`와 `.accessory` 사이에서 바꾼다. 바탕화면 펫(NSPanel)과 메뉴 막대 창은 세지 않는다.
3. 창을 다시 여는 길은 둘이다. 메뉴 막대의 Eolla 열기, 그리고 켜져 있는 앱을 Finder나 Spotlight에서 다시 실행하기(`applicationShouldHandleReopen`). 둘 다 `AppDelegate.showHome`으로 간다.
4. Cmd+Q는 macOS 표준대로 앱을 끝낸다(App Store 심사 대비, 2026-11-13). 창만 닫고 메뉴 막대에 남기려면 Cmd+W, 닫기 버튼, 앱 메뉴의 "메뉴 막대로 보내기"(단축키 없음)를 쓴다. 메뉴 막대의 종료도 앱을 끝낸다.
5. `PetStore`는 `AppDelegate`가 가진다. 창이 뜨지 않아도 실행 직후 바탕화면 펫을 만들어야 하기 때문이다. 창을 여는 동작(`openWindow`)은 늘 살아 있는 메뉴 막대 아이콘 화면(`MenuBarLabel`)이 `AppDelegate.openHome`에 넘겨 둔다.

6. 설정의 로그인 카드에서 로그인 시 자동 실행을 켜거나 끈다(`LaunchAtLogin`, `SMAppService.mainApp`). 사용자가 고르기 전에는 등록하지 않는다. 첫 실행에는 온보딩의 "로그인할 때 함께 시작할까요?"에서 "자동으로 시작"을 고른 사람만 등록한다(App Store 심사 지침 2.4.5(iii), 사용자 결정 2026-11-17). 예전에는 첫 실행에 저절로 등록했고(`configureDefault`, `eolla.launchAtLogin.configured`) 이 코드는 지웠다. 이미 등록한 사람은 그대로 둔다. 실패 안내는 공유 인스턴스로 설정 화면에 전달하며 사용자가 토글로 다시 시도할 수 있다. 이미 등록됐거나 승인 대기 중이면 그대로 둔다. 펫이 있으면 기존처럼 관리 창 없이 시작한다. 자동 실행의 켜짐 여부는 별도로 저장하거나 iCloud로 동기화하지 않고 시스템 상태를 읽는다. 설정 화면을 열거나 앱이 다시 활성화되면 갱신한다. 승인 대기 상태에서는 토글을 켠 채 승인 안내와 로그인 항목 열기 버튼을 표시하며, 등록이나 해제 실패 시 실제 상태와 오류 안내를 표시한다. 별도 helper와 entitlement는 필요 없다.

## 상태와 저장

1. 온보딩의 분양 받기 버튼으로 무작위 종의 알을 입양한다. 자라는 펫은 셋까지 두고 내 펫 화면에서 바꿔 데리고 나온다([feature-friends.md](feature-friends.md)). 설정의 재설정으로 다 자란 펫과 도감까지 모든 펫 기록을 지우고 온보딩부터 다시 시작할 수 있다(EOLLA-181). 설정과 동의, 산 품종은 남는다. 이름도 무작위로 정해지며 메인 화면에서 사용자가 바꿀 수 있다. 알, 아기, 꼬마, 어른 네 단계(`PetStage`)를 실행 누적 시간으로 선택한다. 알은 30분에서 멈춰 느낌표를 띄우고, 사용자가 누르면 부화한다(`PetRecord.hatched`).
2. 앱이 켜져 있으면 숨겨도 자란다. 시스템 잠자기와 앱 종료 시간은 제외한다.
3. `SavedHabitat` 버전 1을 `UserDefaults`의 `eolla.habitat.v1`에 JSON Data로 저장한다. 같은 데이터를 iCloud 키 값 저장소(`NSUbiquitousKeyValueStore`)에도 올린다. 사용자가 온보딩이나 설정에서 iCloud 보관에 동의한 경우에만 동작한다(`PetPreferences.cloudSync`). 동의하지 않았거나 Mac에 iCloud 계정이 없으면 이 Mac에만 저장한다. 앱 안의 로그인 화면은 없다.
4. 1분 간격과 입양, 설정 변경, 잠자기, 정상 종료 시 저장한다. 손상 데이터를 읽으면 덮어쓰지 않고 안내한다.
5. 새 알(문 앞 알)은 자리가 있을 때 받는다. 자리가 꽉 차 있으면 오지 않고, 기다리던 알도 자리가 차면 지나간다(EOLLA-45). 종은 `PetContent.drawSpecies`가 정한다: 3% 확률로 유료 품종(첫 알 제외), 아니면 못 만난 무료 종이 남은 종족 가운데 하나를 같은 확률로 고르고 그 안에서 못 만난 종을 비중대로 뽑는다. 모두 만난 뒤에는 모든 종족에서 고른다.
6. 저장 포맷, 성장 경계, 색 슬롯, 관절과 검증 명령은 [펫 개발 문서](pet-development.md)에 상세히 기록한다.

## 성능

하루 종일 켜 두는 앱이라 가만히 있을 때의 비용을 줄인다.

1. 성장 시간은 매초 늘지만 `@Published` 값에는 매초 쓰지 않는다. `PetStore`가 따로 모았다가(`pendingGrowth`) 화면이 달라지는 경계(알의 금 15분과 25분, 단계 시작, 자라는 순간이 끝나는 30분 뒤)를 넘을 때와 저장할 때(1분마다, 2026-11-17에 15초에서 늘림)만 기록에 옮긴다(`flushGrowth`). 그래서 평소에는 모든 화면이 1분에 한 번만 다시 그려진다. 시간대 문구와 배부름 표시도 이 박자로 바뀐다. 친구가 바뀌는 동작(분양, 다시 시작, iCloud 합치기, 디버그 시간 조절)은 먼저 옮기고 시작한다.
2. 값이 같으면 `@Published`에 다시 쓰지 않는다(`greeting`, `mood`, `walking`). 같은 값을 써도 화면이 다시 그려지기 때문이다.
3. 관리 창에서 설정, 도감, 상점, 내 펫을 펼치면 뒤에 가려진 펫 장면을 멈춘다(`PetSceneView.paused`, `PetSceneController.pause`). 장면의 동작과 프레임 구동이 모두 쉰다.
4. 자거나 조는 동안(`asleep`, `sleepy`)은 초당 15장, 가만히 쉬거나 생각하거나 기지개 켤 때는 바탕화면 펫은 30장(관리 창 무대와 첫 만남 알은 가까이 크게 보여 60장)으로 그린다. 놓은 직후 착지, 펫 바꾸기, 축하, 부화, 콩닥, 쉬는 동안의 하품과 혀와 기지개, 떨림, 몸이 크게 도는 시선(0.2라디안 넘게), 기분이 바뀐 뒤 자세 맞추기, 자다 뒤척임은 잠깐(`boost`), 들기, 걷기, 먹기, 인사, 쓰다듬기, 버릇, 첫 만남 알의 기울기는 하는 동안 최대 60장으로 그린다. 쓰다듬는 동안과 boost 동안에는 수면 프레임 제한을 풀고(EOLLA-207), 들고 끌 때는 화면 최대 주사율로 그린다(`refreshFrameRate`, `applyFrameRate`, `displayRate`). 하루 종일 켜 두는 앱이라 2026-11-17에 쉬는 동안을 60에서 30장, 자는 동안을 30에서 15장으로 낮췄다. 비와 눈이 내리는 동안(`shownWeather`)은 자거나 졸아도 15장으로 낮추지 않고 쉬는 박자(바탕화면 펫 30장)로 그린다. 15장에서는 빗줄기가 뚝뚝 끊겨 보였다(2026-11-24, EOLLA-25). 노트북으로 타자 치는 동안(`liveWork`가 `typing`이나 `fast`)은 전원 연결 60장, 배터리 40장(화면 주사율이 40으로 나뉘지 않으면 30장), 저전력 모드 30장이다(2026-12-01, EOLLA-250).
4-1. 1초 타이머(`PetStore.tick`)는 RunLoop common 모드에서 돈다. 메뉴 막대 메뉴나 오른쪽 클릭 메뉴를 여는 동안에도 멈추지 않아 성장 시간이 빠지지 않는다. 저장은 1분마다(전에는 15초), 잠자기와 종료 때는 바로 한다. 관리 창이 모두 닫히면 도감과 상점이 풀어 둔 모델과 꼭짓점 캐시를 지금 펫 모델만 남기고 비운다(`PetSceneController.trimCaches`).
4-2. iCloud 올리기 보호(`cloudReady`, `cloudBlocked`, `lastCloudData`): 새 Mac에서 첫 내려받기가 끝나기 전에는 올리지 않는다(원격 기록을 한 번 봤거나, 첫 내려받기 알림이 왔거나, 이 Mac이 이 iCloud 계정으로 전에 올렸거나, 10분이 지나야 올린다). 펫도 재설정 기록도 없는 첫 실행은 원격 기록을 봤거나 첫 내려받기를 확인했을 때(온보딩의 "알 받기"로 건너뛴 경우 포함)만 올린다(EOLLA-282). 앱이 꺼진 동안 계정이 바뀐 것은 실행할 때 계정 표시(`ubiquityIdentityToken`)를 견주어 알아챈다. 원격 기록이 새 버전 앱의 것(버전이 더 높거나 모르는 종)이면 덮지 않고 올리기를 멈추고 설정의 동기화 줄에 알린다. 아예 깨진 기록은 원본을 이 Mac에 보관(`eolla.cloud.unreadable`)한 뒤 덮는다. 오프라인인 새 Mac에서 10분이 지나면 새 기록이 먼저 올라갈 수 있는 위험은 남아 있다(예전 Mac이 남아 있으면 합치기가 되살린다). 저장 JSON은 키를 정렬해 같은 내용이면 다시 올리지 않는다. 점검은 `check-pet-state.swift` "cloud upload guard"(가짜 iCloud 저장소).
4-3. 관리 창 무대(`LivingPetView`)는 앱이 앞에 있을 때만 움직이고 다른 앱을 쓰는 동안은 그 자세로 멈춘다(`appearsActive`). 바탕화면 펫은 2배 안티앨리어싱으로 그린다(4배와 그려서 비교해 차이가 보이지 않았다). 돌아다니는 동안 창은 정수 pt 자리가 바뀔 때만 옮긴다(`moveWhileWalking`). 창 서버는 창을 정수 pt에만 놓으므로(0.5pt를 주어도 맞춘다) 걷는 자리의 남은 소수는 장면이 펫을 옆으로 옮겨 그린다(`walkNudge`, `PetSceneController.tick`, EOLLA-206). 마우스 판정용 1초 타이머는 움직임 줄이기일 때만 일한다. 돌봄 알림 연결은 앱이 시작될 때 한다(`PetCareNotifications.attach`). 알림을 눌러 앱이 켜질 때 창 열기가 아직 준비되지 않았으면 미뤄 두었다가 메뉴 막대 아이콘이 뜰 때 연다(`homePending`).
5. 모델은 이름으로 바로 찾는다(`PetSceneController.model`, `hasModel`). 말풍선 자리(`headroom`)는 모델마다 한 번만 계산한다.
6. 만난 친구들의 펫은 멈춘 장면이고(움직임 줄이기와 같은 경로), 별은 한 번만 그린 뒤 투명도만 바꾼다.
7. 바탕화면 펫의 표면 판정(`containsPet`)은 장면을 잠그고 블록을 훑어서 펫의 움직임을 한 박자씩 늦춘다. 커서가 창 안에 있을 때만 하고, 실제 커서가 움직이면 초당 30번까지, 커서는 가만히 있고 펫 창만 움직이면 초당 12번까지, 둘 다 가만히 있으면 1초에 한 번만 한다(`refreshMouseRouting`). 내려놓은 직후 0.35초는 쉬고, 놓는 순간에도 판정하지 않는다(커서가 펫 위에 있으므로 입력만 계속 받는다). 내려놓은 자리의 저장과 화면 갱신도 0.6초 뒤로 미룬다(`pendingAnchor`, `commitAnchor`). 매 프레임 하던 때에는 내려놓은 뒤(커서가 늘 펫 위에 있다) 움직임이 계속 끊겨 보였다.
8. 메뉴 막대 아이콘 화면(`MenuBarLabel`)은 store를 직접 관찰하지 않고 아이콘 종류가 달라질 때와 가끔 하는 움직임(1초 안팎, 초당 30장) 동안만 다시 그린다. 움직임 장면은 한 번 그린 뒤 기억해 둔다. 인사 뒤 폴짝은 바탕화면 펫이 뛰기를 마친 0.9초 뒤에 한다. 관찰하면 기분이 바뀔 때마다(들기, 놓기, 인사) 메뉴 막대 아이콘을 다시 그린다.
9. 모델의 앞뒤 끝, 그림자 크기, 목 위치는 모델마다 한 번만 잰다(`PetSceneController.shape`). 자세가 바뀔 때마다 블록 수천 개를 다시 훑지 않는다.
10. 돌아다니기 창 이동은 별도 30 Hz 타이머 대신 장면의 display link에서 발 동작과 함께 갱신한다(`PetSceneController.tick`, `DesktopPetController.advanceWandering`). 숨김과 움직임 줄이기에서는 중단한다. 한 프레임의 노드 변경은 암시적 애니메이션이 없는 SceneKit 트랜잭션으로 묶는다.
11. 모델의 블록 도형은 앱 전체에서 한 번만 만든다(`PetSceneController.meshes`). 부위마다 블록 꼭짓점을 직접 계산해 색 역할별 면 묶음으로 합치고, 장면은 그 꼭짓점 데이터를 나눠 쓰며 제 재질만 끼운다. 전에는 장면마다 SCNBox 천여 개를 쌓아 `flattenedClone`으로 합쳐서 도감을 열 때마다 칸 수만큼 되풀이했다(어른 모델 18개 기준 첫 진입 440ms에서 81ms, 다시 열 때 240ms에서 27ms). 한 번 만든 도형은 앱이 꺼질 때까지 기억한다.
12. 도감과 상점은 움직이는 장면을 쓰지 않는다(사용자 결정). 장면 여럿을 한꺼번에 움직이면 끊겨서, 칸마다 한 번 그린 그림(`PetPortrait`)을 보여 준다. 그림은 화면 전환이 끝난 뒤 칸 순서대로 그린다. `NSCache`에 비용 한도 32 MiB와 개수 한도 64를 설정하며, 메모리 압박이나 한도에 따라 버린 그림은 다시 만든다. 한도는 캐시의 축출 기준이며 전체 프로세스 메모리 상한은 아니다. 화면에 표시 중인 그림은 해당 뷰가 유지한다. 하나의 `SCNRenderer`를 재사용하고 그림을 만든 직후 장면과 카메라 참조를 해제한다. 모델과 색이 바뀌면 이전 그림을 표시하지 않는다. 움직이는 장면은 바탕화면과 관리 화면 무대 둘뿐이다. 도감은 화면 갱신마다 `dexPets`(모든 펫을 합쳐 정렬)를 한 번만 읽어 종족과 종으로 묶는다(`PetCollectionView.DexKey`, 2026-11-27, EOLLA-186). 전에는 종족마다 다시 읽어 정렬하고 종마다 그 목록을 다시 훑었다. 각 종 안의 순서(나온 펫 먼저, 그다음 최근에 나온 순서)는 그대로다.

13. 장면의 Metal 레이어는 화면 주사율 동기화를 기다리지 않는다(`PetSCNView.refreshPlaying`, `displaySyncEnabled = false`). 바탕화면 펫과 관리 창 무대가 함께 그려지면 렌더 스레드가 다음 drawable을 기다리며 SceneKit 잠금을 쥐고, 프레임마다 자세를 쓰는 메인 스레드(`tick`의 `SCNTransaction.commit`)가 그 잠금을 기다렸다. `sample`로 5초씩 잰 결과 메인 스레드의 잠금 대기가 고치기 전 6에서 60%, 고친 뒤 0에서 0.3%다(2026-11-14). 그리는 박자는 그대로 display link가 정한다.

14. 바탕화면 입력 검사는 기존 display link와 전역 마우스 이벤트에서 갱신한다. 별도 타이머는 멈춘 장면을 위해 초당 한 번만 실행한다. 표면 검사 빈도 제한은 유지한다. 화면 없는 검증용 장면도 일시 정지하면 타이머를 쉬게 하고, 해제 시 무효화한다.
15. 성장과 돌봄은 `flushGrowth`에서 친구 기록에 한 번에 반영한다. 마지막으로 로컬에 저장한 `SavedHabitat`과 같으면 반복 인코딩과 쓰기를 생략한다. iCloud 전송 요청과 변경 직후 저장은 유지한다. 1초 상태 타이머에는 0.1초 허용 오차를 주며 별도 Task를 생성하지 않는다. 저장할 때 사용 통계에 설정 확인(2초 뒤 사용자 속성 다시 계산)을 맡기는 것은 설정(`PetPreferences`)이 지난번과 다를 때만 한다(`analyticsPreferences`, 2026-11-27, EOLLA-188). 전에는 1분 자동 저장마다 맡겨서, 1분마다 도는 `PetAnalytics.sample`과 합쳐 속성을 1분에 두 번 계산했다.
16. 날씨는 동시에 한 요청만 실행한다. 기능을 끄거나 권한이 거부되면 요청을 취소하고 늦은 응답은 무시한다. 날씨 타이머에 60초 허용 오차를 두어 시스템이 깨우기를 모을 수 있게 한다. 날씨는 화면이 잠겼거나 꺼졌거나 시스템이 잠든 동안 차례를 미룬다(성능 33번).
17. 매 프레임 묻는 모델 성질(걷기, 잠, 헤엄, 꼬리 떨어짐)은 자세 모델이 바뀔 때 한 번만 정해 둔다(`PetSceneController.key`의 `didSet`, `keyIsWalk` 등). 전에는 `tick`마다 문자열 끝을 비교하고 모델 사전을 찾았다.
18. 돌아다니기 검사(`advanceWandering`)는 값싼 조건부터 보고, 걷기 자세가 있는지는 모델 이름이 바뀔 때만 다시 찾는다(`walkable`). 종족과 음식은 사전으로 찾는다(`PetContent.family`, `family(of:)`, `PetFood.find`). 시스템의 동작 줄이기 값은 기억해 두고 시스템 설정이 바뀔 때만 다시 읽으며, 바뀌면 바로 화면에 반영한다(`PetStore.systemReducesMotion`).
19. 몸 둘레를 잴 때 배열을 만들지 않고 끝 값만 모은다(`worldBounds`).
20. 달릴 때 뒤로 날리는 블록(초당 14개)은 무늬색, 배색 도형 하나씩을 같이 쓰고 크기는 노드 배율로 정한다(`trailBoxes`). 전에는 블록마다 도형과 재질을 새로 만들었다.
21. 장면의 디버그 표시(`debugOptions`)는 값이 바뀔 때만 쓴다. SwiftUI가 바탕화면 펫을 다시 그릴 때마다 같은 값을 다시 넣었다.
22. 상점 상품 조회가 겹치면 진행 중인 요청을 함께 기다린다. 구매 내역이 같으면 화면 알림과 로컬 쓰기를 생략한다. 메뉴 막대 애니메이션은 취소된 작업이 프레임이나 종료 상태를 덮어쓰지 않도록 확인한다.
23. 바탕화면 펫 창의 클릭 통과(`ignoresMouseEvents`)는 값이 바뀔 때만 쓴다(`DesktopPetController.passThrough`). AppKit은 같은 값을 넣어도 창 서버에 창 태그를 다시 보내서, 매 프레임과 다른 앱 위의 마우스 이동마다 창 서버 트랜잭션과 펜스가 생겼다. 설치한 앱(빌드 29)을 `sample`로 8초 재서 찾았고, 같은 값을 초당 30번 쓰는 작은 시험 프로그램이 앱 안에서만 CPU 1.3%를 쓰고 값이 바뀔 때만 쓰면 0.1%였다(2026-11-17).
24. 걷기 방향(`walking`)은 `PetStore`가 아니라 `DesktopMotion`(`PetStore.motion`)이 발행한다. 바탕화면 펫 화면만 관찰하므로, 걸음을 떼고 돌아서고 멈출 때마다 관리 창, 메뉴 막대, 디버그 창이 다시 계산되지 않는다. 코드는 그대로 `store.walking`을 읽고 쓴다.
25. 장면은 다른 펫이나 다음 단계 모델로 바뀌면 앞 모델의 부위 도형(`built`)을 버리고 지금 펫의 앉기, 걷기, 잠만 남긴다. 바탕화면 장면은 앱이 끝날 때까지 살아 있어서 전에는 자라거나 펫을 바꿀 때마다 도형과 그래픽 메모리가 쌓였다. 도감 그림을 그리는 렌더러(`PetPortrait.renderer`)도 관리 창이 모두 닫히면 놓아 준다. 그려 둔 그림은 남는다.
26. 프레임 구동은 쉬는 동안 그대로인 값(그림자 위치, 크기, 투명도, 몸 위치와 크기)을 다시 쓰지 않는다(`PetSceneController.place`, `resize`). 놓은 뒤 0으로 다가가던 높이 값은 아주 작아지면 0으로 맞춘다.
27. 남은 비용(같은 측정): 쉬는 바탕화면 펫 하나에 앱 전체 CPU가 6에서 7%였다(관리 창은 뒤에 열려 있고 무대는 멈춤). 대부분 SceneKit 렌더 스레드, Metal 제출, SceneKit의 자체 display link다. 초당 30장(사용자 결정)을 그리는 한 남는 몫이다. 프레임 계산을 렌더 루프로 옮겨 display link를 하나로 합치는 일은 알려진 이슈의 "들고 놓는 순간"과 같이 다룬다.
28. 2026-11-18 다시 잼(설치한 빌드 32, 3시간 넘게 켜 둔 상태, 관리 창 닫음): `ps`로 CPU 2.4에서 3.4%, 메모리(RSS) 64MB. `sample` 8초에서 메인 스레드가 일한 시간은 약 1%이고 대부분 프레임 구동의 SceneKit 트랜잭션이었다. 렌더 스레드와 Metal도 합쳐 1% 안팎이다. 더 줄일 만한 곳은 27번(프레임 계산을 렌더 루프로 옮기기)뿐이라 출시 전에는 건드리지 않았다. 앱 크기는 10MB(글꼴 넷 4.6MB, 모델 0.9MB, 실행 파일 3.6MB). 2026-11-25 기준 리소스는 글꼴 6.0MB, 모델 파일 약 2.2MB(206개, 압축 형식, EOLLA-43. 압축 전 12.3MB)다.
29. 그리지 않을 때(2026-11-20, 2026-12-02 EOLLA-264에서 바꿈): 화면이 잠겼거나 꺼졌을 때만 바탕화면 펫을 그 모습 그대로 멈춘다(`PetStore.renderRest`, `PetSceneView.paused`). 잠금이 풀리고 화면이 켜지면 1초 tick 안에 풀린다. 전에는 10분 넘게 입력이 없어 푹 자는 동안도 멈춰, 화면을 켜 두는 사람에게 자는 펫이 정지 화면으로 보였다. 이제 화면이 켜져 있으면 자는 동안 쉬는 박자로 숨을 쉰다(앱 CPU 약 3%). 전원은 `PetPower`로 넘긴다: 전원 연결이면 지금과 같고, 배터리면 쉬기 24장과 잠 10장, 저전력 모드나 발열(serious 이상)이면 크게 움직여도 30장, 쉬기 15장, 잠 10장이다. 크게 움직일 때도 60장까지만 그리고 들고 끌 때만 화면 최대(ProMotion 120)로 그린다. 장면이 멈춰 있는 동안(`scene.isPaused`)에는 부화와 펫 바꾸기의 오므라들기와 튀어나오기 연출을 걸지 않고 앞 모델을 바로 지운다. 연출 도중 멈추면 끝난 모습으로 바로 옮긴다(`settleTransitions`). 멈춘 장면에서는 동작이 진행되지 않아, 관리 창이 뒤에 있을 때 바탕화면 알을 눌러 부화하면 무대에 닫힌 알과 아기가 겹친 채 남았다(2026-11-24, EOLLA-30).
30. 전역 마우스 감시(`NSEvent.addGlobalMonitorForEvents`)는 프레임 구동이 없을 때(움직임 줄이기, 그리기 멈춤)만 건다(`DesktopPetController.refreshMouseMonitor`). 장면이 움직이는 동안은 display link가 검사하므로, 걸어 두면 다른 앱에서 마우스를 움직일 때마다 앱이 깨어났다. 위치 조회는 10분 넘게 입력이 없으면 건너뛴다(`PlaceWatcher.refresh`).
31. 다 자란 알의 느낌표 말풍선(`EggCallBubble`)은 SwiftUI `repeatForever` 대신 Core Animation 층 애니메이션으로 오르내린다(2026-11-24, EOLLA-41). SwiftUI 방식은 알이 기다리는 내내 앱이 매 프레임 화면을 다시 계산해 CPU를 약 3% 썼고(시험 프로그램 10초에 0.31초), 층 애니메이션은 렌더 서버가 돌려 0%다. 곡선(easeInOut), 길이(0.8초 왕복), 거리(3pt), 나타나는 전환, 움직임 줄이기 동작은 그대로다. 레이아웃 자리는 보이지 않는 말풍선이 잡고, 실제 말풍선은 놓일 곳 전체 크기의 층(`BobbingLayer`)에 예전 배치 그대로 그린다. 말풍선 크기의 층만 띄우면 AppKit이 층 위치를 정수 pt로 맞춰 꼬리가 0.25pt 어긋났다. 예전 것과 나란히 띄워 찍어 보니 멈춘 상태와 나타나는 전환은 픽셀까지 같았고, 흔들리는 동안은 같은 순간끼리 가장자리 몇 픽셀의 밝기만 조금 달랐다(255단계 중 대부분 8 이하, 둘 다 픽셀 사이까지 부드럽게 옮긴다).
32. 돌봄 알림 권한은 마지막으로 확인한 값을 기억한다(`PetCareNotifications.status`). 허용이 아니면 10분 동안 시스템에 다시 묻지 않는다. 전에는 거절한 사람도 알림 때가 되면 60초마다 물었다. 관리 창이 앞으로 오면 `refresh`가 바로 다시 읽으므로 설정에서 허용으로 바꾼 뒤 늦어도 10분 안에 보낸다. 보낸 알림이 없으면 잠금, 잠자기, 화면 꺼짐 때의 지우기 호출을 건너뛴다(`mayHaveSent`, 앱을 켤 때는 지난번 알림이 남아 있을 수 있어 한 번은 지운다).
33. 날씨는 화면이 잠겼거나 꺼졌거나 시스템이 잠든 동안 30분 차례를 미루고(`WeatherWatcher.resting`, `PetStore.updateOutsideRest`), 풀리면 미룬 차례가 있을 때만 바로 받는다. 자리만 비운 경우는 돌아왔을 때 반응이 늦지 않도록 그대로 받는다.
34. 재 보고 하지 않은 것(EOLLA-41): 프레임마다 같은 각도를 다시 쓰는 비용은 한 번에 약 0.1µs, 돌아다닐 때 매 프레임 모델 이름을 만드는 비용은 약 0.5µs라 초당 60번이어도 CPU의 0.01%가 안 되어 고치지 않았다. 켜 둔 시간의 1분 저장도 몇 µs라 그대로 두었다(늘리면 앱이 갑자기 꺼질 때 잃는 기록만 는다). 상점 카드의 2초 타이머는 1.0에서 상점이 꺼져 있어 손대지 않았다. 1.1에서 상점을 열며 시계를 상점에 하나만 두었다(`ShopBeat`, 2026-11-27, EOLLA-187). 전에는 칸마다 그림과 털색 줄이 시계를 하나씩 두어 칸 수의 두 배가 2초마다 깨어났고, 동작 줄이기나 앱이 뒤에 있어 어른 그림에 멈춘 동안에도 돌았다. 이제 상점이 박자(`tick`)를 칸에 넘기고, 멈춘 동안은 시계도 쉰다. 박자, 전환, 털색 순서는 그대로다.
35. 자세 모델과 다음 단계 모델은 백그라운드에서 미리 푼다(2026-11-25, EOLLA-42). 모델 하나를 푸는 데 3에서 10ms가 든다. 전에는 펫이 바뀐 다음 차례에 걷기, 잠, 들림 모델을 메인 스레드에서 한 번에 풀고 부위 도형을 만들어 10에서 17ms 멈췄고, 알이 깨거나 단계가 오르는 프레임은 새 모델과 그 걷기 모델(카메라 배율 계산, `viewScale`)까지 풀어 10에서 19ms가 걸렸다. 이제 바탕화면 장면은 그 프레임의 일이 끝난 뒤 `PetSceneController.predecode`로 지금 펫의 자세 넷과 다음 단계 모델(`PetRecord.nextModelID`가 `PetSceneView.upcoming`으로 넘어온다), 다음 단계와 견줄 치즈 고양이 모델을 백그라운드에서 풀고, 부위 도형은 한 프레임에 자세 하나씩 만든다(`preparePoses`). 백그라운드 풀기를 같은 프레임에 시작하면 메인 스레드의 모델 풀기가 3에서 5ms 느려져서 다음 차례로 미뤘다. 고친 뒤 펫이 바뀐 뒤의 멈춤은 2ms 안팎, 자라는 프레임은 2ms 안팎이다. 다른 펫으로 바꾸는 프레임(지금 펫의 앉기와 걷기 모델 풀기, 9에서 12ms)은 무엇으로 바꿀지 미리 알 수 없어 그대로다. 백그라운드에서 푼 모델 206개는 메인에서 푼 것과 모두 같고, 그린 그림 136장도 바이트까지 같았다. `VoxelModel`은 격리하지 않는 타입(`nonisolated`)이다.
36. 재 보고 하지 않은 것(EOLLA-42): 반짝이 16개 만들기 0.3ms, 비 0.25ms, 먹이 블록 0.1ms, 도감 그림 한 장 1.6에서 3.3ms(칸마다 0.03초씩 띄워 그린다)라 도형 나눠 쓰기와 그림 백그라운드 그리기는 하지 않았다. 처음 설치한 뒤 첫 반짝이를 그리는 프레임이 한 번 163ms 걸렸는데, 시스템 셰이더 캐시가 처음 컴파일한 때라 다시 재현되지 않았고 `prepare`로 미리 준비해도 첫 반짝이 프레임(3.3ms)은 그대로였다.
37. 모델 파일은 압축 형식이다(2026-11-25, EOLLA-43). 칸 21만 개마다 위치, 크기, 부위, 슬롯 이름을 다 적어 12.3MB였는데, 모델마다 칸 종류 표(`kinds`: 부위, 슬롯, 크기, 회전)를 두고 같은 종류가 이어지는 칸을 묶음 하나(`runs`: 종류 번호와 위치 숫자)로 적어 2.2MB가 되었다. 크기 [1, 1, 1]과 회전 없음은 생략한다. 칸 순서와 숫자 글자가 예전과 같아 `VoxelModel.init(from:)`이 되살린 칸 목록, 부위 도형의 꼭짓점 데이터(206개 모델 모두 해시 같음), 그린 그림(206장)이 예전과 같다. 처음 훑기(`VoxelModel.split`)는 8.7ms에서 2ms, 모델 하나 풀기는 평균 2.15ms에서 0.58ms, 다른 펫으로 바꾸는 프레임은 8에서 14ms에서 4에서 5ms가 되었다. Windows판은 아직 예전 형식을 읽는다([feature-windows.md](feature-windows.md)의 "Windows에 아직 반영되지 않은 변경").

## 빌드 설정

주요 타깃 설정만 적는다. 전체는 `project.xcproj`를 본다.

| 설정 | 값 | 의미 |
| --- | --- | --- |
| `ENABLE_APP_SANDBOX` | YES | 앱 샌드박스 사용 |
| `ENABLE_OUTGOING_NETWORK_CONNECTIONS` | YES | 바깥 네트워크 연결(WeatherKit, App Store 새 버전 확인, Firebase Analytics, 피드백 서버 `api.eolla.hidly.dev`) |
| `ENABLE_RESOURCE_ACCESS_LOCATION` | YES | 위치 권한(날씨). 대략적인 위치만 요청한다 |
| `INFOPLIST_KEY_NSLocationUsageDescription`, `INFOPLIST_KEY_NSLocationWhenInUseUsageDescription` | 위치 사용 이유 문구. 앱이 `requestWhenInUseAuthorization`으로 묻기 때문에 두 키에 같은 문구를 둔다(2026-11-18). 기본값은 개발 언어인 영어 | 번역은 `InfoPlist.xcstrings`. 날씨에 쓰고 위치를 저장하지 않는다는 점을 적는다(EOLLA-185에서 익숙한 곳 용도를 뺌). 동작이 바뀌면 문구도 같이 고친다 |
| `ENABLE_HARDENED_RUNTIME` | YES | 공증 배포 전제 |
| `CODE_SIGN_ENTITLEMENTS` | eolla/eolla.entitlements | iCloud 키 값 저장소, WeatherKit, 키체인 권한 (`com.apple.developer.ubiquity-kvstore-identifier`, `com.apple.developer.weatherkit`, `keychain-access-groups` = `$(AppIdentifierPrefix)$(CFBundleIdentifier)`). 키체인 권한은 Firebase가 설치 ID를 키체인에 두는 데 필요하다(macOS는 샌드박스 앱도 키체인 공유 권한이 있어야 한다) |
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
2. 로컬라이제이션은 String Catalog를 쓰고 한국어, 영어, 일본어(`ja`), 중국어 간체(`zh-Hans`)를 지원한다(일본어와 중국어는 2026-11-18). 개발 언어는 `en`이고 코드의 문구(키)는 한국어다. `Localizable.xcstrings`에 키마다 `en`, `ko`, `ja`, `zh-Hans` 값을 모두 적는다. 시스템 언어 목록에서 이 넷 중 먼저 나오는 언어로 표시하고, 없으면 영어다. 중국어 번체(`zh-Hant`)는 아직 없다. 종, 털색, 음식 이름은 번역 파일이 아니라 콘텐츠 JSON의 `name`에 네 언어로 둔다(`PetContent.localized`).
3. 앱 이름은 `InfoPlist.xcstrings`의 `CFBundleDisplayName`과 `CFBundleName`으로 정한다. 모든 언어에서 "Eolla"다. 한국어 화면 문구에서도 앱 이름은 "얼라"로 쓰지 않는다(사용자 결정, 2026-11-17). 빌드 결과물도 `Eolla.app`이다(`PRODUCT_NAME`). 타깃, 스킴, 번들 ID(`dev.hidly.eolla`)와 저장 키는 소문자 그대로다. 무작위 펫 이름 목록도 언어별로 다르다.

## 로컬 실행

1. Xcode 27.2에서 `eolla.xcodeproj`를 열고 `eolla` 스킴으로 Run.
2. 명령줄 빌드: `xcodebuild -project eolla.xcodeproj -scheme eolla -configuration Debug build`
3. 서명 팀이 `P8M6R4LTDG`로 고정되어 있어, 다른 계정에서 빌드하면 서명 단계에서 실패할 수 있다.

## 배포 (Xcode Cloud)

1. 브랜치마다 워크플로가 하나씩 있다(브랜치 전략은 [github-convention.md](github-convention.md)). 워크플로 설정은 저장소가 아니라 App Store Connect에 저장되며, Xcode의 Report navigator 또는 App Store Connect의 Xcode Cloud 탭에서 고친다. 아래는 2026-11-22에 맞춘 설정이다(Release는 예전 이름 Default, Stage는 Release를 복제해 만듦).

   | 워크플로 | 시작 조건 | 동작 | 배포 준비 | 이후 동작 |
   | --- | --- | --- | --- | --- |
   | Stage | `stage` 브랜치 변경, 자동 취소 | Archive, macOS, `eolla` 스킴, Any Mac | TestFlight (Internal Testing Only) | TestFlight Internal Testing, 내부 그룹 "개발팀" |
   | Release | `main` 브랜치 변경, 자동 취소 | Archive, macOS, `eolla` 스킴, Any Mac | App Store Connect | TestFlight Internal Testing, 내부 그룹 "개발팀" |

   1. 내부 테스트 전용 빌드는 외부 테스트나 App Store 심사에 낼 수 없다. 그래서 `main`이 같은 코드를 다시 아카이브해 심사용 빌드를 따로 올린다. TestFlight에는 같은 버전의 빌드가 둘씩 생긴다.
   2. Xcode Cloud는 심사 제출까지 하지 않는다. Release 빌드가 처리되면 App Store Connect의 버전 페이지에서 그 빌드를 골라 직접 제출한다.
   3. 두 워크플로 모두 Xcode와 macOS는 Latest Release, Clean 켬이다.
   4. 두 워크플로 모두 아카이브하므로 둘 다 비밀 환경 변수 `GOOGLE_SERVICE_INFO_PLIST_BASE64`가 있어야 한다(5번). 환경 변수는 워크플로마다 따로 넣는다.
   5. `develop`과 작업 브랜치에는 워크플로를 두지 않는다. 컴파일 확인은 로컬 `xcodebuild`로 한다. 필요해지면 `develop`을 향한 PR에 Build 동작만 하는 워크플로를 더한다(Xcode Cloud 사용 시간이 든다).
2. Xcode Cloud는 공유 스킴만 인식한다. 스킴은 `eolla.xcodeproj/xcshareddata/xcschemes/eolla.xcscheme`에 있으며 커밋해야 한다.
3. 빌드 번호(`CFBundleVersion`)는 Xcode Cloud가 빌드마다 자동으로 올린다. 저장소의 `CURRENT_PROJECT_VERSION`은 로컬 아카이브용이다. 버전(`MARKETING_VERSION`)은 [버전 규칙](github-release.md#버전-규칙)에 따라 세 자리로 직접 올린다.
4. 서명은 Xcode Cloud의 클라우드 서명을 쓴다. iCloud 권한이 있는 App ID가 개발자 계정에 등록되어 있어야 한다.
5. 워크플로에 비밀 환경 변수 `GOOGLE_SERVICE_INFO_PLIST_BASE64`가 있어야 아카이브된다(`ci_scripts/ci_pre_xcodebuild.sh`, [analytics.md](analytics.md)의 설정 파일 관리).
6. Windows판은 별도 저장소 `eolla-windows`(로컬 `../eolla-windows`)에 있어 Xcode Cloud에 영향이 없다([feature-windows.md](feature-windows.md)). 리소스 JSON의 원본은 이 저장소의 `eolla/Resources`이고, `eolla-windows/scripts/sync-resources.sh`가 복사본을 만든다. Windows판 저장 파일(`%LOCALAPPDATA%\Eolla\habitat.json`)은 이 앱의 `SavedHabitat`과 같은 JSON이라, 저장 형식(`PetStore.swift`, `PetCare.swift`의 Codable 구조체)을 바꾸면 Windows판의 `PetRecord.cs`와 시험 자료(`tests/Eolla.Core.Tests/Fixtures/make-mac-habitat.swift`)도 같이 고친다.

## 상점 스위치 (1.0은 앱 내 구입 없이)

앱 내 구입은 승인이 늦어서 1.0에서 빼고, 1.1에서 상품 10개(품종 9, 전체 해금 1)를 그 버전과 함께 심사에 낸다(사용자 결정, 2026-11-18).

1. 스위치: `BreedShop.enabled`(코드 상수, 1.0은 `false`). 화면은 `BreedShop.shared.isOpen`을 본다. 개발 빌드(`DebugAccess.allowed`)에서는 디버그 창 관리자 탭의 "상점 보이기" 토글(`debugShowShop`)로 켜 볼 수 있고, 켜면 그때 StoreKit을 시작한다. 원격으로 켜는 방식은 숨은 기능으로 보일 수 있어 쓰지 않는다(App Store 심사 지침 2.3.1). 빌드 설정은 건드리지 않았다.
2. 꺼져 있을 때 숨기는 곳:
   1. `AppDelegate`가 `BreedShop.shared.start()`를 부르지 않는다(상품 조회와 거래 감시를 하지 않음).
   2. 관리 창 위쪽 버튼 줄의 상점 버튼(`headerButton("bag", "상점")`).
   3. 설정의 구입 복원 줄.
   4. 도감 유료 칸의 돈 기호와 "상점" 링크. `SpeciesCard`에 상점 동작을 넘기지 않아 아직 만나지 않은 무료 종처럼 그림자와 "???"로 보인다. 만난 유료 품종(3%로 나온 펫)은 보통 칸처럼 보인다.
   5. 도감의 확률 화면(`PetOddsView`)에는 상점 문장이 없다. 특별 품종 3%와 품종마다의 확률만 보인다.
3. 그대로 둔 것: 무료 알의 3% 규칙, `PetShopView`, 구매 통계 코드, `PrivacyInfo.xcprivacy`의 구입 내역 항목. 1.1에서 다시 쓴다.
4. 1.1에서 다시 켜는 순서:
   1. 유료 앱 계약이 활성이고 상품 10개가 "제출 준비 완료"인지 본다.
   2. `BreedShop.enabled = true`로 바꾸고 버전을 올린다. 도감 안내 2번에 상점 문장을 다시 넣을지 정한다.
   3. TestFlight에서 가격 표시, 사기, 복원을 확인한다.
   4. 1.1 버전과 상품 10개를 함께 심사에 낸다([app-store-connect-iap.md](app-store-connect-iap.md)).

## 알려진 이슈 / 결정 대기

| 항목 | 현재 상태 | 영향 |
| --- | --- | --- |
| 테스트 타깃 없음 | 독립 상태 검증 프로그램과 빌드로 확인 | 자동 UI 및 장시간 성장 테스트는 없음 |
| 세부 행동 | 앉기, 걷기, 잠 자세와 깜빡임, 알 부화, 돌아다니기 구현 | 자세 사이 부드러운 전환, 매달림 자세와 종 고유 동작은 후속 작업 |
| 화면 공유 | 바탕화면 펫이 스크린샷, 녹화와 화면 공유에 그대로 보임 | 공유 중에 숨기려면 공유 감지와 자동 숨김 필요 |
| 전체 화면과 화면 구성 | fullScreenNone 및 위치 보정 구현 | 전체 화면, Stage Manager, 다중 모니터 실기 검증 필요 |
| 투명 영역 입력 | 현재 3D 표면 hit test와 창 입력 통과 전환 구현 | 커서가 움직일 때 최대 30분의 1초, 가만히 있을 때 최대 1초만큼 전환 지연 가능. 빠른 경계 클릭과 앱 간 드래그는 실기 추가 확인 필요 |
| 관리 창 크기 조절 | 가장 작은 크기 1000x700에서 늘릴 수 있음 | 큰 창과 전체 화면에서의 배치, 늘리는 동안의 무대 크기 변화는 실기 확인 필요 |
| 창 정렬 앱과 끌기 | 끌 때 두 번째 창으로 옮겨 누른 창은 움직이지 않음(EOLLA-162). 27.2.1의 Magnet, Tahoe 26.6.2의 Rectangle 2.0.5, Sequoia 15.7.7과 Tahoe 26.6.2와 27.2.1의 기본 타일링에서 맞출 자리가 뜨지 않고 들 때 빈 프레임이 없다. 여러 모니터 사이로 끌기와 화면 캡처에서 숨기기를 켠 채 끌기도 VM에서 확인했다 | 실제 모니터 두 대와 27 기본 타일링에서 고친 빌드는 보지 않았다 |
| 들고 놓는 순간 | 내려놓은 뒤 이어지던 끊김은 정리 | 드는 순간과 놓는 순간에 한두 프레임 늦는 일이 남아 있다(화면 동기화 대기를 끈 뒤로는 다시 확인하지 않았다). 메인 스레드의 장면 변경이 SceneKit 렌더 스레드의 잠금을 기다리기 때문이다. 없애려면 프레임 계산을 렌더 루프(`updateAtTime`)로 옮겨야 한다 |
| 구버전 실기 | 최소 OS를 15.0으로 내리고 빌드만 확인했다. 2026-11-26 EOLLA-156에서 가상 머신으로 Sequoia 15.6.1과 15.8.3, Tahoe 26.6, 26.6.2, 26.7.3, 27.2.1의 관리 창 돌보기 버튼을 시험했고, Tahoe 26에서만 글자가 뒤집혀 고쳤다. 고친 빌드는 2026-11-27까지 Sequoia 15.8.3, Tahoe 26.6, 26.6.2, 26.7.3, 27.2.1에서 확인했다. 2026-11-30에 Sequoia 15.7.7과 Tahoe 26.6.2 가상 머신에서 온보딩, 부화, 튜토리얼 다섯 단계, 관리 창 모든 화면, 먹이, 들기, 쓰다듬기, 우클릭, 메뉴 막대, 영어와 일본어와 중국어, 어두운 모드와 투명도 줄이기를 돌려 네 가지를 고쳤다(EOLLA-208에서 211, [pet-development.md](pet-development.md) 작업 기록). 2026-12-01까지 고친 빌드로 Sequoia 15.0, 15.1.1, 15.3.1, 15.3.2, 15.4, 15.4.1, 15.5, 15.6, 15.6.1, 15.7, 15.7.3, Tahoe 26.0에서 26.5와 26.6.1, macOS 27.0에서 같은 시나리오를 돌려 모두 정상이었다. 배터리 박자와 여러 모니터 걷기도 봤다 2026-12-03 v1.1.1 점검(EOLLA-265)에서 Sequoia 15.7.7과 Tahoe 26.6.2 가상 머신으로 다시 돌려, 관리 창이 닫힌 동안 생긴 유리 버튼 글자 뒤집힘(EOLLA-268)과 설정 알림 안내 정렬(EOLLA-267)을 고쳤다. 2026-12-05에는 macOS 23개 버전에서 뒤집힘 수정을 다시 확인했다. 1.1.0 비교 빌드의 업데이트 버튼은 시험한 Tahoe 9개 버전과 macOS 27.0에서 뒤집혔고, 27.2에서는 한 차례 시험에서 정상으로 보였다. [버전별 작업 기록](pet-development.md#2026-12-05-관리-창-버튼-뒤집힘-재검증-fb-27-eolla-268) | 15.2는 맞는 이미지가 없어 보지 못했다. iCloud와 날씨는 서명 없는 빌드라 가상 머신에서 볼 수 없다. macOS가 그려 주는 부분을 바꾸면 세 버전에서 실행해 본다([development-guide.md](development-guide.md)의 주의할 점) |
| 화면 깨어난 뒤 앉은 채 굳음 | 2026-12-02 27.2.1에서 화면이 11분 꺼졌다 켜지고 잠금을 푼 뒤, 바탕화면 펫이 앉은 채 그림자 위에 떠서 40초 넘게 움직이지 않다가 관리 창에서 설정을 여는 순간 풀렸다(EOLLA-261). 떠 있던 높이(약 7.7칸)는 잠들 때 남은 머리 이어 주기라 이번에 고쳤고, 남은 것은 그 장면에서 40초 동안 새 프레임이 나오지 않은 것이다. 같은 Mac에서 진짜 화면 꺼짐과 잠금, 비밀번호로 풀기, 메뉴로 관리 창 열기, 간식과 물 주기, 숨기기와 다시 보이기, 디스플레이 재구성으로 시험했지만 생기지 않았다 | 다시 생기면 굳어 있는 동안 `sample Eolla`를 잡고, 직전에 메뉴 막대에서 누른 항목을 기록한다 |
| 앱 수명 | 창 없이 시작, 창을 닫으면 Dock에서 사라짐 | 창 열고 닫기에 따른 Dock 전환, 다시 실행으로 창 열기, 펫 없는 첫 실행은 실기 확인 필요 |
| 콘텐츠 확장 | JSON 외형 데이터 분리 완료 | 새 종 등록과 동작은 아직 Swift 수정 필요. 외부 콘텐츠 로딩 없음 |
| 저장 복구 | 손상 원본 보존과 안내 | 복구 및 내보내기 UI와 향후 migration 필요 |
| 원본 재현 차이 | 시안 형태를 이식 | 종별 tone 보정과 원본의 전체 동작은 미이식 |
| iCloud 보관 | 코드와 권한 추가, 서명 빌드에 iCloud 권한 포함 확인. EOLLA-29에서 재현한 병합 누락은 메모리 대역 검사로 고침을 확인 | 실제 기기 간 동기화는 미검증. 새 환경에서는 iCloud 권한이 든 프로비저닝 프로파일이 필요하므로 Xcode에서 한 번 Run하거나 `xcodebuild -allowProvisioningUpdates`를 쓴다 |
| 로그인 시 자동 실행 | 설정과 시스템 로그인 항목 연결 완료 | 설치한 앱에서 켜기, 끄기, 시스템 승인과 재로그인 후 실행을 실기 확인해야 한다 |
| 계정과 부가 기능 | Apple 로그인과 CPU 표시 없음 | 계정 보관은 iCloud로 대신한다 |
| WeatherKit | 코드, 설정, 출처 표시, 위치 권한 완료. App ID의 Capabilities와 App Services 활성화, WeatherKit entitlement 추가, 자동 서명 빌드 완료 | 실제 위치 권한과 날씨 응답을 확인해야 한다. `feature-weather.md` |
| 배포와 접근성 | 흰 바탕에 알에서 진누렁 아기 강아지가 내다보는 앱 아이콘 등록(1.2.0부터, 그 전은 보라 도마뱀)(`scripts/make-app-icon.swift`). VoiceOver와 음성 명령 대응, 대비 보완 완료(`accessibility.md`) | VoiceOver와 음성 명령 실기 점검 통과(2026-11-16). 화면을 바꾸면 `accessibility.md`의 점검 순서로 다시 확인한다 |
| 사용 통계 | 코드, 키체인 권한, 개인정보 매니페스트, Firebase 프로젝트와 `GoogleService-Info.plist`, 패키지 추가와 빌드 완료 | Xcode Cloud 환경 변수 등록, 실제 이벤트 수신 확인, App Store Connect 개인정보 라벨, GA4 맞춤 정의 등록이 남았다([analytics.md](analytics.md)) |
| 관리 창 공유 버튼 주소 | 지금은 앱 언어에 맞는 Eolla 홈페이지(https://eolla.hidly.dev/ 와 /ko/, /ja/, /zh-Hans/, `PetContent.site`)를 공유 | App Store에 출시하면 App Store의 이 앱 페이지(https://apps.apple.com/app/id<앱 번호>)로 바꾼다(사용자 결정, 2026-11-17). `ContentView.homepage` 대신 쓸 주소를 두고 `shareButton`에서 쓴다 |
| 공유 스킴 없음 | 사용자별 스킴은 git 제외 | 다른 환경과 CI는 스킴 자동 생성에 의존 |

## 2026-11-14 구현 보완

1. `LivingPetView.swift`는 관리 화면과 도감의 독립 동작을 담당한다. 창 강수를 그리던 `WindowWeather.swift`는 삭제했다.
2. 기본 크기는 100%이며 기존 저장된 크기는 유지한다. 초기화 버튼은 크기가 100%가 아닐 때만 나타난다.
3. `PetSceneController.updateWeather`는 기분과 별개인 날씨 값을 받는다. 자세를 재구성하거나 행동을 초기화해도 강수 노드는 지우지 않아 들기, 걷기, 먹기 중에 이어진다.
4. 걷는 동안 앵커 위치를 재사용하고 같은 창 프레임은 다시 설정하지 않는다. 마우스 경로 타이머는 초당 30회로 줄였다. 바탕화면의 활발한 동작은 화면의 최대 주사율을 유지하고 관리 장면은 최대 60회로 제한한다.
5. `syncCloudNow`는 현재 내려받은 기록을 병합하고 로컬 저장 후 iCloud 동기화를 요청한다. 계정 없음, 요청 실패, 저장 한도 알림에는 다시 시도를 제공한다. NSUbiquitousKeyValueStore의 요청 성공은 서버 반영 완료가 아니므로 완료나 마지막 백업 시각을 주장하지 않는다.
6. 화면 캡처 시 펫 숨기기는 기본 꺼짐이며 저장된 선택은 유지한다.

7. 관리 화면과 도감은 `displayOnly` 장면으로 걷기와 잠 모델 사전 준비를 생략한다. 모델과 무대 비율이 같으면 카메라 측정을 재사용한다. 해당 장면만 안티앨리어싱을 4배에서 2배로 낮추고 화면에서 제거할 때 display link와 SceneKit 연결을 명시적으로 해제한다. 바탕화면의 자세 준비와 안티앨리어싱 및 주사율은 유지한다.

## 돌봄 수치와 알림

1. `PetCare.swift`는 배고픔과 목마름의 사용 시간, 마지막 돌봄 시각, 재알림 기준과 iCloud 병합 규칙을 담당한다. `PetRecord.care`는 선택 필드이며 과거 저장은 두 수치 0%에서 시작한다.
2. 관리 화면은 부화한 펫의 포만감과 수분을 게임의 체력 막대처럼 열 칸 게이지와 숫자로 표시한다(`PetNeedGauge`, 무채색, 기호에 배경 없음). 100%에서 시작해 각각의 기본 간격인 4시간과 2시간에 0%가 된다. 간식 한 번은 35%, 물 한 번은 50%를 채운다(`PetStore.snackFill`, `drinkFill`, `PetNeedState.satisfy`). 간격을 넘겨 굶은 시간은 버려서 0%에서도 바로 그만큼 찬다. 간식은 세 번(10분 배부름 한도와 같다), 물은 두 번이면 가득 찬다. 저장 값은 그대로 배고픔과 목마름의 경과 시간이고 화면에서만 뒤집어 보여 준다(`fullnessPercent`, `hydrationPercent`). 성장에는 영향이 없다.
3. 설정의 알림 카드에서 돌봄 알림을 켜거나 끄고 종류별 시간 간격을 고른다. 알림은 기본 켜짐이다(저장 값이 없으면 켜짐). 펫이 있는 상태로 앱을 켜거나 첫 펫을 맞이할 때 아직 답하지 않은 알림 권한을 한 번 묻는다(`PetStore.startOutside`, `authorizeIfNeeded`). 온보딩 중에는 묻지 않는다. 거절과 요청 실패는 설정에 표시한다.
4. `PetCareNotifications.swift`는 UserNotifications 로컬 알림, 권한 상태와 알림 클릭 시 창 열기를 담당한다. 원격 푸시나 새 entitlement는 없다. 한 종류의 알림을 보낸 뒤 해당 사용 시간 간격이 다시 지나야 재알림한다. 동시 요청은 하나로 묶는다. 권한이 허용이 아니면 10분 동안 다시 묻지 않는다(성능 32번).
5. 돌봄 시간은 기존 1초 tick에 누적하고 기존 저장 주기에 옮겨 별도 타이머를 만들지 않는다. 잠자기와 화면 꺼짐, DistributedNotificationCenter의 화면 잠금 이벤트 동안 누적과 알림을 멈춘다. 앱을 종료한 시간은 더하지 않는다.
6. 날씨 설정의 일반 설명과 현재 날씨 문구는 제거했다. 권한과 오류 안내 및 WeatherKit 출처는 유지한다. 수동 동기화 상태는 "동기화를 요청함"으로 표시한다.
7. 배고픈 티 내기: 포만감이나 수분이 20% 이하(`PetStore.needPercent`)면 `PetStore.craving`에 원하는 음식 id(종족 메뉴의 첫 간식, 첫 음료)가 담긴다. 1초 tick과 먹이를 준 직후에 갱신한다. 바탕화면 장면만 이 값을 받아(`PetSceneView.craving`) 생각 풍선을 띄우고 시무룩해진다(`PetSceneController.sulky`): 눈꼬리가 처진 눈꺼풀(`eyesDroop`, 바깥 절반은 눈 위 55%, 안쪽은 35%를 덮음), 떨군 고개와 가끔 한숨 쉬듯 더 숙이기, 작고 느린 갸웃과 꼬리, 느릿느릿한 걸음(바탕화면 걷기 초당 45에서 26pt, 달리지 않음, 발 박자도 느림). 처진 눈꺼풀은 깨어 눈을 뜨고 있을 때만 보이고, 움직임 줄이기에서도 맞춘다(`applyDroop`). 생각 풍선은 한때 뺐다가 같은 날 사용자 결정으로 되살려 시무룩한 모습과 같이 둔다(2026-11-17). 성장과 기분에는 영향이 없다. VoiceOver에는 바탕화면 펫의 값(`needLine`)으로 전한다.

함께한 시간은 사용자가 눌러 알을 깬 때(`PetRecord.hatchedAt`)부터 계산한다. 알일 때는 흐르지 않아 관리 화면에서 이 줄을 숨긴다(사용자 결정, 2026-11-18). `hatchedAt`이 없는 이전 기록은 데려온 때(`adoptedAt`)부터 센다. iCloud로 합칠 때는 먼저 깬 때를 남긴다. 문 앞 알의 `adoptedAt`은 받을 때(`adopt`, `takeDoorEgg`) 그 시각으로 바꾼다. 찾아온 때를 그대로 두면 오래 기다린 알이 받자마자 "함께한 지 3일"이 됐다. 1시간 미만은 분, 하루 미만은 시간과 분, 하루 이상은 일과 시간으로 표시하며 0인 하위 단위는 생략한다. 1분 미만은 "함께한 지 1분 미만"이다. 시간 문구만 1분마다 갱신해 3D 장면을 다시 계산하지 않는다.

펫 우클릭 메뉴는 간식, 물, 아이템, 구분선, 잠시 숨기기 순서다(2026-11-17 사용자 요청으로 숨기기를 되살렸다). "아이템"은 가진 음식 아이템(먹이는 효과, 지금은 슈퍼푸드)을 "슈퍼푸드 3개"처럼 이름과 남은 개수로 펼치고, 누르면 하나 먹인다(2026-12-06 사용자 요청, EOLLA-292). 기한 안이고 남은 수가 있고 숨기지 않은 묶음만 세며, 같은 아이템과 같은 이름은 한 줄로 합치고 먼저 끝나는 묶음부터 쓴다(`PetStore.menuFoods`, `useMenuFood`). 먹이를 줄 수 없을 때는 흐리고, 가진 음식 아이템이 없으면 줄이 없다. 알은 먹을 것이 없어 잠시 숨기기만 나온다. 인사는 왼쪽 클릭으로 하고 다시 보이기는 앱과 메뉴 막대에서 한다. 메뉴는 `PetContextMenu`(PetScene.swift)가 만들고 바탕화면 펫과 튜토리얼 카드가 같이 쓴다(EOLLA-46). 바탕화면이 아닌 장면은 `PetSceneView.onRightClick`으로 우클릭과 Control 클릭을 받는다.

### 2026-11-14 관리 화면 버벅임 원인과 기본값 변경

1. 버벅임 원인 둘을 `sample`로 확인했다. 첫째는 창 전체 Canvas(`WindowWeather`)를 프레임마다 다시 그리는 비용이다. 둘째는 창이 가려지거나 다른 공간에 있어 Metal 레이어가 합성되지 않을 때다. 렌더 스레드가 `nextDrawable`을 기다리며 SceneKit 잠금을 쥐고, 프레임마다 자세를 쓰는 메인 스레드(`tick`의 `SCNTransaction.commit`)가 그 잠금을 기다려 메인 스레드의 절반 이상이 멈춰 있었다.
2. `PetSCNView`가 창의 `occlusionState`를 지켜보고 보이지 않는 동안 `isPlaying`과 프레임 구동을 멈춘다(`refreshPlaying`). 바탕화면 패널과 관리 창, 도감 칸 모두에 적용된다.
3. 관리 화면 무대 폭을 460으로 줄여 왼쪽 유리 버튼과 장면이 겹치지 않게 했다(창을 1000x700으로 키운 뒤로는 540x560이고 여전히 겹치지 않는다).
4. 날씨에 반응하기, 돌봄 알림은 저장 값이 없으면 켜짐이다(`!= false`). 위치와 알림 권한은 펫이 생긴 뒤에 묻는다. 검증 프로그램과 미리보기(`startTimer: false`)에서는 권한을 건드리지 않는다.
5. 비, 눈, 추위 기분에서도 평소처럼 둘러보고 돌아다닌다(`PetMood.roams`). 전에는 `idle`일 때만 걷고 시선을 움직여 비가 오면 굳어 있었다.
6. 상태 한 줄은 펫이 직접 말하는 해요체다(`PetStore.statusLine`). 포만감이나 수분이 20% 이하면 그 말을 먼저 한다. 2026-11-17부터 관리 화면에는 문장 대신 상태 표시(`statusTags`)를 보이고, 문장은 VoiceOver 알림과 디버그 창에만 쓴다.
7. 디버그 패널에 돌봄 게이지 맞추기, 돌봄 알림 보내기(바로, 규칙대로), 만난 시각 앞당기기, 설정 기본값 되돌리기, 상태 한 줄 보기가 있다(`debugCare`, `debugNotify`, `debugCareDue`, `debugMeetEarlier`, `debugResetDefaults`).
8. 설정의 크기 초기화 버튼은 늘 자리에 두고 100%일 때 숨기기만 한다. 바탕화면 패널의 호스팅 뷰는 `sizingOptions`를 비우고 크기 변경은 바로 그리지 않는다. TestFlight 빌드에서 크기 조절, 초기화, 다시 조절 순서로 앱이 꺼지던 문제(창 제약 갱신 중 예외)에 대한 조치다.

디버그 창 환경 탭의 졸음과 잠에서 최근 판정 이유와 적용값을 보고, 수면 판정에 사용할 시간대, 무입력 시간, 배터리와 전원, 낮잠 허용을 바꾼다. 졸기와 깊은 잠의 무입력 기준은 낮과 밤을 따로 조정하고 낮은 배터리 기준도 바꿀 수 있다.

함께 일하기 조건(최근 3분에 90타)을 채우고 최근 20초 안에 키를 쳤으면 저전지 졸음보다 함께 타이핑하기가 먼저다. 무입력 수면 판정은 그대로 적용한다.
