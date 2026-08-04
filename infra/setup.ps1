<#
.SYNOPSIS
    criteria-site GCP 초기 세팅 스크립트 (최초 1회 실행, 재실행해도 안전)

.DESCRIPTION
    아래 리소스를 순서대로 만듭니다.
      1. 필요한 GCP API 활성화
      2. Artifact Registry (Docker 이미지 저장소)
      3. Firestore (Native 모드)
      4. Cloud Run 런타임 서비스 계정 + Firestore 권한
      5. GitHub Actions 배포용 서비스 계정 + 권한
      6. Workload Identity Federation (키 없는 GitHub -> GCP 인증)
    마지막에 GitHub Secrets에 넣을 값 2개를 출력합니다.

.EXAMPLE
    .\infra\setup.ps1

.EXAMPLE
    # API를 한 번 배포한 뒤 공개 접근을 허용할 때
    .\infra\setup.ps1 -AllowPublicInvoke
#>
[CmdletBinding()]
param(
    [string]$ProjectId   = 'criteria-site-prod',
    [string]$Region      = 'asia-northeast3',
    [string]$GithubRepo  = 'mod1criteria/criteria-site',
    [string]$ArRepo      = 'containers',
    [string]$Service     = 'criteria-api',
    [string]$PoolId      = 'github',
    [string]$ProviderId  = 'github-oidc',
    [string]$DeploySaId  = 'gh-deployer',
    [string]$RuntimeSaId = 'criteria-api-run',
    [switch]$AllowPublicInvoke
)

$ErrorActionPreference = 'Stop'

$DeploySa  = "$DeploySaId@$ProjectId.iam.gserviceaccount.com"
$RuntimeSa = "$RuntimeSaId@$ProjectId.iam.gserviceaccount.com"

function Write-Step([string]$Text) {
    Write-Host ""
    Write-Host "==> $Text" -ForegroundColor Cyan
}

function Write-Skip([string]$Text) {
    Write-Host "    - $Text (이미 존재, 건너뜀)" -ForegroundColor DarkGray
}

# gcloud.cmd를 우선 쓴다. gcloud.ps1은 실행 정책이 Restricted인 PC에서 막힌다.
function Resolve-Gcloud {
    $cmd = Get-Command 'gcloud.cmd' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $cmd = Get-Command 'gcloud' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

$script:Gcloud = Resolve-Gcloud

# gcloud는 네이티브 명령이라 예외를 던지지 않는다. 종료 코드와 출력으로 판정한다.
#
# 멱등성은 "있는지 확인하고 없으면 생성" 대신 "생성하고 already exists면 성공 처리"로
# 얻는다. describe 계열은 리소스가 있어도 실패하는 경우가 있어(예: Firestore) 확인
# 단계를 신뢰할 수 없었다.
function Assert-Gcloud {
    param(
        [Parameter(Mandatory)][string[]]$Arguments,
        [Parameter(Mandatory)][string]$What,
        [switch]$AllowExisting,
        # 갓 만든 서비스 계정은 IAM 백엔드에 전파되기까지 몇 초 걸린다. 그 사이
        # 바인딩을 걸면 "does not exist"로 떨어지므로 참조하는 쪽은 재시도한다.
        [int]$Retries = 0,
        [int]$RetryDelaySeconds = 5
    )

    for ($attempt = 0; ; $attempt++) {
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $output = & $script:Gcloud @Arguments 2>&1 | Out-String
            $code = $LASTEXITCODE
        }
        finally { $ErrorActionPreference = $previous }

        if ($code -eq 0) { return }

        if ($AllowExisting -and $output -match 'already exists|ALREADY_EXISTS') {
            Write-Skip $What
            return
        }

        if ($attempt -lt $Retries) {
            Write-Host "      전파 대기 중… 재시도 $($attempt + 1)/$Retries" -ForegroundColor DarkYellow
            Start-Sleep -Seconds $RetryDelaySeconds
            continue
        }

        Write-Host $output.Trim() -ForegroundColor Red
        throw "실패: $What"
    }
}

# ---------------------------------------------------------------------------
# 0. 사전 확인
# ---------------------------------------------------------------------------
if (-not $script:Gcloud) {
    throw "gcloud CLI를 찾을 수 없습니다.  winget install --id Google.CloudSDK -e"
}

Write-Step "대상 프로젝트 확인: $ProjectId"
$previous = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$projectNumber = (& $script:Gcloud projects describe $ProjectId --format='value(projectNumber)' | Out-String).Trim()
$ErrorActionPreference = $previous

if (-not $projectNumber) {
    throw "프로젝트 '$ProjectId'에 접근할 수 없습니다. 'gcloud auth login' 후 프로젝트를 만들고 결제 계정을 연결하세요."
}
Write-Host "    프로젝트 번호: $projectNumber" -ForegroundColor DarkGray
Assert-Gcloud @('config', 'set', 'project', $ProjectId) -What 'gcloud 기본 프로젝트 설정'

# ---------------------------------------------------------------------------
# 1. API 활성화
# ---------------------------------------------------------------------------
Write-Step "GCP API 활성화 (최초 실행 시 1~2분 소요)"
$apis = @(
    'run.googleapis.com'
    'artifactregistry.googleapis.com'
    'firestore.googleapis.com'
    'iamcredentials.googleapis.com'
    'sts.googleapis.com'
    'cloudresourcemanager.googleapis.com'
    'serviceusage.googleapis.com'
    'firebase.googleapis.com'
    'firebasehosting.googleapis.com'
)
Assert-Gcloud (@('services', 'enable') + $apis) -What 'API 활성화'

# ---------------------------------------------------------------------------
# 2. Artifact Registry
# ---------------------------------------------------------------------------
Write-Step "Artifact Registry 저장소: $ArRepo ($Region)"
Assert-Gcloud @(
    'artifacts', 'repositories', 'create', $ArRepo,
    '--repository-format=docker',
    "--location=$Region",
    '--description=criteria-site container images'
) -What "Artifact Registry 저장소 $ArRepo" -AllowExisting

# ---------------------------------------------------------------------------
# 3. Firestore
# ---------------------------------------------------------------------------
Write-Step "Firestore 데이터베이스 (Native 모드, $Region)"
Assert-Gcloud @(
    'firestore', 'databases', 'create',
    "--location=$Region",
    '--type=firestore-native'
) -What 'Firestore (default)' -AllowExisting

# ---------------------------------------------------------------------------
# 4. Cloud Run 런타임 서비스 계정
# ---------------------------------------------------------------------------
Write-Step "런타임 서비스 계정: $RuntimeSa"
Assert-Gcloud @(
    'iam', 'service-accounts', 'create', $RuntimeSaId,
    '--display-name=criteria-api runtime'
) -What "런타임 서비스 계정 $RuntimeSaId" -AllowExisting

Write-Host "    Firestore 권한 부여" -ForegroundColor DarkGray
Assert-Gcloud @(
    'projects', 'add-iam-policy-binding', $ProjectId,
    "--member=serviceAccount:$RuntimeSa",
    '--role=roles/datastore.user',
    '--condition=None'
) -What '런타임 SA Firestore 권한' -Retries 6

# ---------------------------------------------------------------------------
# 5. GitHub Actions 배포용 서비스 계정
# ---------------------------------------------------------------------------
Write-Step "배포용 서비스 계정: $DeploySa"
Assert-Gcloud @(
    'iam', 'service-accounts', 'create', $DeploySaId,
    '--display-name=GitHub Actions deployer'
) -What "배포용 서비스 계정 $DeploySaId" -AllowExisting

$deployRoles = @(
    'roles/run.admin'                            # Cloud Run 배포
    'roles/artifactregistry.writer'              # 이미지 push
    'roles/firebasehosting.admin'                # Hosting 배포
    'roles/serviceusage.serviceUsageConsumer'    # firebase-tools가 API 조회
)
foreach ($role in $deployRoles) {
    Write-Host "    $role" -ForegroundColor DarkGray
    Assert-Gcloud @(
        'projects', 'add-iam-policy-binding', $ProjectId,
        "--member=serviceAccount:$DeploySa",
        "--role=$role",
        '--condition=None'
    ) -What "배포 SA 권한 $role" -Retries 6
}

# Cloud Run 서비스가 런타임 SA로 뜨려면 배포 SA가 그 SA를 impersonate 할 수 있어야 한다.
Write-Host "    런타임 SA impersonate 권한" -ForegroundColor DarkGray
Assert-Gcloud @(
    'iam', 'service-accounts', 'add-iam-policy-binding', $RuntimeSa,
    "--member=serviceAccount:$DeploySa",
    '--role=roles/iam.serviceAccountUser'
) -What '배포 SA -> 런타임 SA impersonate' -Retries 6

# ---------------------------------------------------------------------------
# 6. Workload Identity Federation
# ---------------------------------------------------------------------------
Write-Step "Workload Identity Pool: $PoolId"
Assert-Gcloud @(
    'iam', 'workload-identity-pools', 'create', $PoolId,
    '--location=global',
    '--display-name=GitHub Actions'
) -What "WIF Pool $PoolId" -AllowExisting

Write-Step "Workload Identity Provider: $ProviderId"
# attribute-condition은 필수다. 없으면 다른 레포도 이 SA를 빌릴 수 있다.
Assert-Gcloud @(
    'iam', 'workload-identity-pools', 'providers', 'create-oidc', $ProviderId,
    '--location=global',
    "--workload-identity-pool=$PoolId",
    '--display-name=GitHub OIDC',
    '--issuer-uri=https://token.actions.githubusercontent.com',
    '--attribute-mapping=google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.repository_owner=assertion.repository_owner',
    "--attribute-condition=assertion.repository == '$GithubRepo'"
) -What "WIF Provider $ProviderId" -AllowExisting

Write-Step "레포 $GithubRepo -> $DeploySaId 바인딩"
$principal = "principalSet://iam.googleapis.com/projects/$projectNumber/locations/global/workloadIdentityPools/$PoolId/attribute.repository/$GithubRepo"
Assert-Gcloud @(
    'iam', 'service-accounts', 'add-iam-policy-binding', $DeploySa,
    "--member=$principal",
    '--role=roles/iam.workloadIdentityUser'
) -What 'WIF 바인딩' -Retries 6

# ---------------------------------------------------------------------------
# 7. (선택) Cloud Run 공개 접근 — 최초 배포 이후에만 가능
# ---------------------------------------------------------------------------
if ($AllowPublicInvoke) {
    Write-Step "Cloud Run 공개 접근 허용: $Service"
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $script:Gcloud run services describe $Service "--region=$Region" --format='value(name)' | Out-Null
    $serviceExists = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = $previous

    if ($serviceExists) {
        Assert-Gcloud @(
            'run', 'services', 'add-iam-policy-binding', $Service,
            "--region=$Region",
            '--member=allUsers',
            '--role=roles/run.invoker'
        ) -What 'Cloud Run 공개 접근 허용'
    }
    else {
        Write-Host "    서비스가 아직 없습니다. API를 한 번 배포한 뒤 다시 실행하세요." -ForegroundColor Yellow
    }
}

# ---------------------------------------------------------------------------
# 결과 출력
# ---------------------------------------------------------------------------
$providerResource = "projects/$projectNumber/locations/global/workloadIdentityPools/$PoolId/providers/$ProviderId"

Write-Host ""
Write-Host "세팅 완료." -ForegroundColor Green
Write-Host ""
Write-Host "GitHub 레포 Settings > Secrets and variables > Actions 에 아래 2개를 등록하세요." -ForegroundColor Yellow
Write-Host ""
Write-Host "  GCP_WIF_PROVIDER" -ForegroundColor White
Write-Host "  $providerResource"
Write-Host ""
Write-Host "  GCP_DEPLOY_SA" -ForegroundColor White
Write-Host "  $DeploySa"
Write-Host ""
Write-Host "gh CLI를 쓴다면:" -ForegroundColor DarkGray
Write-Host "  gh secret set GCP_WIF_PROVIDER --repo $GithubRepo --body `"$providerResource`""
Write-Host "  gh secret set GCP_DEPLOY_SA    --repo $GithubRepo --body `"$DeploySa`""
Write-Host ""
Write-Host "이후 순서: git push -> API 배포 확인 -> .\infra\setup.ps1 -AllowPublicInvoke" -ForegroundColor DarkGray
