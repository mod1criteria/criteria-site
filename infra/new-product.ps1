<#
.SYNOPSIS
    criteria-site에 새 제품을 붙이는 스크립트 (재실행해도 안전)

.DESCRIPTION
    제품 하나를 배포 파이프라인에 배선합니다.
      1. 소스 레포(private) + 릴리스 레포(public) 생성
      2. 릴리스 워크플로를 템플릿에서 생성
      3. products.json 에 항목 추가
      4. RELEASE_REPO_TOKEN 발급 안내 출력

    제품 소스 자체는 만들지 않습니다. 스택마다 다르고 create-tauri-app 같은 전용
    도구가 이미 있습니다. 이 스크립트가 담당하는 것은 배포 배선뿐입니다.

.EXAMPLE
    .\infra\new-product.ps1 -Name Ledger -Tagline "장부를 기록하고 월별로 봅니다."

.EXAMPLE
    # 소스 레포를 이미 클론해 두었다면 워크플로를 그 자리에 바로 써 넣는다
    .\infra\new-product.ps1 -Name Ledger -Tagline "…" -SourcePath C:\devel\Ledger
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Name,
    [Parameter(Mandatory)][string]$Tagline,

    # 기본값은 이름을 소문자로 내린 것. URL(/apps/<slug>)과 Firestore 문서 id로
    # 쓰이므로 제품을 공개한 뒤에는 바꾸지 않는다.
    [string]$Slug,

    [string]$TaglineEn,
    [string]$TaglineJa,
    [string]$TaglineZh,

    [string]$Owner = 'mod1criteria',
    [string]$InstallerPattern = '\.(exe|msi)$',
    [ValidateSet('tauri')][string]$Template = 'tauri',

    # 소스 레포의 로컬 작업 폴더. 주면 .github/workflows/release.yml 을 직접 쓴다.
    [string]$SourcePath,

    [string]$Description = ''
)

$ErrorActionPreference = 'Stop'

if (-not $Slug)      { $Slug = $Name.ToLowerInvariant() }
if (-not $TaglineEn) { $TaglineEn = $Tagline }
if (-not $TaglineJa) { $TaglineJa = $Tagline }
if (-not $TaglineZh) { $TaglineZh = $Tagline }

$RepoRoot     = Split-Path -Parent $PSScriptRoot
$RegistryPath = Join-Path $RepoRoot 'products.json'
$TemplatePath = Join-Path $PSScriptRoot "templates\release.$Template.yml"
$OutDir       = Join-Path $PSScriptRoot 'out'

$SourceRepo  = "$Owner/$Name"
$ReleaseRepo = "$Owner/$Name-Release"

function Write-Step([string]$Text) {
    Write-Host ""
    Write-Host "==> $Text" -ForegroundColor Cyan
}

function Write-Skip([string]$Text) {
    Write-Host "    - $Text (이미 존재, 건너뜀)" -ForegroundColor DarkGray
}

# BOM이 붙은 JSON은 Node의 JSON.parse가 그대로 던진다. API가 이 파일을 읽으므로
# products.json 은 반드시 BOM 없이 써야 한다. PowerShell 5.1의
# `Set-Content -Encoding utf8` 은 BOM을 붙이므로 쓰지 않는다.
function Save-Utf8NoBom([string]$Path, [string]$Text) {
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
}

function ConvertTo-JsonString([string]$Value) {
    $escaped = $Value -replace '\\', '\\' -replace '"', '\"' -replace "`r", '\r' -replace "`n", '\n' -replace "`t", '\t'
    return '"' + $escaped + '"'
}

# JSON 배열의 닫는 대괄호 위치. 문자열 안의 대괄호는 세지 않는다.
function Find-ArrayEnd([string]$Text, [int]$Open) {
    $depth = 0
    $inString = $false
    $escaped = $false
    for ($i = $Open; $i -lt $Text.Length; $i++) {
        $ch = $Text[$i]
        if ($inString) {
            if ($escaped)      { $escaped = $false; continue }
            if ($ch -eq '\')   { $escaped = $true;  continue }
            if ($ch -eq '"')   { $inString = $false }
            continue
        }
        if ($ch -eq '"') { $inString = $true; continue }
        if ($ch -eq '[') { $depth++; continue }
        if ($ch -eq ']') {
            $depth--
            if ($depth -eq 0) { return $i }
        }
    }
    throw "products.json: products 배열이 닫히지 않았습니다."
}

function Invoke-Gh {
    param([Parameter(Mandatory)][string[]]$Arguments)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & gh @Arguments 2>&1 | Out-String
        return [pscustomobject]@{ Code = $LASTEXITCODE; Output = $output.Trim() }
    }
    finally { $ErrorActionPreference = $previous }
}

# ---------------------------------------------------------------------------
# 0. 사전 확인
# ---------------------------------------------------------------------------
Write-Step "사전 확인"

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw "gh CLI를 찾을 수 없습니다.  winget install --id GitHub.cli -e"
}
$auth = Invoke-Gh @('auth', 'status')
if ($auth.Code -ne 0) { throw "gh 인증이 필요합니다.  gh auth login" }

if ($Slug -notmatch '^[a-z0-9][a-z0-9-]*$') {
    throw "slug '$Slug' 형식이 잘못됐습니다. 소문자·숫자·하이픈만 쓰고 소문자나 숫자로 시작하세요."
}
# `/api/releases/latest` 는 레거시 경로라 slug 자리를 이미 차지하고 있다.
if ($Slug -eq 'latest') {
    throw "slug 'latest' 는 API의 레거시 경로와 충돌합니다. 다른 이름을 쓰세요."
}
if (-not (Test-Path $TemplatePath)) { throw "템플릿을 찾을 수 없습니다: $TemplatePath" }
if (-not (Test-Path $RegistryPath)) { throw "products.json 을 찾을 수 없습니다: $RegistryPath" }

$registryText = Get-Content $RegistryPath -Raw
$registry = $registryText | ConvertFrom-Json
$existing = @($registry.products | Where-Object { $_.slug -eq $Slug -or $_.name -eq $Name })
if ($existing.Count -gt 0) {
    throw "products.json 에 이미 '$Slug' / '$Name' 이 있습니다. 항목을 지우고 다시 실행하거나 다른 이름을 쓰세요."
}

Write-Host "    제품    : $Name ($Slug)" -ForegroundColor DarkGray
Write-Host "    소스    : $SourceRepo (private)" -ForegroundColor DarkGray
Write-Host "    릴리스  : $ReleaseRepo (public)" -ForegroundColor DarkGray

# ---------------------------------------------------------------------------
# 1. 레포 생성
# ---------------------------------------------------------------------------
Write-Step "GitHub 레포 생성"

function New-Repo([string]$Repo, [string]$Visibility, [string]$Desc) {
    $view = Invoke-Gh @('repo', 'view', $Repo, '--json', 'name')
    if ($view.Code -eq 0) { Write-Skip $Repo; return }

    $createArgs = @('repo', 'create', $Repo, "--$Visibility")
    if ($Desc) { $createArgs += @('--description', $Desc) }
    $created = Invoke-Gh $createArgs
    if ($created.Code -ne 0) {
        Write-Host $created.Output -ForegroundColor Red
        throw "레포 생성 실패: $Repo"
    }
    Write-Host "    + $Repo" -ForegroundColor Green
}

New-Repo $SourceRepo  'private' $Description
New-Repo $ReleaseRepo 'public'  "$Name 설치 파일 배포 저장소 (소스는 비공개)"

# ---------------------------------------------------------------------------
# 2. 릴리스 워크플로
# ---------------------------------------------------------------------------
Write-Step "릴리스 워크플로 생성 (템플릿: $Template)"

$workflow = (Get-Content $TemplatePath -Raw).
    Replace('__PRODUCT_NAME__', $Name).
    Replace('__RELEASE_REPO__', $ReleaseRepo)

if ($SourcePath) {
    if (-not (Test-Path $SourcePath)) { throw "SourcePath 를 찾을 수 없습니다: $SourcePath" }
    $workflowDir  = Join-Path $SourcePath '.github\workflows'
    $workflowPath = Join-Path $workflowDir 'release.yml'
    if (-not (Test-Path $workflowDir)) { New-Item -ItemType Directory -Path $workflowDir -Force | Out-Null }
    if (Test-Path $workflowPath) {
        Write-Skip $workflowPath
    }
    else {
        Save-Utf8NoBom $workflowPath $workflow
        Write-Host "    + $workflowPath" -ForegroundColor Green
    }
}
else {
    if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
    $workflowPath = Join-Path $OutDir "$Slug-release.yml"
    Save-Utf8NoBom $workflowPath $workflow
    Write-Host "    + $workflowPath" -ForegroundColor Green
    Write-Host "      소스 레포의 .github/workflows/release.yml 로 복사하세요." -ForegroundColor DarkGray
}

# ---------------------------------------------------------------------------
# 3. products.json 항목 추가
# ---------------------------------------------------------------------------
Write-Step "products.json 에 항목 추가"

$entry = @"
    {
      "slug": $(ConvertTo-JsonString $Slug),
      "name": $(ConvertTo-JsonString $Name),
      "sourceRepo": $(ConvertTo-JsonString $SourceRepo),
      "releasesRepo": $(ConvertTo-JsonString $ReleaseRepo),
      "installerPattern": $(ConvertTo-JsonString $InstallerPattern),
      "tagline": {
        "ko": $(ConvertTo-JsonString $Tagline),
        "en": $(ConvertTo-JsonString $TaglineEn),
        "ja": $(ConvertTo-JsonString $TaglineJa),
        "zh": $(ConvertTo-JsonString $TaglineZh)
      }
    }
"@

$keyIndex = $registryText.IndexOf('"products"')
if ($keyIndex -lt 0) { throw "products.json 에 products 키가 없습니다." }
$open  = $registryText.IndexOf('[', $keyIndex)
$close = Find-ArrayEnd $registryText $open

$inner = $registryText.Substring($open + 1, $close - $open - 1).TrimEnd()
$separator = if ($inner.Trim()) { ",`n" } else { "`n" }
$updated = $registryText.Substring(0, $open + 1) + $inner + $separator + $entry + "`n  " + $registryText.Substring($close)

# 쓰기 전에 파싱해 본다. 깨진 레지스트리는 사이트와 API를 동시에 못 쓰게 만든다.
try { $null = $updated | ConvertFrom-Json }
catch { throw "생성된 products.json 이 올바른 JSON이 아닙니다. 파일을 건드리지 않았습니다.`n$_" }

Save-Utf8NoBom $RegistryPath $updated
Write-Host "    + $Slug" -ForegroundColor Green

# ---------------------------------------------------------------------------
# 4. 토큰 안내 + 남은 할 일
# ---------------------------------------------------------------------------
$expiry = (Get-Date).AddYears(1).ToString('yyyy-MM-dd')

Write-Host ""
Write-Host "배선 완료." -ForegroundColor Green
Write-Host ""
Write-Host "RELEASE_REPO_TOKEN 을 발급해 등록하세요. 스크립트가 대신 만들 수 없습니다." -ForegroundColor Yellow
Write-Host ""
Write-Host "  발급   https://github.com/settings/personal-access-tokens" -ForegroundColor White
Write-Host "  범위   $ReleaseRepo 의 Contents: Read and write  (이 레포 하나만)"
Write-Host "  만료   $expiry  (1년 이하로 유지할 것)"
Write-Host ""
Write-Host "  gh secret set RELEASE_REPO_TOKEN --repo $SourceRepo"
Write-Host ""
Write-Host "이 토큰은 홈페이지가 최신 버전으로 안내하는 파일을 올릴 수 있는 권한입니다." -ForegroundColor DarkGray
Write-Host "유출되면 가짜 릴리스가 곧바로 사용자에게 배포됩니다. 만료일을 소스 레포의" -ForegroundColor DarkGray
Write-Host "CLAUDE.md 에 적어 두세요." -ForegroundColor DarkGray
Write-Host ""
Write-Host "남은 할 일" -ForegroundColor Yellow
Write-Host "  1. products.json 의 en/ja/zh tagline 번역 (지금은 한국어 그대로 복사됨)"
Write-Host "  2. $RegistryPath 커밋·푸시 -> web/api 두 워크플로가 모두 돌아야 한다"
Write-Host "  3. 소스 레포에 코드와 release.yml 을 넣고 v0.1.0 태그 푸시"
Write-Host "  4. https://criteria-site-prod.web.app/apps/$Slug 확인 (캐시 때문에 최대 10분)"
