# Windows PowerShell 5.1 and PowerShell 7. Keep settings local when piped to iex.
& {
    $ErrorActionPreference = 'Stop'
    $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Host '[Windows] Approve the administrator prompt to install SSH for all users.'
        $ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
        $argsPS = '-NoProfile -Command "irm https://raw.githubusercontent.com/andotta/installers/main/pq-ssh.ps1 -ErrorAction Stop | iex"'
        $proc = Start-Process -FilePath $ps -Verb RunAs -ArgumentList $argsPS -Wait -PassThru
        if ($proc.ExitCode -ne 0) { throw 'SSH installation failed. Run the same command in an administrator terminal to see details.' }
        Write-Host 'SSH installed. Fully close Windows Terminal and reopen CMD or PowerShell. Check: ssh -V'
        return
    }

    function Assert-PqSsh([string] $bin) {
        $ssh = Join-Path $bin 'ssh.exe'
        $keygen = Join-Path $bin 'ssh-keygen.exe'
        $probe = New-Item -ItemType Directory -Path (Join-Path $bin ([guid]::NewGuid()))
        try {
            # ssh -V writes to stderr. Start-Process also preserves -N "" on PS 5.1.
            $log = Join-Path $probe.FullName 'version.txt'
            $proc = Start-Process -FilePath $ssh -ArgumentList '-V' -RedirectStandardError $log -NoNewWindow -Wait -PassThru
            $version = Get-Content -LiteralPath $log -Raw
            if ($proc.ExitCode -ne 0 -or !$version -or $version -cnotmatch '^OpenSSH_(\d+\.\d+)(?:p\d+)?(?:,|\s|$)' -or
                [version]$Matches[1] -lt [version]'10.6') { throw "OpenSSH 10.6+ required: $version" }
            $keys = & $ssh -Q key
            if ($LASTEXITCODE -ne 0 -or $keys -cnotcontains 'ssh-mldsa44-ed25519') {
                throw 'Missing ssh-mldsa44-ed25519 support.'
            }
            $proc = Start-Process -FilePath $keygen -WorkingDirectory $probe.FullName `
                -ArgumentList '-q -t mldsa44-ed25519 -N "" -f probe' -Wait -PassThru -NoNewWindow
            $pub = Get-Content -LiteralPath (Join-Path $probe.FullName 'probe.pub') -Raw
            if ($proc.ExitCode -ne 0 -or $pub -cnotmatch '^ssh-mldsa44-ed25519 ') {
                throw 'Failed to generate an ssh-mldsa44-ed25519 test key.'
            }
            Write-Host "[Windows] Verified $($version.Trim()) and ssh-mldsa44-ed25519."
        } finally {
            Remove-Item -LiteralPath $probe.FullName -Recurse -Force
        }
    }

    switch ($env:PROCESSOR_ARCHITECTURE) {
        'AMD64' {
            $platform = '64-bit'
            $sha256 = '72af905d9b890c0d3f9d5107dad790cc9a6218d9fd66514556cb790e5ea91875'
        }
        'ARM64' {
            $platform = 'arm64'
            $sha256 = '6cc5b9c246d3419efe8ecbd210edc7ae0049d54375ec39bdc531593f3cf5416f'
        }
        default { throw 'Run this command in 64-bit Windows PowerShell on x64 or ARM64.' }
    }

    # Machine PATH must never point at user-writable files or Git's full usr\bin.
    $base = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'Andotta PQ SSH'
    $target = Join-Path $base "2.56.1.2-$platform"
    $bin = Join-Path $target 'usr\bin'
    if (!(Test-Path -LiteralPath $target)) {
        Write-Host '[Windows] Downloading the Git for Windows OpenSSH client bundle...'
        $stage = New-Item -ItemType Directory -Path (Join-Path $base ([guid]::NewGuid())) -Force
        try {
            $url = "https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.2/Git-2.56.1.2-$platform.tar.bz2"
            $archive = Join-Path $stage.FullName 'git.tar.bz2'
            & "$env:SystemRoot\System32\curl.exe" -fsSL --retry 2 -o $archive $url
            if ($LASTEXITCODE -ne 0 -or (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $sha256) {
                throw 'Download failed or SHA-256 mismatch.'
            }
            $bundle = New-Item -ItemType Directory -Path (Join-Path $stage.FullName 'bundle')
            & "$env:SystemRoot\System32\tar.exe" -xf $archive -C $bundle.FullName `
                usr/bin/ssh.exe usr/bin/ssh-keygen.exe usr/bin/ssh-keyscan.exe usr/bin/scp.exe usr/bin/sftp.exe `
                usr/bin/ssh-add.exe usr/bin/ssh-agent.exe 'usr/bin/msys-*.dll' usr/lib/ssh `
                etc/nsswitch.conf etc/ssh/ssh_config usr/share/licenses/openssh
            if ($LASTEXITCODE -ne 0) { throw 'Failed to extract OpenSSH.' }
            Assert-PqSsh (Join-Path $bundle.FullName 'usr\bin')
            [IO.Directory]::Move($bundle.FullName, $target)
        } finally {
            Remove-Item -LiteralPath $stage.FullName -Recurse -Force
        }
    }
    Assert-PqSsh $bin

    # Preserve unexpanded references such as %SystemRoot% and the registry value type.
    $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Control\Session Manager\Environment', $true)
    try {
        $old = $key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
        $others = $old.Split(';') | Where-Object { $_.Trim().Trim('"').TrimEnd('\') -ne $bin }
        $new = (@($bin) + $others) -join ';'
        if ($new -cne $old) {
            $key.SetValue('Path', $new, $key.GetValueKind('Path'))
            if (!('Andotta.EnvironmentChange' -as [type])) {
                Add-Type -Namespace Andotta -Name EnvironmentChange -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll", CharSet=System.Runtime.InteropServices.CharSet.Unicode)]
public static extern System.IntPtr SendMessageTimeout(System.IntPtr hwnd, uint msg, System.IntPtr wparam, string lparam, uint flags, uint timeout, out System.IntPtr result);
'@
            }
            $result = [IntPtr]::Zero
            [void][Andotta.EnvironmentChange]::SendMessageTimeout([IntPtr]65535, 26, [IntPtr]::Zero, 'Environment', 2, 5000, [ref]$result)
        }
    } finally {
        $key.Dispose()
    }
    Write-Host "[Windows] Installed in $bin. Fully close and reopen terminals, then run: ssh -V"
}
