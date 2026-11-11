# 디스코드에 함께 표시하기

> 2026-11-11, 클라이언트 코드 완료, 켜기 전 준비 필요. 피드백함 우선순위 5번 "디스코드에서 게임 중 표시처럼 펫 표시"에서 출발했다.

## 한 줄 요약

디스코드 프로필의 활동에 "콩이 키우는 중, 아기 도마뱀"처럼 지금 키우는 친구를 보여 준다. 디스코드의 Rich Presence를 쓴다.

## 동작

1. 디스코드 앱이 사용자 임시 폴더에 여는 로컬 소켓(`discord-ipc-0`에서 `9`)에 접속해 인사(handshake) 뒤 활동(`SET_ACTIVITY`)만 보낸다. 디스코드 계정, 토큰, 네트워크는 쓰지 않는다.
2. 1분마다 활동을 맞추고, 같으면 다시 보내지 않는다. 디스코드가 꺼져 있으면 조용히 넘어가고 다음에 다시 접속한다.
3. 문구: details "이름 키우는 중", state "단계 종 이름". 청소년이 되어 종이 드러나기 전에는 종족 이름(예: 아기 도마뱀), 알이면 "알을 품는 중". 앱을 켠 시각부터 경과 시간이 나온다.
4. 펫을 숨기면 활동을 지우고, 설정을 끄거나 앱을 끌 때도 지운다.
5. 큰 이미지 키는 `eolla`다. Developer Portal의 Rich Presence Art Assets에 같은 이름으로 앱 아이콘을 올린다.

## 켜기 전 준비

1. Discord Developer Portal(https://discord.com/developers/applications)에서 애플리케이션을 만들고 이름을 "eolla"(디스코드에 "eolla 하는 중"으로 보임)로 한다. 그 Application ID를 `DiscordPresence.clientID`에 넣는다. 비어 있으면 설정에 토글이 나오지 않는다.
2. 앱 샌드박스는 다른 앱의 소켓 접속을 막는다. 임시 예외 entitlement(`com.apple.security.temporary-exception.files.absolute-path.read-write`, 사용자 임시 폴더)가 필요하다. App Store 심사에서 이유를 설명해야 하고 거절될 수 있다. 거절되면 이 기능은 App Store 밖 배포판에서만 켠다.
3. 로컬에서 서명 없이 만든 빌드는 샌드박스가 꺼져 있어 바로 시험할 수 있다.

## 검증

가짜 디스코드 소켓 서버로 인사, 활동 한 번(중복 없음), 끌 때 활동 지우기를 확인했다(2026-11-11).

## 정해야 할 것

- [ ] Developer Portal 애플리케이션을 누구 계정으로 만들지
- [ ] App Store 심사에 임시 예외를 넣을지, 이 기능을 App Store 밖에서만 둘지
