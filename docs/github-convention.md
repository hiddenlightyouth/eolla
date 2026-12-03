# Issue / PR 컨벤션

에이전트(Claude, Codex 등)가 Issue나 PR을 작성하거나 초안을 제안할 때는 이 문서를 따른다.
이슈는 Jira `EOLLA` 프로젝트(https://eolla.atlassian.net)에서 관리한다. PR 템플릿과 GitHub Issue 템플릿은 `.github/`에 있고, GitHub에서 PR이나 Issue를 만들 때 자동으로 적용된다.

## 브랜치 전략

작업 브랜치에서 `develop`, `stage`, `main` 순서로 한 단계씩 올린다(사용자 결정, 2026-11-22).

| 브랜치 | 역할 | 들어오는 곳 |
| --- | --- | --- |
| `feat/*`, `fix/*` 등 | 작업 브랜치. 작은 수정도 매번 여기서 한다 | `develop`에서 딴다 |
| `develop` | 기본 브랜치. 작업 브랜치를 모으는 곳 | 작업 브랜치의 PR |
| `stage` | 내부 테스트. Xcode Cloud가 TestFlight 내부 테스트로 올린다 | `develop`에서 올리는 PR |
| `main` | App Store 출시. Xcode Cloud가 App Store Connect로 올린다 | `stage`에서 올리는 PR |

1. 작업 브랜치
   1. 작은 수정도 `develop`에 바로 커밋하지 않고 매번 작업 브랜치를 딴다.
   2. 이름은 `태그/짧은-설명`이다. 태그는 [commit-convention.md](commit-convention.md)의 커밋 태그를 쓴다. 기능은 `feat/`, 버그는 `fix/`, 문서만이면 `docs/`, 리팩토링은 `refactor/`. 설명은 영어 소문자와 하이픈으로 쓴다. 예: `feat/feeding-menu`, `fix/egg-wobble`
   3. Jira 이슈가 있으면 키를 대문자 그대로 붙인다. 예: `feat/EOLLA-12-feeding-menu`
   4. PR의 base는 항상 `develop`이다. 머지한 브랜치는 지운다.
2. 올리는 순서
   1. `develop`에서 `stage`로 PR을 올려 TestFlight 내부 테스트를 한다.
   2. 내부 테스트를 마치면 `stage`에서 `main`으로 PR을 올려 App Store에 낸다.
   3. 단계를 건너뛰지 않는다. `develop`이나 작업 브랜치에서 `main`으로 바로 PR을 올리지 않고, 작업 브랜치에서 `stage`로도 올리지 않는다.
   4. `develop`에서 `stage`로, `stage`에서 `main`으로 가는 PR은 `gh`로 만들고 merge commit 방식으로 머지한다.
3. 지킬 것
   1. `develop`, `stage`, `main`에는 직접 커밋하거나 푸시하지 않는다. 로컬에서 머지해 푸시하지도 않는다.
   2. 출시한 뒤 급한 수정도 `fix/` 브랜치를 `develop`에서 따서 같은 순서로 올린다.
   3. 비공개 저장소라 브랜치 보호를 걸 수 없다(무료 플랜). 지금은 이 규칙으로만 지킨다. 공개로 바꾸면 `develop`, `stage`, `main`에 PR 필수 보호를 건다.
   4. GitHub 기본 브랜치를 `develop`으로 바꾸는 작업은 사용자가 직접 한다. Xcode Cloud 워크플로(Stage, Release)의 설정은 [architecture.md](architecture.md)의 배포 절에 있다.
4. `main`에 올라간 버전의 GitHub Release는 사용자가 요청할 때만 [github-release.md](github-release.md)의 순서로 만든다.
5. Windows 저장소 `eolla-windows`는 베타라 당분간 지금 방식(`develop`에서 `main`으로 PR, `stage` 없음)을 그대로 쓴다(사용자 결정, 2026-11-22). 정식 출시 때 이 순서로 맞춘다. 두 저장소를 같이 커밋할 때는 이 저장소만 작업 브랜치와 `stage`를 거친다.

## Issue

1. 이슈는 기능 단위로 Jira `EOLLA` 프로젝트에 만든다(사용자 결정, 2026-11-23). 키는 `EOLLA-번호` 꼴이고, 커밋, 브랜치, PR에 이 키를 쓴다. 피드백은 `FB`, 마케팅은 `MK` 스페이스에 둔다. 상태, 라벨, 스프린트 규칙은 [jira.md](jira.md)에 있다.
2. 두 저장소에는 GitHub for Atlassian 앱이 연결되어 있다. 커밋 메시지, 브랜치 이름, PR 제목에 대문자 키(`EOLLA-12`)가 있으면 그 Jira 이슈의 개발 패널에 표시된다. 소문자로 쓰면 연결되지 않는다.
3. GitHub Issue는 만들지 않는다. 아래 템플릿은 저장소를 공개한 뒤 외부 제보를 받을 때 쓰려고 남겨 둔다. 외부 제보가 들어오면 Jira 이슈로 옮긴다.

| 템플릿 | 파일 | 제목 접두어 |
| --- | --- | --- |
| Template: Feature (기능 추가) | `.github/ISSUE_TEMPLATE/feature.md` | `[Feature] ` |
| Template: Bug (버그) | `.github/ISSUE_TEMPLATE/bug.md` | `[Bug] ` |
| Template: Refactor (리팩토링) | `.github/ISSUE_TEMPLATE/refactor.md` | `[Refactor] ` |

### Feature

```markdown
## 💡 이슈 내용
- 기능 설명

## ✅ 상세 작업 내용
- [ ] 기능 1
- [ ] 기능 2
```

### Bug

```markdown
## 🐛 버그 내용
- [ ] 문제 상황

## 서버 로그 or 스크린샷
- 서버 로그 또는 사진 첨부
```

### Refactor

```markdown
## ⚙️ 리팩토링 내용
- [ ] 내용 1
- [ ] 내용 2
```

## Pull Request

PR 작성 시 `.github/PULL_REQUEST_TEMPLATE.md` 템플릿을 활용한다.

### 제목

`[Tag] EOLLA-번호 작업 내용` 형식으로 쓴다. 제목에 Jira 키가 있어야 PR이 Jira 이슈에 표시된다.

> 예시: `[Feature] EOLLA-1 사용자 회원가입 기능 구현`

| Tag | Description |
| --- | --- |
| Feature | 새 기능을 추가했을 때 |
| Bug | 버그를 수정했을 때 |
| Refactor | 리팩토링 했을 때 |

### 본문

```markdown
## 개요
- Jira: EOLLA-번호

## 작업사항
- 내용을 적어주세요.
```

- `Jira: EOLLA-번호`로 작업한 Jira 이슈를 적는다. 이슈가 여러 개면 쉼표로 나열한다. 키를 모르면 임의로 만들지 말고 사용자에게 묻는다.
- GitHub의 `close #번호`로는 Jira 이슈가 닫히지 않는다. PR을 머지한 뒤 Jira 이슈 상태는 직접 옮긴다.
- PR 본문에도 "Generated with Claude Code" 같은 AI 도구 표기를 넣지 않는다. 에이전트 기본 템플릿에 있어도 제거한다.

## 커밋, Issue, PR 연결

1. Jira 이슈: `EOLLA-1` 회원가입
2. 브랜치(작업 브랜치를 딸 때): `feat/EOLLA-1-signup`
3. 커밋: `feat: 회원가입 기능 구현 (EOLLA-1)`
4. PR: `[Feature] EOLLA-1 사용자 회원가입 기능 구현`, 본문에 `Jira: EOLLA-1`

커밋 메시지 규칙은 [commit-convention.md](commit-convention.md)를 따른다.
