# App Store Connect 앱 내 구입 등록

유료 품종 9개를 App Store Connect에 등록하는 절차다. 에이전트(Claude, Codex)가 브라우저를 조작해 대신 진행할 수 있도록 순서, 넣을 값, 멈춰야 하는 지점을 적는다. 앱 쪽 코드는 이미 있고(`eolla/BreedShop.swift`, `eolla/PetShopView.swift`) 이 문서는 App Store Connect 설정만 다룬다.

> 마지막 갱신: 2026-11-14, 처음 작성. 아직 아무 단계도 진행하지 않았다.

## 진행 상태

단계를 마치면 이 표를 고친다. 새 채팅에서 어디까지 했는지 바로 알 수 있어야 한다.

| 단계 | 상태 | 메모 |
| --- | --- | --- |
| 1. 유료 앱 계약 | 시작 전 | |
| 2. 상품 9개 만들기 | 시작 전 | |
| 3. 상품 정보 채우기 | 시작 전 | |
| 4. TestFlight 샌드박스 확인 | 시작 전 | |
| 5. 심사 제출 | 시작 전 | |

## 에이전트가 지킬 것

1. 로그인, 2단계 인증 코드, 은행 계좌, 세금 양식, 약관 동의는 사용자 본인이 한다. 에이전트는 그 화면까지만 데려가고 멈춘다. 비밀번호와 인증 코드를 채팅으로 받지 않는다.
2. 제품 ID는 한 번 만들면 바꿀 수 없고, 지워도 같은 ID를 다시 쓸 수 없다. 저장을 누르기 전에 아래 표와 글자 하나까지 같은지 확인한다.
3. 심사 제출(5단계)은 되돌릴 수 없는 바깥 동작이다. 사용자가 그 자리에서 승인한 뒤에만 누른다.
4. 가격과 문구는 아래 표의 값만 넣는다. 표에 없는 값이 필요하면 사용자에게 묻는다.
5. App Store Connect의 메뉴 이름은 Apple이 가끔 바꾼다. 이 문서와 다르면 화면에 보이는 이름을 따르고, 끝난 뒤 이 문서를 고친다.
6. 화면을 다루기 전에 현재 상태를 먼저 읽는다. 이미 만들어진 상품을 다시 만들지 않는다.

## 넣을 값

1. 앱: Eolla, 번들 ID `dev.hidly.eolla`
2. 유형: 모두 비소모성(Non-Consumable)
3. 가족 공유: 모두 켬 (`eolla.storekit`과 같게)
4. 가격 기준 국가: 대한민국. 2,000원을 넘기지 않는다(사용자 결정, 2026-11-14). 털색이 셋인 품종은 990원, 넷인 품종은 1,500원이다.
5. 다른 나라 가격은 Apple이 기준 가격에서 자동으로 맞춘 값을 그대로 둔다.

| 제품 ID | 참조 이름 | 가격 | 한국어 이름 | 한국어 설명 | 영어 이름 | 영어 설명 |
| --- | --- | --- | --- | --- | --- | --- |
| `dev.hidly.eolla.breed.russianblue` | Russian Blue | 990원 | 러시안블루 | 러시안블루 알을 골라 받아요 | Russian Blue | Choose a Russian Blue egg |
| `dev.hidly.eolla.breed.persian` | Persian | 1,500원 | 페르시안 | 페르시안 알을 골라 받아요 | Persian | Choose a Persian egg |
| `dev.hidly.eolla.breed.mainecoon` | Maine Coon | 990원 | 메인쿤 | 메인쿤 알을 골라 받아요 | Maine Coon | Choose a Maine Coon egg |
| `dev.hidly.eolla.breed.ragdoll` | Ragdoll | 990원 | 랙돌 | 랙돌 알을 골라 받아요 | Ragdoll | Choose a Ragdoll egg |
| `dev.hidly.eolla.breed.bichon` | Bichon Frise | 990원 | 비숑 | 비숑 알을 골라 받아요 | Bichon Frise | Choose a Bichon Frise egg |
| `dev.hidly.eolla.breed.chowchow` | Chow Chow | 1,500원 | 차우차우 | 차우차우 알을 골라 받아요 | Chow Chow | Choose a Chow Chow egg |
| `dev.hidly.eolla.breed.corgi` | Welsh Corgi | 990원 | 웰시코기 | 웰시코기 알을 골라 받아요 | Welsh Corgi | Choose a Welsh Corgi egg |
| `dev.hidly.eolla.breed.poodle` | Poodle | 1,500원 | 푸들 | 푸들 알을 골라 받아요 | Poodle | Choose a Poodle egg |
| `dev.hidly.eolla.breed.pomeranian` | Pomeranian | 1,500원 | 포메라니안 | 포메라니안 알을 골라 받아요 | Pomeranian | Choose a Pomeranian egg |

이 표는 `eolla.storekit`과 종족 파일(`eolla/Resources/cat.family.json`, `dog.family.json`의 `product`)과 같아야 한다. 품종이나 가격을 바꾸면 세 곳을 함께 고친다.

## 1. 유료 앱 계약

한 번만 하면 되고 가장 오래 걸린다. 이 계약이 "활성"이 되기 전에는 상품을 만들어도 앱에 가격이 내려오지 않는다.

1. https://appstoreconnect.apple.com 에 로그인한다(사용자).
2. 첫 화면에서 "비즈니스"로 들어간다(예전 이름은 "계약, 세금 및 금융 거래").
3. "유료 앱" 계약의 상태를 본다. 이미 "활성"이면 2단계로 간다.
4. 약관 동의, 은행 계좌 추가, 세금 양식(미국 W-8BEN 등) 작성은 사용자가 한다. 에이전트는 여기서 멈추고 무엇이 남았는지 알려 준다.
5. 상태가 "활성"이 될 때까지 기다린다. 보통 하루에서 며칠 걸린다.

## 2. 상품 9개 만들기

1. "앱"에서 Eolla를 고른다.
2. 왼쪽 "수익화" 아래의 "앱 내 구입"으로 들어간다.
3. 이미 있는 상품 목록을 읽고 위 표와 견준다. 있는 것은 건너뛴다.
4. 더하기를 누르고 유형을 "비소모성"으로 고른다.
5. 참조 이름과 제품 ID를 위 표대로 넣는다. 제품 ID를 다시 확인한 뒤 만든다.
6. 아홉 개를 모두 만들 때까지 되풀이한다.

## 3. 상품 정보 채우기

상품마다 다음을 채운다.

1. 가격: "가격 일정" 또는 "가격 책정"에서 기준 국가를 대한민국으로 두고 위 표의 가격을 고른다. 990원이나 1,500원이 목록에 없으면 가장 가까운 값을 고르지 말고 사용자에게 묻는다.
2. 가족 공유를 켠다. 한 번 켜면 끌 수 없다는 안내가 나온다. 표의 결정대로 켠다.
3. 현지화: 한국어와 영어(미국)를 더하고 표시 이름과 설명을 위 표대로 넣는다.
4. 심사 정보: 상점 화면 스크린샷 한 장과 메모를 넣는다. 스크린샷은 사용자가 준비한 파일을 쓴다(관리 창의 상점 화면, 1000x700 이상). 메모 예: "Open Eolla from the menu bar, then Shop. Tap the price button on a breed to buy it. The breed's egg can then be adopted from the same card."
5. 저장한 뒤 상태가 "제출 준비 완료"인지 본다. "메타데이터 누락"이면 빠진 칸을 찾아 채운다.

## 4. TestFlight 샌드박스 확인

상품이 "제출 준비 완료"가 되면 심사 전에도 TestFlight에서 시험할 수 있다.

1. `develop`을 `main`에 반영해 Xcode Cloud가 TestFlight 빌드를 올리게 한다(AGENTS.md의 Git 규칙대로 사용자 승인 뒤에).
2. TestFlight로 설치한 앱에서 상점을 연다. 버튼에 가격(₩990, ₩1,500)이 보이면 상품이 내려온 것이다. "구입할 수 없음"이면 1단계 계약 상태와 제품 ID를 다시 본다.
3. 하나를 사 본다. TestFlight 결제는 실제로 청구되지 않는다. 폭죽이 터지고 알을 받을지 묻는지, 다시 열어도 "데려온 품종"으로 남는지 본다.
4. 설정의 구매 복원이 동작하는지 본다.

## 5. 심사 제출

1. 첫 앱 내 구입은 앱 버전과 함께 올려야 한다. 앱 버전 페이지의 "앱 내 구입 및 구독" 칸에서 아홉 개를 고른다.
2. 앱 심사 메모에 구매 경로(메뉴 막대의 Eolla 열기, 상점)와 구매 복원 위치(상점 위쪽, 설정의 보관 칸)를 적는다.
3. 사용자 승인을 받은 뒤 심사에 제출한다.

## 개발 중 시험 (Xcode)

App Store Connect 없이도 시험할 수 있다. 스킴(`eolla.xcscheme`)에 저장소 맨 위의 `eolla.storekit`이 StoreKit Configuration으로 연결돼 있어서, Xcode에서 Run 하면 위 표의 가격으로 실제 결제 없이 살 수 있다. 산 기록은 Xcode의 Debug, StoreKit, Manage Transactions에서 지운다.
