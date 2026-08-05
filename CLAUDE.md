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
- [ ] 커스텀 도메인 연결 ← **다음 할 일**
- [ ] 제품 레포에 `release.yml` 추가 (태그 → 인스톨러 빌드 → Release 발행)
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
| `/releases` | 200 (`build.format: 'file'` + `cleanUrls` 조합 정상) |
| `/api/health` (Hosting → Cloud Run rewrite) | 200 `{"ok":true,...}` |
| `/api/downloads/stats` (Firestore 조회) | 200 `{"total":0,"versions":[]}` |
| Cloud Run 직접 URL | `https://criteria-api-letqb67uzq-du.a.run.app` |

**`asia-northeast3` Hosting rewrite는 정상 동작한다.** 문서의 지원 리전 목록이
자기모순이라 도쿄로 옮겨야 할지 우려했으나, 서울 그대로 Hosting에서 Cloud Run까지
도달하는 것을 확인했다. 리전을 옮길 이유가 없다.

## 레포 구성

```
mod1criteria/Neuron          (private)  제품 소스. 여기서 빌드
        │ v* 태그 push → Actions
        ▼
mod1criteria/Neuron-Release  (public)   인스톨러만 Release로 발행
        ▲
        │ Releases API 조회 (Cloud Run이 5분 캐시로 프록시)
mod1criteria/criteria-site   (public)   이 레포 — 홈페이지
```

이 사이트는 `Neuron-Release` 의 공개 Release 만 읽는다. 비공개 소스 레포에는
접근하지 않으므로 토큰이 필요 없다.

외부 주소는 [web/src/config.ts](./web/src/config.ts) 한 곳에 모여 있다. 제품이 늘거나
레포가 바뀌면 여기만 고친다.

## 설계 결정과 이유

코드만 봐서는 알 수 없는 판단들이다. 뒤집기 전에 이유를 먼저 확인할 것.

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
- **설치 파일은 이 레포에서 릴리스되지 않는다.** `RELEASES_REPO` 가 가리키는 제품
  레포에서 나온다. 현재는 임시로 이 레포를 가리키고 있다.
