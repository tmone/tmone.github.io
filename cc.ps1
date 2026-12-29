# Windows x64, PowerShell 5.1+. Only the bootstrap is public.
& {
    $oldPath = $env:Path
    $ProgressPreference = 'SilentlyContinue'
    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $false
    if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Use 64-bit PowerShell on Windows x64.' }

    function Test-TmoneLogin {
        $ErrorActionPreference = 'Continue'
        $user = & $gh api --hostname github.com user --jq .login 2>$null
        return ($LASTEXITCODE -eq 0 -and $user -eq 'tmone')
    }
    function Connect-Tmone {
        if (Test-TmoneLogin) { return }
        $ErrorActionPreference = 'Continue'
        & $gh auth switch -h github.com -u tmone 2>$null
        if ($LASTEXITCODE -eq 0 -and (Test-TmoneLogin)) { return }
        Write-Host 'Sign in as tmone. Enter the code shown in PowerShell on github.com/login/device.'
        Start-Process 'https://github.com/login/device'
        '' | & $gh auth login -h github.com -w
        if ($LASTEXITCODE -ne 0 -or !(Test-TmoneLogin)) {
            throw 'Could not verify tmone. Check the account and GH_TOKEN or GITHUB_TOKEN.'
        }
    }
    try {
        $gh = (Get-Command gh.exe -CommandType Application -ErrorAction Ignore | Select-Object -First 1).Source
        if (!$gh) {
            $dir = Join-Path $env:LOCALAPPDATA 'TmoneTools\gh-2.108.0'
            $gh = Join-Path $dir 'bin\gh.exe'
            if (!(Test-Path -LiteralPath $dir)) {
                Write-Host 'Installing GitHub CLI for this Windows user...'
                $zip = Join-Path $env:TEMP ([guid]::NewGuid().ToString()+'.zip')
                try {
                    Invoke-WebRequest -UseBasicParsing 'https://github.com/cli/cli/releases/download/v2.108.0/gh_2.108.0_windows_amd64.zip' -OutFile $zip
                    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne 'FBF16C540C4C167FD0B55DA15E52CD62EE47A36BDB54E3092583699EFF301EF7') { throw 'GitHub CLI download checksum mismatch.' }
                    Expand-Archive -LiteralPath $zip -DestinationPath $dir
                } finally {
                    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
                }
            }
            if ((Get-FileHash -LiteralPath $gh -Algorithm SHA256).Hash -ne '0F91A3524706CD8DD4842BA269D972952683E5380DBF73C86330195E7A6E8CAB') { throw 'Unexpected gh.exe. Nothing overwritten.' }
            $env:Path = "$dir\bin;$oldPath"
        }
        Connect-Tmone
        $route = 'repos/tmone/claude-private-archive/contents/install-all.ps1?ref=9485b07831a5f80a479d042089e5b851cbba3432'
        $src = & $gh api --hostname github.com $route --jq .content
        if ($LASTEXITCODE -ne 0 -or !$src) { throw 'Cannot download the private installer.' }
        $bytes = [Convert]::FromBase64String(($src -join ''))
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $hash = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','') }
        finally { $sha.Dispose() }
        if ($hash -ne '520F9B67B2FAE65EF76C0F4A35DA4979C603693B5C841C423ED3F3BAA5B43BA2') { throw 'Installer checksum mismatch.' }
        & ([scriptblock]::Create([Text.Encoding]::UTF8.GetString($bytes)))
    } finally {
        $env:Path = $oldPath
    }
}
