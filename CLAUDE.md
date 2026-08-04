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
- [ ] **Firebase 콘솔에서 프로젝트 등록** — 약관 동의가 필요해 사람이 직접 해야 함
- [ ] GitHub 레포 `mod1criteria/criteria-site` 생성 + Secrets 2개 등록
- [ ] 첫 push → Actions 배포 성공 확인
- [ ] `.\infra\setup.ps1 -AllowPublicInvoke` (API 최초 배포 이후)
- [ ] `RELEASES_REPO` 를 실제 제품 레포로 변경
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

## 아직 검증되지 않은 것

로컬에 도구가 없어 확인하지 못한 항목이다. 배포하다 막히면 여기부터 의심한다.

- **Docker 이미지 빌드** — Dockerfile은 작성만 된 상태다. 첫 `api.yml` 실행이 실질적인 첫 검증이다.
- **`asia-northeast3` Hosting rewrite** — Firebase 문서의 지원 리전 목록이 자기모순이라
  서울 지원 여부가 불확실하다. `firebase deploy` 가 리전 오류를 내면 `firebase.json` 과
  `.github/workflows/api.yml` 의 리전을 `asia-northeast1`(도쿄)로 바꾼다. Hosting은 글로벌
  CDN이라 체감 차이는 거의 없다.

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
- **워크플로에 경로 필터가 걸려 있다.** `web/**` 만 고치면 API는 재배포되지 않는다.
  워크플로 파일 자체를 고쳤을 때도 해당 워크플로가 돈다.
- **설치 파일은 이 레포에서 릴리스되지 않는다.** `RELEASES_REPO` 가 가리키는 제품
  레포에서 나온다. 현재는 임시로 이 레포를 가리키고 있다.
