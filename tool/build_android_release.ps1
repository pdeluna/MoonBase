# Signed, obfuscated, per-ABI Android release.
# android/key.properties must exist. Copy build/symbols/<version> out of
# build/ before the next clean; those files decode crash stack traces.
$ErrorActionPreference = 'Stop'
Set-Location (Resolve-Path (Join-Path $PSScriptRoot '..'))

if (-not (Test-Path 'android\key.properties')) {
    Write-Error 'android/key.properties is missing. Release builds sign with that keystore.'
}

$versionLine = Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*(\S+)' |
    Select-Object -First 1
if (-not $versionLine) {
    Write-Error 'pubspec.yaml has no version.'
}
$version = $versionLine.Matches[0].Groups[1].Value
$symbols = Join-Path 'build\symbols' $version
New-Item -ItemType Directory -Force -Path $symbols | Out-Null

$env:GRADLE_USER_HOME = Join-Path $env:USERPROFILE '.gradle'

& fvm flutter build apk --release --split-per-abi --obfuscate "--split-debug-info=$symbols"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host ''
Write-Host "Symbols: $symbols"
Write-Host 'Copy that folder out of build/ before flutter clean. It decodes obfuscated crash stacks.'
Write-Host ''

$apks = @(
    Get-ChildItem 'build\app\outputs\flutter-apk\app-*-release.apk' |
        Where-Object { $_.Name -match 'armeabi|arm64|x86_64' } |
        Sort-Object Name
)
foreach ($apk in $apks) {
    '{0}  {1:N0} bytes' -f $apk.Name, $apk.Length
}

$arm64 = $apks | Where-Object { $_.Name -like '*arm64*' } | Select-Object -First 1
if (-not $arm64) {
    Write-Error 'No arm64 APK was produced.'
}

$sdk = $null
if (Test-Path 'android\local.properties') {
    $sdkLine = Select-String -Path 'android\local.properties' -Pattern '^sdk\.dir=(.+)$' |
        Select-Object -First 1
    if ($sdkLine) {
        $sdk = $sdkLine.Matches[0].Groups[1].Value.Trim().Replace('\\', '\')
    }
}
if (-not $sdk) { $sdk = $env:ANDROID_HOME }
if (-not $sdk) { $sdk = $env:ANDROID_SDK_ROOT }
if (-not $sdk) { $sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }

$apksigner = Get-ChildItem -Path (Join-Path $sdk 'build-tools') -Filter 'apksigner.bat' -Recurse -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending |
    Select-Object -First 1
if (-not $apksigner) {
    Write-Error "apksigner.bat not found under $sdk\build-tools"
}

& $apksigner.FullName verify --print-certs $arm64.FullName
exit $LASTEXITCODE
