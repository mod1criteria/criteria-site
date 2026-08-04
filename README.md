# criteria-site

`criteria` 배포용 웹사이트. 정적 프론트엔드(Astro)를 Firebase Hosting에,
API(Hono)를 Cloud Run에 배포하고 GitHub Actions로 자동화한다.

```
Astro (web/) ──> Firebase Hosting ──/api/** rewrite──> Cloud Run (api/) ──> Firestore
      ▲                                                        ▲
      └──────────── GitHub Actions (Workload Identity) ────────┘
```

`/api/**` 를 Firebase Hosting rewrite로 Cloud Run에 연결하므로 프론트엔드와 API가
같은 오리진이다. CORS 설정이 필요 없고, 브라우저에서는 `fetch('/api/...')` 로 호출한다.

| 항목 | 값 |
| --- | --- |
| GCP 프로젝트 | `criteria-site-prod` |
| 리전 | `asia-northeast3` (서울) |
| Cloud Run 서비스 | `criteria-api` |
| Artifact Registry | `containers` |
| GitHub 레포 | `mod1criteria/criteria-site` |

## 디렉터리

```
web/    Astro 정적 사이트 (제품 소개, 다운로드, 릴리스 목록)
api/    Hono + Firestore API (릴리스 조회 프록시, 다운로드 집계)
infra/  GCP 초기 세팅 스크립트
```

## 최초 세팅

### 1. CLI 설치

```powershell
winget install --id Google.CloudSDK -e
winget install --id GitHub.cli -e
```

### 2. GCP 프로젝트 준비

```powershell
gcloud auth login
gcloud projects create criteria-site-prod
```

Cloud Run은 무료 한도 안에서 쓰더라도 **결제 계정 연결이 필수**다.
[콘솔의 결제 페이지](https://console.cloud.google.com/billing)에서 프로젝트에 결제 계정을 연결한다.

Firebase Hosting을 쓰려면 이 GCP 프로젝트를 Firebase에도 등록해야 한다.
[Firebase 콘솔](https://console.firebase.google.com/)에서 "프로젝트 추가" → 기존 GCP
프로젝트 `criteria-site-prod` 선택.

### 3. 인프라 생성

```powershell
.\infra\setup.ps1
```

API 활성화, Artifact Registry, Firestore, 서비스 계정 2개, Workload Identity
Federation을 만든다. 여러 번 실행해도 안전하다. 끝나면 GitHub Secrets에 넣을 값
두 개를 출력한다.

### 4. GitHub 레포 생성 + Secrets 등록

```powershell
gh repo create mod1criteria/criteria-site --public --source . --remote origin
```

`setup.ps1` 이 출력한 값을 그대로 등록한다.

| Secret | 내용 |
| --- | --- |
| `GCP_WIF_PROVIDER` | `projects/<번호>/locations/global/workloadIdentityPools/github/providers/github-oidc` |
| `GCP_DEPLOY_SA` | `gh-deployer@criteria-site-prod.iam.gserviceaccount.com` |

서비스 계정 키(JSON)는 만들지 않는다. Workload Identity Federation이 OIDC 토큰으로
대신 인증하므로 레포에 보관할 장기 자격증명이 없다.

### 5. 첫 배포

```powershell
git add -A
git commit -m "Initial commit"
git push -u origin main
```

Actions가 `web`, `api` 두 워크플로를 돌린다. API가 한 번 올라간 뒤 공개 접근을 허용한다.

```powershell
.\infra\setup.ps1 -AllowPublicInvoke
```

Firebase Hosting rewrite가 Cloud Run에 도달하려면 서비스가 `allUsers` 에게
`roles/run.invoker` 를 허용해야 하므로 이 단계가 필요하다.

## CI/CD

| 워크플로 | 트리거 | 동작 |
| --- | --- | --- |
| `web.yml` | `web/**`, `firebase.json` 변경 | Astro 빌드 → Firebase Hosting 배포 |
| `web.yml` | Pull Request | 7일짜리 미리보기 채널에 배포 |
| `api.yml` | `api/**` 변경 | Docker 빌드 → Artifact Registry → Cloud Run + 헬스체크 |

경로 필터가 걸려 있어 웹만 고치면 API는 재배포되지 않는다.

## 릴리스(설치 파일) 연결

설치 파일은 GCS가 아니라 **GitHub Releases**에 올린다. 공개 레포의 Releases는
다운로드 대역폭이 무료·무제한이라 인스톨러 배포에 가장 적합하다.

API는 GitHub Releases API를 5분 캐시로 프록시한다. 새 릴리스를 올리면 사이트를
다시 빌드하지 않아도 다운로드 버튼이 최신 버전을 가리킨다.

**설치 파일을 다른 레포에서 배포한다면** Cloud Run 환경변수 `RELEASES_REPO` 를 그
레포로 바꾼다 (`.github/workflows/api.yml` 의 `env.RELEASES_REPO`).

```
GET  /api/health              헬스체크
GET  /api/releases/latest     최신 릴리스 + 에셋 목록
GET  /api/releases            최근 20개 릴리스
POST /api/downloads           다운로드 집계 (버튼 클릭 시 sendBeacon)
GET  /api/downloads/stats     총계 + 버전별 집계
```

## 다국어

한국어(기본), 영어, 일본어, 중국어(간체)를 지원한다.

| 언어 | 경로 |
| --- | --- |
| 한국어 | `/`, `/releases` |
| English | `/en`, `/en/releases` |
| 日本語 | `/ja`, `/ja/releases` |
| 简体中文 | `/zh`, `/zh/releases` |

문구는 전부 [web/src/i18n/ui.ts](web/src/i18n/ui.ts) 한 파일에 모여 있다. 키를 추가하면
네 언어 모두에 넣어야 하고, 빠뜨리면 기본 언어(한국어) 문구로 대체된다.

페이지 본문은 `web/src/components/` 의 `HomePage.astro` · `ReleasesPage.astro` 에 한 번만
작성되고, `web/src/pages/` 의 라우트 파일들이 언어만 바꿔 이를 렌더링한다. 언어를 추가하려면
`ui.ts` 의 `languages` 에 코드를 넣고 번역을 채운 뒤 `astro.config.mjs` 의 `i18n.locales` 에
같은 코드를 추가하면 된다. 라우트 파일은 건드릴 필요가 없다.

브라우저에서 실행되는 다운로드 버튼과 릴리스 목록도 번역된다. 해당 문구는 `data-i18n`
속성으로 전달되므로 스크립트는 번들된 상태를 유지한다.

## 로컬 개발

```powershell
cd web; npm run dev     # http://localhost:4321
cd api; npm run dev     # http://localhost:8080
```

`web` 의 dev 서버에는 `/api` 프록시가 없으므로 API 연동까지 확인하려면
`firebase emulators:start` 를 쓰거나 배포된 미리보기 채널에서 확인한다.

Firestore를 건드리는 엔드포인트를 로컬에서 호출하려면 인증이 필요하다.

```powershell
gcloud auth application-default login
```

## 비용

무료 한도 안에서 운영 가능하다.

| 서비스 | 무료 한도 |
| --- | --- |
| Firebase Hosting | 저장 10GB, 전송 360MB/일 |
| Cloud Run | 요청 200만/월, vCPU 18만 초/월 |
| Firestore | 저장 1GiB, 읽기 5만/일, 쓰기 2만/일 |
| GitHub Releases | 공개 레포 다운로드 대역폭 무제한 |

`min-instances=0` 이라 트래픽이 없으면 Cloud Run 인스턴스가 0으로 내려가 비용이
발생하지 않는다. 대신 첫 요청에 콜드 스타트가 1~2초 붙는다.

## 도메인 연결

기본 도메인은 `criteria-site-prod.web.app` 이다. 커스텀 도메인은 Firebase 콘솔의
Hosting → 커스텀 도메인 추가에서 연결하며, TXT 소유권 확인 후 A 레코드를 등록하면
SSL 인증서가 자동 발급된다.
