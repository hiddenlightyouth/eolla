# App Store Connect 앱 내 구입 등록

유료 품종 9개와 전체 해금 묶음 1개(모두 10개, 묶음은 2026-11-18에 더함)를 App Store Connect에 등록하고 앱 내 구입을 처음 넣는 앱 버전(이 문서에서 "구입 버전", 번호는 그때 정한다)과 함께 심사에 제출하는 절차다. 1.0은 앱 내 구입 없이 냈고(사용자 결정, 2026-11-18. 승인이 늦어서), 1.1.0도 앱 내 구입 없이 낸다(사용자 결정, 2026-12-01. 계약과 상품이 준비되지 않아서). 앱 코드는 상점 스위치(`BreedShop.enabled`)로 1.0에서 상점을 숨겨 두었다. 순서, 넣을 값, 멈춰야 하는 지점을 적는다. 앱 쪽 코드는 이미 있고(`eolla/BreedShop.swift`, `eolla/PetShopView.swift`) 이 문서는 App Store Connect 설정만 다룬다. 코드는 지금 구조 그대로 두고 등록한다(사용자 결정, 2026-11-17).

브라우저 조작은 사용자가 ChatGPT에 맡긴다(사용자 결정, 2026-11-17). Claude와 Codex는 브라우저를 직접 다루지 않고, 아래 [ChatGPT에 넘길 프롬프트](#chatgpt에-넘길-프롬프트)를 최신으로 두며 결과를 받아 진행 상태를 고친다.

> 마지막 갱신: 2026-12-01. 1.1.0도 앱 내 구입 없이 내기로 해(사용자 결정, 1.1.0 심사 점검에서 유료 앱 계약과 상품이 준비되지 않음, EOLLA-248) "1.1"이라 적었던 곳을 앱 내 구입을 처음 넣는 "구입 버전"으로 바꿨다. 진행 상태 표는 2026-11-18 기록 그대로다(그 뒤 진행은 사용자에게서 듣지 못했다). 그 전: 2026-11-18. 앱 내 구입을 1.0에서 빼고 1.1과 함께 제출하기로 했다. 5단계와 프롬프트 2를 1.1 기준으로 고치고, 1.1에서 상점을 다시 켜는 순서를 적었다. 그 전(2026-11-17): 제품 ID 교차 확인, 사용자의 계약 상태와 ChatGPT용 프롬프트.

## 진행 상태

단계를 마치면 이 표를 고친다. 새 채팅에서 어디까지 했는지 바로 알 수 있어야 한다.

1.0과 1.1.0에서 제외, 구입 버전과 함께 제출(사용자 결정, 2026-11-18, 2026-12-01): 앱 내 구입 승인이 늦어서 1.0은 상품 없이 낸다. 1.0 버전 페이지의 "앱 내 구입 및 구독" 칸에서는 상품을 고르지 않는다. 이미 만든 상품은 지우지 않는다. 지운 제품 ID는 다시 쓸 수 없어서, 지우면 구입 버전에서 새 ID를 만들고 앱과 `eolla.storekit`과 종족 파일을 모두 고쳐야 한다. 1.1.0을 내는 동안에도 2, 3단계(상품 만들기와 정보 채우기)는 계속 진행해도 된다.

| 단계 | 상태 | 메모 |
| --- | --- | --- |
| 0. 제품 ID 교차 확인 | 완료 (2026-11-17) | `eolla.storekit`, 종족 JSON의 `product`, 아래 표가 9개 모두 같다. 유형, 가족 공유, 가격 규칙(털색 셋 990원, 넷 1,500원), 이름과 설명도 같다. `BreedShop.catalog`는 종족 JSON에서 만들어지므로 따로 볼 곳이 없다 |
| 1. 유료 앱 계약 | 진행 중 | 사업자 등록 없이 개인으로 진행한다. 미국 세금 양식 2개 활성, 은행 계좌 처리 중(2026-11-17). 대한민국 세금 양식은 일부러 미완료로 둔다. 계좌 처리 뒤에도 계약이 활성이 되지 않고 세금 항목이 남으면 그때 다시 정한다. EU DSA 거래자 신고는 아직 정하지 않았다 |
| 2. 상품 10개 만들기(품종 9, 전체 해금 1) | 시작 전 | 프롬프트 1로 진행한다. 만든 상품은 지우지 않는다. 전체 해금 묶음(`dev.hidly.eolla.breed.all`, 5,900원)은 2026-11-18에 더했으므로 프롬프트 1에도 넣어야 한다. 계약 활성 전에도 할 수 있다 |
| 3. 상품 정보 채우기 | 시작 전 | 프롬프트 1로 진행한다. 심사용 스크린샷은 사용자가 준비한다 |
| 4. TestFlight 샌드박스 확인 | 시작 전 | 계약이 활성이 되고 상점을 켠(`BreedShop.enabled = true`) 구입 버전 빌드가 올라온 뒤에 한다 |
| 5. 구입 버전 페이지와 심사 제출 | 시작 전 | 1.0과 1.1.0에서 제외, 구입 버전과 함께 제출. 프롬프트 2로 진행한다. 계약 활성과 TestFlight 가격 표시를 확인하기 전에는 제출하지 않는다 |

## 에이전트가 지킬 것

1. 로그인, 2단계 인증 코드, 은행 계좌, 세금 양식, 약관 동의, EU DSA 거래자 신고는 사용자 본인이 한다. 에이전트는 그 화면까지만 데려가고 멈춘다. 비밀번호와 인증 코드를 채팅으로 받지 않는다.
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
| `dev.hidly.eolla.breed.forest` | Forest Garden Tortoise | 990원 | 숲 정원 거북 | 숲 정원 거북 알을 골라 받아요 | Forest Garden Tortoise | Choose a Forest Garden Tortoise egg |
| `dev.hidly.eolla.breed.coral` | Coral Garden Turtle | 990원 | 산호 정원 거북 | 산호 정원 거북 알을 골라 받아요 | Coral Garden Turtle | Choose a Coral Garden Turtle egg |
| `dev.hidly.eolla.breed.walrus` | Walrus | 990원 | 바다코끼리 | 바다코끼리 알을 골라 받아요 | Walrus | Choose a Walrus egg |
| `dev.hidly.eolla.breed.all` | All Breeds | 5,900원 | 모든 품종 한 번에 | 지금 있는 품종 9종을 모두 열어요 | All Breeds | Unlock all 9 current breeds |

전체 해금 묶음(`breed.all`, 사용자 결정 2026-11-18)은 위 아홉 품종을 한 번에 여는 비소모성 상품이다. 따로 사면 10,950원이라 약 46% 싸다. 2,000원 한도는 품종 하나의 기준이고 묶음은 예외다. 나중에 더하는 품종은 들어가지 않는다(대상은 `BreedShop.bundleSpecies`에 적혀 있다). 이미 몇 종을 산 사람도 같은 값을 낸다(차액 할인 기능이 없다). 5,900원이 가격 목록에 없으면 가장 가까운 값을 고르지 말고 사용자에게 묻는다. 앱은 이 상품의 가격을 받았을 때만 상점 맨 위에 묶음 칸을 보인다.

2026-12-17: 거북 유료 둘(`breed.forest`, `breed.coral`)을 `eolla.storekit`과 위 표에 더했다(털색 셋이라 990원). 전체 해금 묶음은 이제 보이는 종족의 유료 품종 모두를 연다(`BreedShop.bundleSpecies`, 사용자 결정). 묶음 상품의 설명 "9종"과 가격은 상점을 열 때 다시 정한다. 물범 유료 하나(`breed.walrus`, 털색 셋이라 990원)는 종족 파일에만 있고 `eolla.storekit`과 위 표에서 빠져 있어 같은 날 더했다. 사업자 등록과 상점 기능 전까지는 유료 품종이 새 알에서 3%로 나온다.

이 표는 `eolla.storekit`과 종족 파일(`eolla/Resources/cat.family.json`, `dog.family.json`의 `product`)과 같아야 한다. 품종이나 가격을 바꾸면 세 곳을 함께 고친다.

## 1. 유료 앱 계약

한 번만 하면 되고 가장 오래 걸린다. 이 계약이 "활성"이 되기 전에는 상품을 만들어도 앱에 가격이 내려오지 않는다.

1. https://appstoreconnect.apple.com 에 로그인한다(사용자).
2. 첫 화면에서 "비즈니스"로 들어간다(예전 이름은 "계약, 세금 및 금융 거래").
3. "유료 앱" 계약의 상태를 본다. 이미 "활성"이면 2단계로 간다.
4. 약관 동의, 은행 계좌 추가, 세금 양식(미국 W-8BEN 등) 작성은 사용자가 한다. 에이전트는 여기서 멈추고 무엇이 남았는지 알려 준다.
5. 상태가 "활성"이 될 때까지 기다린다. 보통 하루에서 며칠 걸린다.
6. 계약이 활성이 되기 전에는 TestFlight에서도 상품이 내려오지 않아 상점 버튼이 "구입할 수 없음"으로 나온다. 이대로 심사에 내면 상품을 불러오지 못한다는 이유로 거절될 수 있다.
7. EU 디지털 서비스법(DSA) 거래자 여부 신고가 없으면 EU 배포 제출이 막힌다. 앱 내 구입으로 돈을 받으면 Apple은 대체로 거래자로 본다. 거래자로 신고하면 주소, 전화번호, 이메일을 확인받아 EU App Store에 공개한다. 사업자 등록이 없으면 개인 정보가 공개되므로 사용자가 정한다.

## 2. 상품 9개 만들기

1. "앱"에서 Eolla를 고른다.
2. 왼쪽 "수익화" 아래의 "앱 내 구입"으로 들어간다.
3. 이미 있는 상품 목록을 읽고 위 표와 견준다. 있는 것은 건너뛴다.
4. 더하기를 누르고 유형을 "비소모성"으로 고른다.
5. 참조 이름과 제품 ID를 위 표대로 넣는다. 제품 ID를 다시 확인한 뒤 만든다.
6. 아홉 개를 모두 만들 때까지 되풀이한다.

## 3. 상품 정보 채우기

상품마다 다음을 채운다.

1. 배포 국가: 모든 국가와 지역을 고른다.
2. 가격: "가격 일정" 또는 "가격 책정"에서 기준 국가를 대한민국으로 두고 위 표의 가격을 고른다. 990원이나 1,500원이 목록에 없으면 가장 가까운 값을 고르지 말고 사용자에게 묻는다. 원화 가격 목록에 990원이 있는지는 아직 확인하지 못했다. 가격이 바뀌면 `eolla.storekit`과 이 문서도 함께 고친다.
3. 가족 공유를 켠다. 한 번 켜면 끌 수 없다는 안내가 나온다. 표의 결정대로 켠다.
4. 현지화: 한국어와 영어(미국)를 더하고 표시 이름과 설명을 위 표대로 넣는다. 이름 30자, 설명 45자 제한 안에 모두 들어간다.
5. 심사 정보: 상점 화면 스크린샷 한 장과 메모를 넣는다. 스크린샷은 사용자가 준비한 파일을 쓴다(관리 창의 상점 화면). Mac 스크린샷 규격 1280x800, 1440x900, 2560x1600, 2880x1800 중 하나로 찍는다. 메모는 아래 영어 문장을 쓴다. 첫 만남 화면(온보딩)에는 위쪽 버튼 줄이 없어서 알에 이름을 지어 주기 전에는 상점 버튼이 보이지 않으므로 이 과정을 꼭 적는다.

   "Eolla is a menu bar app with no Dock icon. On first launch, name the egg to finish the intro. Then click the Eolla icon in the menu bar, choose Open Eolla, and click Shop at the top of the window. Click this breed's price button to buy it, then click Get the egg to adopt it. Restore Purchases is at the top of the Shop and in Settings > Storage."

6. 저장한 뒤 상태가 "제출 준비 완료"인지 본다. "메타데이터 누락"이면 빠진 칸을 찾아 채운다.

## 4. TestFlight 샌드박스 확인

상품이 "제출 준비 완료"가 되면 심사 전에도 TestFlight에서 시험할 수 있다.

1. 상점을 켠 구입 버전 빌드를 만든다(아래 "구입 버전에서 상점 다시 켜기" 2번). `develop`을 `stage`에 반영해 Xcode Cloud가 TestFlight 내부 테스트 빌드를 올리게 한다(AGENTS.md의 Git 규칙대로 사용자 승인 뒤에). 심사에 낼 빌드는 그 뒤 `stage`를 `main`에 반영해 올린다. 1.0과 1.1.0 빌드는 상점이 꺼져 있어 여기서 시험할 수 없다.
2. TestFlight로 설치한 앱에서 상점을 연다. 버튼에 가격(₩990, ₩1,500)이 보이면 상품이 내려온 것이다. "구입할 수 없음"이면 1단계 계약 상태와 제품 ID를 다시 본다.
3. 하나를 사 본다. TestFlight 결제는 실제로 청구되지 않는다. 폭죽이 터지고 알을 받을지 묻는지, 다시 열어도 "구매함"으로 남는지 본다.
4. 설정의 구매 복원이 동작하는지 본다.

## 5. 심사 제출 (구입 버전과 함께)

1.0과 1.1.0은 앱 내 구입 없이 낸다. 그 심사 메모와 버전 페이지는 [app-review.md](app-review.md)를 본다. 이 단계는 구입 버전을 낼 때 한다. 첫 앱 내 구입은 앱 버전과 함께 심사에 올려야 하므로 상품 10개를 구입 버전과 함께 낸다.

### 구입 버전에서 상점 다시 켜기

1. 유료 앱 계약이 "활성"이고 상품 10개가 모두 "제출 준비 완료"인지 본다.
2. `eolla/BreedShop.swift`의 `BreedShop.enabled`를 `true`로 바꾸고 버전 번호를 올린다. 상점 버튼, 설정의 구매 복원, 도감 유료 칸의 상점 링크가 함께 돌아온다.
3. TestFlight에서 가격 표시(₩990, ₩1,500, ₩5,900), 사기, 구매 복원을 확인한다(4단계).
4. 구입 버전과 상품 10개를 함께 심사에 낸다(아래 순서).

### 제출 순서

1. 제출 전에 두 가지를 확인한다. 유료 앱 계약이 "활성"이고, TestFlight로 설치한 구입 버전 앱의 상점에 가격이 보이며 사기와 구매 복원이 동작해야 한다.
2. Xcode Cloud가 빌드를 올리려면 워크플로에 `GOOGLE_SERVICE_INFO_PLIST_BASE64` 비밀 변수가 있어야 한다. 없으면 `ci_scripts/ci_pre_xcodebuild.sh`가 아카이브를 멈춘다.
3. 구입 버전 페이지를 채운다. 대부분 앞 버전에서 넘어온다. 새로운 기능 문구와 앱 개인정보 라벨([analytics.md](analytics.md) 기준, 구입 기록 포함 여부 확인)을 다시 본다. 값이 정해지지 않은 칸은 사용자에게 묻는다.
4. 빌드를 고르고, "앱 내 구입 및 구독" 칸에서 열 개(품종 9, 전체 해금 1)를 고른다.
5. 앱 심사 메모(영어)에 첫 실행 과정, 구매 경로, 구매 복원 위치를 적는다.

   "Eolla is a menu bar app with no Dock icon. On first launch, name the egg to finish the intro. Then click the Eolla icon in the menu bar, choose Open Eolla, and click Shop at the top of the window. Click a breed's price button to buy it, then click Get the egg to adopt it. There are 10 non-consumable purchases in this version: 9 breeds and 1 bundle that unlocks all 9. Restore Purchases is at the top of the Shop and in Settings > Storage. No account or login is required."

6. 출시 방식은 수동으로 둔다.
7. 사용자 승인을 받은 뒤 심사에 제출한다.
8. 1.0 출시 뒤에는 관리 창 공유 버튼 주소를 App Store 주소로 바꾼다([architecture.md](architecture.md)의 알려진 이슈).

## 개발 중 시험 (Xcode)

App Store Connect 없이도 시험할 수 있다. 스킴(`eolla.xcscheme`)에 저장소 맨 위의 `eolla.storekit`이 StoreKit Configuration으로 연결돼 있어서, Xcode에서 Run 하면 위 표의 가격으로 실제 결제 없이 살 수 있다. 산 기록은 Xcode의 Debug, StoreKit, Manage Transactions에서 지운다.

## ChatGPT에 넘길 프롬프트

사용자가 그대로 복사해 ChatGPT에 붙인다. 넣을 값, 규칙, 절차가 바뀌면 위 본문과 함께 이 프롬프트도 고친다. 두 프롬프트 모두 심사 제출 버튼은 누르지 않고 멈춘다. 제출은 사용자가 ChatGPT에 "제출해"라고 직접 말할 때만 한다.

### 프롬프트 1: 계약 상태 확인, 상품 9개 만들기와 정보 채우기

지금 바로 쓴다. 계약이 활성이 되기 전에도 할 수 있다.

```
너는 내 브라우저에서 App Store Connect(https://appstoreconnect.apple.com)를 조작해 macOS 앱의 앱 내 구입 상품 9개를 등록한다. 아래 규칙과 값만 따르고, 규칙에 없는 판단이 필요하면 멈추고 나에게 묻는다.

[반드시 지킬 것]
1. 로그인, 2단계 인증 코드, 은행 계좌, 세금 양식, 약관 동의, EU DSA 거래자 신고는 내가 직접 한다. 그 화면이 나오면 멈추고 무엇이 남았는지만 알려 준다. 비밀번호나 인증 코드를 채팅으로 달라고 하지 않는다.
2. 심사 제출 버튼은 이번 작업에서 절대 누르지 않는다.
3. 제품 ID는 한 번 만들면 바꿀 수 없고, 지워도 같은 ID를 다시 쓸 수 없다. 만들기 버튼을 누르기 전에 아래 값과 한 글자씩 대조하고, 대조했다고 나에게 보고한다.
4. 상품을 지우지 않는다. 이미 있는 상품은 다시 만들지 않고 빠진 정보만 채운다.
5. 가격, 이름, 설명은 아래 값만 넣는다. 990원이나 1,500원이 가격 목록에 없으면 가까운 값을 고르지 말고 멈춰서 목록에 있는 근처 가격들을 알려 준다.
6. 메뉴 이름이 아래 설명과 다르면 화면에 보이는 이름을 따르고, 끝난 뒤 바뀐 이름을 알려 준다.
7. 앱 코드, 빌드, 앱 버전 페이지(1.0 정보, 스크린샷, 빌드 선택)는 건드리지 않는다.

[앱]
1. 앱 이름: Eolla
2. 번들 ID: dev.hidly.eolla
3. 플랫폼: macOS

[1단계: 비즈니스 상태 읽기만 하기]
1. 첫 화면에서 "비즈니스"(예전 이름 "계약, 세금 및 금융 거래")로 들어간다.
2. "유료 앱" 계약의 상태, 은행 계좌 상태, 세금 양식 상태(미국, 대한민국 등 나라별)를 그대로 읽어 보고한다. 아무것도 누르거나 고치지 않는다.
3. 대한민국 세금 양식은 일부러 미완료로 둔다. 작성하라는 안내가 있어도 진행하지 않는다.
4. 계약이 "활성"이 아니어도 2단계로 넘어간다. 상품 만들기와 정보 채우기는 계약 전에도 할 수 있다.
5. EU 디지털 서비스법(DSA) 거래자 상태가 보이면 현재 값만 보고한다. 신고는 내가 한다.

[2단계: 상품 9개 만들기]
1. "앱"에서 Eolla를 고르고 왼쪽 "수익화" 아래 "앱 내 구입"으로 들어간다.
2. 이미 있는 상품 목록을 먼저 읽고 보고한다. 아래 목록에 있는 제품 ID는 건너뛴다.
3. 더하기를 누르고 유형은 "비소모성(Non-Consumable)"을 고른다.
4. 참조 이름과 제품 ID를 아래 목록대로 넣는다.

상품 목록 (제품 ID / 참조 이름 / 가격 / 한국어 이름 / 한국어 설명 / 영어 이름 / 영어 설명)
1. dev.hidly.eolla.breed.russianblue / Russian Blue / 990원 / 러시안블루 / 러시안블루 알을 골라 받아요 / Russian Blue / Choose a Russian Blue egg
2. dev.hidly.eolla.breed.persian / Persian / 1,500원 / 페르시안 / 페르시안 알을 골라 받아요 / Persian / Choose a Persian egg
3. dev.hidly.eolla.breed.mainecoon / Maine Coon / 990원 / 메인쿤 / 메인쿤 알을 골라 받아요 / Maine Coon / Choose a Maine Coon egg
4. dev.hidly.eolla.breed.ragdoll / Ragdoll / 990원 / 랙돌 / 랙돌 알을 골라 받아요 / Ragdoll / Choose a Ragdoll egg
5. dev.hidly.eolla.breed.bichon / Bichon Frise / 990원 / 비숑 / 비숑 알을 골라 받아요 / Bichon Frise / Choose a Bichon Frise egg
6. dev.hidly.eolla.breed.chowchow / Chow Chow / 1,500원 / 차우차우 / 차우차우 알을 골라 받아요 / Chow Chow / Choose a Chow Chow egg
7. dev.hidly.eolla.breed.corgi / Welsh Corgi / 990원 / 웰시코기 / 웰시코기 알을 골라 받아요 / Welsh Corgi / Choose a Welsh Corgi egg
8. dev.hidly.eolla.breed.poodle / Poodle / 1,500원 / 푸들 / 푸들 알을 골라 받아요 / Poodle / Choose a Poodle egg
9. dev.hidly.eolla.breed.pomeranian / Pomeranian / 1,500원 / 포메라니안 / 포메라니안 알을 골라 받아요 / Pomeranian / Choose a Pomeranian egg

[3단계: 상품마다 정보 채우기]
9개 상품 각각에 대해 다음을 채운다.
1. 배포 국가(Availability): 모든 국가와 지역을 선택한다.
2. 가격: "가격 일정" 또는 "가격 책정"에서 기준 국가를 대한민국으로 두고 위 목록의 가격을 고른다. 다른 나라 가격은 Apple이 자동으로 맞춘 값을 그대로 둔다. 가격이 목록에 없으면 규칙 5대로 멈춘다.
3. 가족 공유: 켠다. 한 번 켜면 끌 수 없다는 안내가 나오면 확인하고 켠다.
4. 현지화: 한국어와 영어(미국)를 더하고 위 목록의 이름과 설명을 넣는다.
5. 심사 정보 스크린샷: 나에게 파일을 달라고 요청해서 그 파일을 올린다. Mac 규격(1280x800, 1440x900, 2560x1600, 2880x1800 중 하나)이어야 한다. 파일을 받기 전에는 이 칸만 비워 두고 나머지를 계속 채운다.
6. 심사 메모: 아래 영어 문장을 그대로 넣는다.

Eolla is a menu bar app with no Dock icon. On first launch, name the egg to finish the intro. Then click the Eolla icon in the menu bar, choose Open Eolla, and click Shop at the top of the window. Click this breed's price button to buy it, then click Get the egg to adopt it. Restore Purchases is at the top of the Shop and in Settings > Storage.

7. 저장한 뒤 상태를 읽는다. "메타데이터 누락"이면 빠진 칸을 찾아 채운다. 계약이 활성이 아니어서 생기는 상태 표시는 그대로 두고 보고만 한다.

[끝나면 보고할 것]
1. 비즈니스 화면에서 읽은 계약, 은행, 세금, DSA 상태
2. 상품 9개 각각의 제품 ID, 가격, 가족 공유, 현지화 두 개, 스크린샷 유무, 현재 상태를 번호 목록으로
3. 내가 직접 해야 하거나 결정해야 하는 남은 일
4. 화면의 메뉴 이름이 위 설명과 달랐던 곳
```

### 프롬프트 2: 구입 버전 페이지와 심사 제출 준비

1.0과 1.1.0에서 제외, 구입 버전과 함께 제출한다. 유료 앱 계약이 활성이 되고, 상점을 켠 구입 버전 빌드가 TestFlight에 올라와 상점 가격이 보이는 것을 확인한 뒤에 쓴다. 1.0, 1.1.0 제출에는 쓰지 않는다. 넘기기 전에 프롬프트의 `<구입 버전>`을 실제 버전 번호로 바꾼다.

```
너는 내 브라우저에서 App Store Connect(https://appstoreconnect.apple.com)를 조작해 macOS 앱 Eolla(번들 ID dev.hidly.eolla)의 버전 <구입 버전>을 앱 내 구입 상품 10개와 함께 심사에 제출할 준비를 한다. 버전 1.0과 1.1.0은 앱 내 구입 없이 이미 출시했거나 심사 중이다.

[반드시 지킬 것]
1. 로그인, 2단계 인증, 약관, 세금, 은행, EU DSA 거래자 신고는 내가 직접 한다. 그 화면이 나오면 멈춘다. 비밀번호와 코드를 채팅으로 받지 않는다.
2. "심사에 제출" 버튼은 내가 이 대화에서 "제출해"라고 따로 말하기 전에는 절대 누르지 않는다. 준비가 끝나면 멈추고 점검 결과를 보고한다.
3. 앱 내 구입 상품을 새로 만들거나 지우거나 가격과 가족 공유를 바꾸지 않는다. 지운 제품 ID는 다시 쓸 수 없다.
4. 설명, 키워드, 새로운 기능 문구, 앱 개인정보 라벨처럼 내가 값을 주지 않은 칸은 지어내지 말고, 빈 칸 목록을 만들어 나에게 묻는다.
5. 메뉴 이름이 다르면 화면에 보이는 이름을 따르고 보고한다.

[1단계: 사전 확인 (읽기만)]
1. 비즈니스 화면에서 "유료 앱" 계약이 "활성"인지 확인한다. 활성이 아니면 여기서 멈추고 보고한다.
2. 앱 내 구입 목록에서 아래 10개가 모두 "제출 준비 완료"인지 확인한다. 아니면 상품별 상태와 빠진 칸을 보고하고 멈춘다.
   dev.hidly.eolla.breed.russianblue, dev.hidly.eolla.breed.persian, dev.hidly.eolla.breed.mainecoon, dev.hidly.eolla.breed.ragdoll, dev.hidly.eolla.breed.bichon, dev.hidly.eolla.breed.chowchow, dev.hidly.eolla.breed.corgi, dev.hidly.eolla.breed.poodle, dev.hidly.eolla.breed.pomeranian, dev.hidly.eolla.breed.all
3. TestFlight에 버전 <구입 버전> 빌드가 있고 처리가 끝났는지 확인하고 빌드 번호를 보고한다.

[2단계: 버전 <구입 버전> 페이지 점검과 채우기]
1. macOS 앱에 버전 <구입 버전>을 더하거나(아직 없으면), 이미 있는 <구입 버전> 페이지를 연다. 버전 번호를 만들기 전에 나에게 확인받는다.
2. 아래 항목마다 채워졌는지 확인하고, 비어 있으면 나에게 값을 받아 넣는다.
   1) 이 버전의 새로운 기능 문구
   2) Mac 스크린샷(앞 버전에서 넘어왔는지, 상점 화면을 더할지 나에게 묻는다)
   3) 앱 개인정보 라벨(앱이 Firebase Analytics로 사용 통계, 진단, 구입 기록을 보낸다. 구입 기록 항목이 있는지 확인하고 나에게 확인받는다)
   4) 수출 규정 준수: 빌드에 암호화 미사용(ITSAppUsesNonExemptEncryption = NO)이 들어 있으니 추가 질문이 나오면 보고한다
3. 빌드 칸에서 1단계에서 확인한 <구입 버전> 빌드를 선택한다.
4. "앱 내 구입 및 구독" 칸에서 위 10개를 모두 선택한다.
5. 앱 심사 정보의 로그인 필요 여부는 "로그인 필요 없음"으로 둔다. 메모에는 아래 영어 문장을 그대로 넣는다.

Eolla is a menu bar app with no Dock icon. On first launch, name the egg to finish the intro. Then click the Eolla icon in the menu bar, choose Open Eolla, and click Shop at the top of the window. Click a breed's price button to buy it, then click Get the egg to adopt it. There are 10 non-consumable purchases in this version: 9 breeds and 1 bundle that unlocks all 9. Restore Purchases is at the top of the Shop and in Settings > Storage. No account or login is required.

6. 출시 방식은 "수동으로 출시"로 둔다. 다른 방식이 필요하면 내가 말한다.
7. 저장한다. 제출 버튼은 누르지 않는다.

[끝나면 보고할 것]
1. 계약 상태, 상품 10개 상태, 선택한 빌드 번호
2. 2단계 항목별로 채워짐, 내가 준 값으로 채움, 아직 비어 있음 중 하나
3. 화면에 뜬 경고나 오류 문구 그대로
4. "제출해"라고 하면 누를 버튼의 정확한 이름과 위치
```
