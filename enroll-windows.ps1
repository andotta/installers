param(
    [ValidateSet('elements', 'alloys', 'orbits')][string]$Fleet = 'elements',
    [ValidatePattern('^[a-z][a-z0-9-]{0,62}$')][string]$Node = 'hydrogen',
    [ValidateSet('iso', 'script')][string]$Mode = 'iso'
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
if ($env:OS -ne 'Windows_NT') { throw 'Run this launcher in Windows PowerShell.' }
if ($Node -like 'fixture-*' -or ($Node -eq 'orion' -and $Mode -eq 'iso')) {
    throw 'This node is not eligible for this installation mode.'
}
$repo = 'andotta/infra'

function Refresh-Path {
    # WinGet can install packages without updating the current console's PATH.
    $env:Path = @($env:Path, [Environment]::GetEnvironmentVariable('Path', 'Machine'),
        [Environment]::GetEnvironmentVariable('Path', 'User'),
        "$env:LOCALAPPDATA\Microsoft\WinGet\Links") -join ';'
}

function Install-Package([string]$Id, [switch]$Upgrade) {
    $winget = Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue
    if (-not $winget) { throw 'Install or update Microsoft App Installer (WinGet), then run this launcher again.' }
    $action = if ($Upgrade) { 'upgrade' } else { 'install' }
    Write-Host "$action $Id with WinGet"
    & $winget.Source $action --id $Id --exact --source winget --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 0x8A150061 -and $LASTEXITCODE -ne 0x8A15002B) {
        throw "WinGet could not set up $Id (exit $LASTEXITCODE)."
    }
    Refresh-Path
}

Refresh-Path
foreach ($package in @(
    @{ Command = 'git.exe'; Id = 'Git.Git' },
    @{ Command = 'gh.exe'; Id = 'GitHub.cli' },
    @{ Command = 'age-keygen.exe'; Id = 'FiloSottile.age' },
    @{ Command = 'jq.exe'; Id = 'jqlang.jq' }
)) {
    if (-not (Get-Command $package.Command -CommandType Application -ErrorAction SilentlyContinue)) {
        Install-Package $package.Id
    }
    if (-not (Get-Command $package.Command -CommandType Application -ErrorAction SilentlyContinue)) {
        throw "Could not find $($package.Command). Reopen PowerShell and run the launcher again."
    }
}
$ageVersion = & age-keygen.exe --version
if ($LASTEXITCODE -ne 0 -or $ageVersion -notmatch '^v?(\d+\.\d+\.\d+)') { throw 'Could not check the installed age version.' }
if ([version]$Matches[1] -lt [version]'1.4.0') {
    Install-Package 'FiloSottile.age' -Upgrade
    $ageVersion = & age-keygen.exe --version
    if ($ageVersion -notmatch '^v?(\d+\.\d+\.\d+)' -or [version]$Matches[1] -lt [version]'1.4.0') {
        throw 'age 1.4.0 or newer is required. Upgrade age and run the launcher again.'
    }
}

# Resolve Git for Windows' Bash, not WSL's bash.exe.
$git = (Get-Command git.exe -CommandType Application).Source
$gitBin = Join-Path (Split-Path (Split-Path $git)) 'bin\bash.exe'
$bash = @($gitBin, "$env:ProgramFiles\Git\bin\bash.exe", "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe") |
    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $bash) { throw 'Git for Windows Bash was not found. Install Git for Windows and retry.' }

& gh.exe auth status --hostname github.com *> $null
if ($LASTEXITCODE -ne 0) {
    & gh.exe auth login --hostname github.com --web --git-protocol https
    if ($LASTEXITCODE -ne 0) { throw 'GitHub sign-in did not finish.' }
}
$helper = & gh.exe api -H 'Accept: application/vnd.github.raw+json' "repos/$repo/contents/tools/enroll-node.sh?ref=main"
if ($LASTEXITCODE -ne 0 -or -not $helper) { throw "Sign in as the GitHub operator with access to $repo." }

$identity = if ($env:ANDOTTA_AGE_IDENTITY) { $env:ANDOTTA_AGE_IDENTITY } else { Join-Path $env:USERPROFILE 'operator-identity.txt' }
if (-not (Test-Path -LiteralPath $identity -PathType Leaf)) {
    throw "Restore the existing operator identity to $identity, or set ANDOTTA_AGE_IDENTITY to its path, then run again."
}

$launcher = Join-Path ([IO.Path]::GetTempPath()) ("andotta-enroll-" + [Guid]::NewGuid() + '.sh')
$downloads = Join-Path $env:USERPROFILE 'Downloads'
if (-not (Test-Path -LiteralPath $downloads -PathType Container)) { $downloads = $env:USERPROFILE }
Push-Location -LiteralPath $downloads
try {
    [IO.File]::WriteAllText($launcher, ($helper -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
    Write-Host 'Disable clipboard history and sync before copying the enrollment token.'
    & $bash ($launcher -replace '\\', '/') $Fleet $Node $Mode
    if ($LASTEXITCODE -ne 0) { throw "Enrollment helper stopped (exit $LASTEXITCODE). Check any printed Actions run before retrying." }
} finally {
    Pop-Location
    Remove-Item -LiteralPath $launcher -Force -ErrorAction SilentlyContinue
}
