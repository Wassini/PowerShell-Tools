$ErrorActionPreference = 'Stop'

function Get-InstalledPwshVersion {
    $pwshCommand = Get-Command pwsh -ErrorAction SilentlyContinue
    if (-not $pwshCommand) {
        return $null
    }

    try {
        return (& $pwshCommand.Source -NoLogo -NoProfile -Command '$PSVersionTable.PSVersion.ToString()').Trim()
    }
    catch {
        return $null
    }
}

Write-Host 'Checking current PowerShell versions...' -ForegroundColor Cyan
Write-Host ("Current session version: {0}" -f $PSVersionTable.PSVersion)

$installedPwshVersion = Get-InstalledPwshVersion
if ($installedPwshVersion) {
    Write-Host ("Installed pwsh version: {0}" -f $installedPwshVersion)
}
else {
    Write-Host 'pwsh is not currently installed (or not on PATH).'
}

Write-Host "`nChecking latest stable PowerShell release on GitHub..." -ForegroundColor Cyan
try {
    $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/PowerShell/PowerShell/releases/latest' -Headers @{ 'User-Agent' = 'ps-update-script' }
}
catch {
    throw ("Failed to query GitHub releases API: {0}" -f $_.Exception.Message)
}

$latestVersionText = ($release.tag_name -replace '^v', '').Trim()
if (-not $latestVersionText) {
    throw 'GitHub release payload did not contain a valid tag_name.'
}

try {
    $latestVersionObj = [version]$latestVersionText
}
catch {
    throw ("Latest release tag '{0}' could not be parsed as a version." -f $latestVersionText)
}

Write-Host ("Latest stable release on GitHub: {0}" -f $latestVersionObj)

if ($latestVersionObj.Major -lt 7) {
    Write-Host ("Skipping update: latest available version is {0}, and updates are restricted to major version 7 or newer." -f $latestVersionObj) -ForegroundColor Yellow
    exit 0
}

if ($installedPwshVersion) {
    try {
        $installedPwshVersionObj = [version]$installedPwshVersion
        if ($installedPwshVersionObj -ge $latestVersionObj) {
            Write-Host ("No update needed: installed version {0} is already up to date." -f $installedPwshVersionObj) -ForegroundColor Green
            exit 0
        }
    }
    catch {
        Write-Warning ("Installed version '{0}' could not be parsed. Proceeding with update check." -f $installedPwshVersion)
    }
}

$arch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
$assetName = "PowerShell-{0}-win-{1}.msi" -f $latestVersionText, $arch
$asset = $release.assets | Where-Object { $_.name -eq $assetName } | Select-Object -First 1

if (-not $asset) {
    throw ("Could not find installer asset '{0}' in the latest GitHub release." -f $assetName)
}

$tempMsiPath = Join-Path $env:TEMP $asset.name
Write-Host ("`nDownloading installer: {0}" -f $asset.browser_download_url) -ForegroundColor Cyan
Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $tempMsiPath

Write-Host "Installing/upgrading PowerShell from GitHub release MSI..." -ForegroundColor Cyan
$installProcess = Start-Process -FilePath 'msiexec.exe' -ArgumentList "/i `"$tempMsiPath`" /passive /norestart" -Wait -PassThru
if ($installProcess.ExitCode -ne 0) {
    throw ("MSI install failed with exit code {0}." -f $installProcess.ExitCode)
}

Write-Host "`nRe-checking installed pwsh version..." -ForegroundColor Cyan
$updatedPwshVersion = Get-InstalledPwshVersion
if ($updatedPwshVersion) {
    Write-Host ("Updated installed pwsh version: {0}" -f $updatedPwshVersion) -ForegroundColor Green
}
else {
    Write-Warning 'PowerShell install finished, but pwsh was not found on PATH yet. You may need to restart your terminal/session.'
}
