[CmdletBinding()]
param(
    [ValidateSet('elements', 'alloys', 'orbits')][string]$Fleet,
    [ValidatePattern('^[a-z][a-z0-9-]{0,62}$')][string]$Node,
    [ValidateSet('script', 'generic', 'iso')][string]$Mode = 'script',
    [switch]$Check,
    [switch]$InstallDependencies
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
if ($env:OS -ne 'Windows_NT') { throw 'Run this launcher in Windows PowerShell.' }
if (-not $Check -and (-not $Fleet -or -not $Node)) {
    throw 'Specify -Fleet and -Node explicitly, or use -Check to test your workstation.'
}
if ($Node -like 'fixture-*' -or ($Node -eq 'orion' -and $Mode -ne 'script')) {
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
    $action = if ($Upgrade) { 'upgrade' } else { 'install' }
    if (-not $InstallDependencies) {
        throw "Run 'winget $action --id $Id --exact --source winget' or rerun with -InstallDependencies."
    }
    $winget = Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue
    if (-not $winget) { throw 'Install or update Microsoft App Installer (WinGet), then run this launcher again.' }
    Write-Host "$action $Id with WinGet"
    & $winget.Source $action --id $Id --exact --source winget
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 0x8A150061 -and $LASTEXITCODE -ne 0x8A15002B) {
        throw "WinGet could not set up $Id (exit $LASTEXITCODE)."
    }
    Refresh-Path
}

function Test-ToolVersion([string]$Command, [version]$Minimum) {
    $output = @(& $Command --version)
    return ($LASTEXITCODE -eq 0 -and $output[0] -match '^(?:gh version )?v?(\d+\.\d+\.\d+)(?:\s|$)' `
        -and [version]$Matches[1] -ge $Minimum)
}

Refresh-Path
foreach ($package in @(
    @{ Commands = @('git.exe'); Id = 'Git.Git' },
    @{ Commands = @('gh.exe'); Id = 'GitHub.cli'; Minimum = '2.87.0' },
    @{ Commands = @('age.exe', 'age-keygen.exe'); Id = 'FiloSottile.age'; Minimum = '1.4.0' },
    @{ Commands = @('jq.exe'); Id = 'jqlang.jq' }
)) {
    if (@($package.Commands | Where-Object { -not (Get-Command $_ -CommandType Application -ErrorAction SilentlyContinue) }).Count) {
        Install-Package $package.Id
    }
    $upgrade = $false
    foreach ($command in $package.Commands) {
        if (-not (Get-Command $command -CommandType Application -ErrorAction SilentlyContinue)) {
            throw "Could not find $command. Reopen PowerShell and run the launcher again."
        }
        if ($package.Minimum -and -not (Test-ToolVersion $command $package.Minimum)) { $upgrade = $true }
    }
    if ($upgrade) {
        Install-Package $package.Id -Upgrade
        foreach ($command in $package.Commands) {
            if (-not (Test-ToolVersion $command $package.Minimum)) {
                throw "$command $($package.Minimum) or newer is required. Check your PATH and reopen PowerShell."
            }
        }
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
$revision = & gh.exe api "repos/$repo/commits/main" --jq .sha
if ($LASTEXITCODE -ne 0 -or $revision -cnotmatch '^[0-9a-f]{40}$') { throw "Could not resolve main in $repo." }
$helper = & gh.exe api -H 'Accept: application/vnd.github.raw+json' "repos/$repo/contents/tools/enroll-node.sh?ref=$revision"
if ($LASTEXITCODE -ne 0 -or -not $helper) { throw "Sign in as the GitHub operator with access to $repo." }

$launcher = Join-Path ([IO.Path]::GetTempPath()) ("andotta-enroll-" + [Guid]::NewGuid() + '.sh')
$downloads = Join-Path $env:USERPROFILE 'Downloads'
if (-not (Test-Path -LiteralPath $downloads -PathType Container)) { $downloads = $env:USERPROFILE }
Push-Location -LiteralPath $downloads
try {
    [IO.File]::WriteAllText($launcher, ($helper -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
    $helperArgs = @('--check')
    if (-not $Check) { $helperArgs = @($Fleet.ToLowerInvariant(), $Node, $Mode.ToLowerInvariant()) }
    Write-Host "Using Andotta enrollment helper from $revision"
    & $bash --noprofile --norc ($launcher -replace '\\', '/') @helperArgs
    if ($LASTEXITCODE -ne 0) { throw "Enrollment helper stopped (exit $LASTEXITCODE). Check any printed Actions run before retrying." }
} finally {
    Pop-Location
    Remove-Item -LiteralPath $launcher -Force -ErrorAction SilentlyContinue
}
