# criteria-site — 작업 컨텍스트

새 PC나 새 세션에서 이 레포를 열었다면 이 파일부터 읽는다.
설치·배포 절차 자체는 [README.md](./README.md)에 있고, 이 문서는 **지금 어디까지
됐는지**와 **왜 이렇게 만들었는지**를 담는다.

## 진행 상태

작업을 끝낼 때마다 이 체크리스트를 갱신할 것. 여기가 유일한 진행 기록이다.

- [x] 레포 스캐폴딩 (Astro + Hono + 워크플로 + infra 스크립트)
- [x] 로컬 검증 — Astro 빌드, `tsc` 빌드, `GET /api/health` 200 확인
- [x] `gcloud` / `gh` CLI 설치 (둘 다 사용자 PATH에 등록됨)
- [x] `gcloud auth login` / `gh auth login` — 계정 `mod1criteria`
- [x] GCP 프로젝트 `criteria-site-prod` 생성 + 결제 연결 (`billingEnabled: true`)
- [x] `.\infra\setup.ps1` 실행 — API·Artifact Registry·Firestore·SA 2개·WIF 생성 완료
- [x] Firebase 콘솔에서 프로젝트 등록 (`state=ACTIVE`)
- [x] GitHub 레포 `mod1criteria/criteria-site` 생성 + Secrets 2개 등록
- [x] `.\infra\setup.ps1 -AllowPublicInvoke`
- [x] **배포 성공** — 두 워크플로 모두 녹색, 사이트·API 실동작 확인
- [x] 다국어 지원 — 한국어(기본)·영어·일본어·중국어(간체)
- [x] 제품 레포 생성 — [Neuron](https://github.com/mod1criteria/Neuron) (private) + [Neuron-Release](https://github.com/mod1criteria/Neuron-Release) (public)
- [x] `RELEASES_REPO` 를 `mod1criteria/Neuron-Release` 로 변경
- [x] Neuron `v0.1.0` 릴리스 → 다운로드 버튼 실동작 확인 (200, 2.4 MB)
- [x] 제품 레포에 `release.yml` 추가 (태그 → 인스톨러 빌드 → Release 발행)
- [x] **다제품 전환** — `products.json` 레지스트리, `/apps/<slug>` 라우트,
      `/api/releases/:product`, 제품별 다운로드 통계
- [x] `infra/new-product.ps1` — 새 제품 배선 스크립트
- [ ] 배포 후 실동작 확인 (아래 "검증하지 못한 것" 참고) ← **다음 할 일**
- [ ] 커스텀 도메인 연결

## 생성된 리소스 값

비밀값이 아니므로 여기 적어둔다. 다른 PC에서 `setup.ps1` 을 다시 돌릴 필요 없이 그대로 쓴다.

| 항목 | 값 |
| --- | --- |
| 프로젝트 번호 | `413264283439` |
| 결제 계정 | `017814-6A2958-E9C866` |
| `GCP_WIF_PROVIDER` | `projects/413264283439/locations/global/workloadIdentityPools/github/providers/github-oidc` |
| `GCP_DEPLOY_SA` | `gh-deployer@criteria-site-prod.iam.gserviceaccount.com` |
| Cloud Run 런타임 SA | `criteria-api-run@criteria-site-prod.iam.gserviceaccount.com` |

## 실동작 확인된 것

2026-08-04 배포 후 실제 응답으로 확인한 내용이다.

| 확인 대상 | 결과 |
| --- | --- |
| https://criteria-site-prod.web.app/ | 200, Astro 페이지 정상 |
| `/releases` | 200 (`build.format: 'file'` + `cleanUrls` 조합 정상) — 지금은 `/apps/neuron/releases` 로 301 |
| `/api/health` (Hosting → Cloud Run rewrite) | 200 `{"ok":true,...}` |
| `/api/downloads/stats` (Firestore 조회) | 200 `{"total":0,"versions":[]}` |
| Cloud Run 직접 URL | `https://criteria-api-letqb67uzq-du.a.run.app` |

**`asia-northeast3` Hosting rewrite는 정상 동작한다.** 문서의 지원 리전 목록이
자기모순이라 도쿄로 옮겨야 할지 우려했으나, 서울 그대로 Hosting에서 Cloud Run까지
도달하는 것을 확인했다. 리전을 옮길 이유가 없다.

다제품 전환은 2026-08-05 로컬에서 아래까지 확인했다.

| 확인 대상 | 결과 |
| --- | --- |
| `astro build` | 12페이지 (`/`, `/apps/neuron`, `/apps/neuron/releases`, 언어별 3벌) |
| `/api/releases/neuron/latest` | 200 `v0.1.0` |
| `/api/releases/nope/latest` | 404 — 허용목록 동작 |
| `/api/releases/latest` (레거시) | 200 — 기본 제품으로 위임 |
| `new-product.ps1` 의 레지스트리 삽입 | 따옴표·백슬래시·한글 왕복 일치, BOM 없음 |

## 검증하지 못한 것

정직하게 남긴다. 배포 전에 여기부터 확인할 것.

- **도커 이미지 빌드.** 이 PC에 도커가 없어 루트 컨텍스트 빌드를 실제로 돌려보지
  못했다. CI가 첫 검증이다. 실패한다면 `.dockerignore` 가 필요한 파일을 지웠거나
  `COPY` 경로에 `api/` 접두사가 빠진 경우다.
- **`new-product.ps1` 의 `gh repo create` 경로.** 레포를 실제로 만들지 않았으므로
  JSON 삽입 부분만 검증됐다.
- **배포 후 실동작.** 리다이렉트·다운로드 버튼·제품별 통계는 아직 프로덕션에서 확인
  전이다.

## 레포 구성

제품 하나마다 레포가 두 개다. 아래는 Neuron 기준이고, 제품이 늘면 같은 모양이 옆에
하나 더 생긴다.

```
mod1criteria/<Name>          (private)  제품 소스. 여기서 빌드
        │ v* 태그 push → Actions (RELEASE_REPO_TOKEN 으로 다른 레포에 발행)
        ▼
mod1criteria/<Name>-Release  (public)   인스톨러만 Release로 발행
        ▲
        │ Releases API 조회 (Cloud Run이 5분 캐시로 프록시)
mod1criteria/criteria-site   (public)   이 레포 — 홈페이지
```

이 사이트는 `*-Release` 의 공개 Release 만 읽는다. 비공개 소스 레포에는 접근하지
않으므로 토큰이 필요 없다.

**제품 목록은 [products.json](./products.json) 한 곳에 있다.** 사이트와 API가 같은
파일을 읽는다. 새 제품을 붙이는 일은 이 파일에 항목을 하나 더 넣는 것이 전부이고,
그 작업은 [infra/new-product.ps1](./infra/new-product.ps1) 이 대신 한다.

```powershell
.\infra\new-product.ps1 -Name Ledger -Tagline "장부를 기록하고 월별로 봅니다."
```

레포 2개 생성 → 릴리스 워크플로 생성 → `products.json` 항목 추가 → PAT 발급 안내까지
해 준다. 제품 소스 자체(Tauri·WPF 뼈대)는 만들지 않는다 — 스택마다 다르고 전용 도구가
이미 있다. 이 스크립트가 담당하는 것은 배포 배선뿐이다.

## 설계 결정과 이유

코드만 봐서는 알 수 없는 판단들이다. 뒤집기 전에 이유를 먼저 확인할 것.

**제품 목록은 `products.json` 하나뿐이다. 사이트와 API가 같은 파일을 읽는다.**
양쪽에 목록을 복제하면 반드시 어긋나고, 어긋나면 **사이트는 제품을 보여주는데 API는
404를 내는** 형태로 깨진다. 화면상 원인이 드러나지 않는 종류의 고장이다.

이 결정의 대가가 두 가지 있다.
- **API 도커 빌드 컨텍스트가 `./api` 가 아니라 레포 루트다.** 루트의 `products.json` 을
  이미지에 넣어야 하기 때문이다. 그래서 `docker build -f api/Dockerfile … .` 이고,
  `.dockerignore` 도 루트에 있다. `api/.dockerignore` 는 더 이상 읽히지 않으므로 지웠다.
- **`products.json` 을 고치면 `web`·`api` 두 워크플로가 모두 돌아야 한다.** 양쪽
  `paths` 필터에 이 파일이 들어 있는 이유다. 한쪽만 돌면 위에 적은 그 어긋남이 난다.

**제품은 `/apps/<slug>` 아래에 둔다. 최상위 `/<slug>` 가 아니다.**
언어 프리픽스가 `/en` 처럼 최상위에 있어서, 제품도 최상위에 두면 `/[lang]` 과
`/[product]` 가 같은 깊이에서 구분되지 않는다. `apps/` 한 세그먼트가 그 모호함을
통째로 없앤다.

**`:product` 는 레지스트리 허용목록으로 막는다.**
이 값은 GitHub API URL에 그대로 들어간다. 검증이 없으면 이 서비스가 임의 레포를
프록시해 주는 오픈 프록시가 된다. 모르는 slug는 GitHub에 묻기 전에 404다.

**설치 파일은 GCS가 아니라 GitHub Releases에 둔다.**
GCS는 다운로드 전송량이 그대로 과금된다. 50MB 인스톨러 × 월 1만 다운로드 = 500GB egress.
공개 레포의 Releases는 다운로드 대역폭이 무료·무제한이라 배포처로 훨씬 유리하다.

**`/api/**` 를 Firebase Hosting rewrite로 Cloud Run에 연결한다.**
프론트와 API가 같은 오리진이 되어 CORS 설정이 통째로 사라진다. 브라우저에서는
`fetch('/api/...')` 로 끝이다. Cloud Run URL을 직접 호출하지 않는다.

**서비스 계정 키(JSON)를 만들지 않는다.**
Workload Identity Federation이 GitHub OIDC 토큰으로 대신 인증한다. 레포에도 PC에도
장기 자격증명이 없다 — PC를 옮겨다닐 때 옮길 비밀값이 없다는 뜻이기도 하다.

**릴리스 정보는 빌드 타임이 아니라 런타임에 조회한다.**
API가 GitHub Releases API를 5분 캐시로 프록시한다. 새 버전을 올려도 사이트를 다시
빌드할 필요가 없다.

**다국어는 번역 사전 한 파일 + 공용 컴포넌트로 처리한다.**
`web/src/i18n/ui.ts` 에 네 언어의 문구가 모두 모여 있고, 페이지 본문은
`web/src/components/` 에 한 번만 작성된다. 언어별 라우트 파일은 언어 코드만 넘기는
껍데기다. 페이지를 언어 수만큼 복제하면 문구 하나 고칠 때 네 군데를 고쳐야 하고 곧
어긋난다. 언어 추가 시 라우트 파일은 건드리지 않는다.

**`min-instances=0`.**
트래픽이 없으면 인스턴스가 0으로 내려가 비용이 안 나온다. 대신 첫 요청에 콜드 스타트가
1~2초 붙는다. 의도된 트레이드오프다.

## 새 PC에서 시작하기

```powershell
git clone https://github.com/mod1criteria/criteria-site.git
cd criteria-site
cd web; npm ci; cd ..
cd api; npm ci; cd ..
```

이걸로 개발은 바로 된다. 배포까지 건드릴 때만 추가로 필요하다.

```powershell
winget install --id Google.CloudSDK -e
winget install --id GitHub.cli -e
gcloud auth login
gcloud auth application-default login   # 로컬에서 Firestore 붙을 때만
gh auth login
```

`infra/setup.ps1` 은 재실행해도 안전하므로, 어디까지 했는지 애매하면 그냥 다시 돌린다.
이미 있는 리소스는 건너뛰고 마지막에 Secrets 값을 다시 출력한다.

## 주의사항

- **Node 24 이상.** `api/` 는 `engines.node >= 24`, Dockerfile도 `node:24-alpine` 이다.
- **`infra/setup.ps1` 은 UTF-8 BOM으로 저장한다.** 한글 주석이 있어 BOM이 없으면
  Windows PowerShell 5.1에서 깨진다. 편집 후 인코딩을 확인할 것.
- **새 PC는 실행 정책이 `Restricted` 라 `.ps1` 이 전부 막힌다.** `setup.ps1` 도,
  `gcloud` 도(런처가 `gcloud.ps1` 이라) 실행되지 않는다. 한 번만 풀면 된다.

  ```powershell
  Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
  ```

  정책을 바꾸지 않겠다면 `gcloud.cmd` 를 쓰고, 스크립트는
  `powershell -ExecutionPolicy Bypass -File .\infra\setup.ps1` 로 실행한다.
- **새 릴리스가 사이트에 뜨기까지 최대 10분 걸린다. 캐시가 두 겹이다.**
  1. Cloud Run 이 GitHub Releases 응답을 5분간 메모리에 캐시한다.
  2. `/api/releases*` 응답에 `cache-control: public, max-age=300` 이 붙어 있어
     **Firebase Hosting 엣지에도 5분 캐시된다.**

  릴리스 직후 다운로드 버튼이 GitHub 릴리스 페이지로 가더라도 고장이 아니다. 실패는
  캐시하지 않으므로 기다리면 스스로 붙는다. 급하면 Cloud Run URL 을 직접 때려서
  원본을 확인한다 — 엣지를 건너뛴다.

  ```powershell
  gcloud run services describe criteria-api --region=asia-northeast3 --format='value(status.url)'
  ```

  API 를 고쳤는데 사이트 응답이 그대로일 때도 같은 이유다. 코드를 다시 뒤지기 전에
  원본부터 확인할 것.
- **API 응답은 `charset=utf-8` 을 명시한다.** Hono 기본값은 charset 이 없어서, UTF-8 을
  가정하지 않는 클라이언트(예: Windows PowerShell 5.1)가 한글 릴리스 노트를 깨뜨린다.
  브라우저는 영향 없다.
- **워크플로에 경로 필터가 걸려 있다.** `web/**` 만 고치면 API는 재배포되지 않는다.
  워크플로 파일 자체를 고쳤을 때도 해당 워크플로가 돈다.
- **저장소 최초 push에서는 워크플로가 안 돈다.** 비교할 이전 커밋이 없어 GitHub이
  경로 diff를 계산하지 못하고 `paths` 필터가 통과되지 않는다. 최초 1회만
  `gh workflow run api.yml` / `web.yml` 로 수동 실행하면 되고, 이후 push부터는 정상이다.
- **Cloud Run 최초 배포 직후 smoke test가 403으로 실패한다.** 서비스가 아직
  `allUsers` 에게 공개되지 않은 상태라 정상적인 결과다. `setup.ps1 -AllowPublicInvoke`
  를 한 번 돌린 뒤 워크플로를 재실행하면 녹색이 된다. IAM 바인딩은 서비스에 남으므로
  이후 배포에서는 다시 할 필요가 없다.
- **설치 파일은 이 레포에서 릴리스되지 않는다.** `products.json` 의 `releasesRepo` 가
  가리키는 제품별 릴리스 레포에서 나온다.
- **`products.json` 은 BOM 없이 저장한다.** Node의 `JSON.parse` 는 BOM을 그대로 던지고,
  API는 이 파일을 읽어 기동한다. BOM이 붙으면 Cloud Run이 부팅에 실패한다. PowerShell
  5.1의 `Set-Content -Encoding utf8` 은 BOM을 붙이므로 쓰지 말 것 —
  `new-product.ps1` 은 `UTF8Encoding($false)` 로 직접 쓴다. (`.ps1` 은 반대로 BOM이
  **있어야** 한다. 두 규칙이 반대라 헷갈리기 쉽다.)
- **Cloud Run에 `RELEASES_REPO` 환경변수가 남아 있다.** 워크플로에서 뺐지만
  `gcloud run deploy` 는 지정하지 않은 환경변수를 이전 리비전에서 물려받는다. 코드가
  더 이상 읽지 않으므로 무해하다. 눈에 거슬리면 한 번만 지우면 된다.

  ```powershell
  gcloud run services update criteria-api --region=asia-northeast3 --remove-env-vars=RELEASES_REPO
  ```
- **레거시 `/api/releases`·`/api/releases/latest` 는 기본 제품(목록 첫 항목)을 답한다.**
  배포 직후 엣지에 남은 옛 HTML이 이 경로를 때리기 때문에 남겨 뒀다. 한 번의 릴리스
  사이클이 지나면 지워도 된다. 이 경로 때문에 slug `latest` 는 쓸 수 없다 —
  `new-product.ps1` 이 거부한다.
- **`/releases` 계열 옛 주소는 `firebase.json` 의 `redirects` 로 살려 뒀다.** 공개된
  주소였기 때문이다. 새로 추가하는 제품은 여기에 항목을 넣지 않는다.
