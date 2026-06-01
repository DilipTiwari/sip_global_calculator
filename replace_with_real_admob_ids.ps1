# Replace Google AdMob TEST IDs with your REAL AdMob IDs for SIP Global Calculator.
# Run from the Flutter project root folder: sip_global_calculator

$ErrorActionPreference = "Stop"

$realAppId = "ca-app-pub-7377609480198522~4411204676"
$realBannerId = "ca-app-pub-7377609480198522/2805111984"
$realInterstitialId = "ca-app-pub-7377609480198522/7129545970"

function Require-File($Path) {
    if (!(Test-Path $Path)) { throw "Required file not found: $Path. Run this script from the project root folder." }
}

Require-File "lib/services/ad_service.dart"
Require-File "android/app/src/main/AndroidManifest.xml"

Write-Host "Updating lib/services/ad_service.dart with real AdMob ad unit IDs..." -ForegroundColor Cyan
$adServicePath = "lib/services/ad_service.dart"
$content = Get-Content $adServicePath -Raw

$content = [regex]::Replace($content, "static const String androidAppId\s*=\s*'[^']+';", "static const String androidAppId = '$realAppId';")
$content = [regex]::Replace($content, "static const String bannerAdUnitId\s*=\s*'[^']+';", "static const String bannerAdUnitId = '$realBannerId';")
$content = [regex]::Replace($content, "static const String interstitialAdUnitId\s*=\s*'[^']+';", "static const String interstitialAdUnitId = '$realInterstitialId';")

Set-Content -Path $adServicePath -Value $content -Encoding UTF8

Write-Host "Updating AndroidManifest.xml with real AdMob App ID..." -ForegroundColor Cyan
$manifestPath = "android/app/src/main/AndroidManifest.xml"
$manifest = Get-Content $manifestPath -Raw

if ($manifest -match 'com.google.android.gms.ads.APPLICATION_ID') {
    $manifest = [regex]::Replace(
        $manifest,
        '(<meta-data\s+android:name="com\.google\.android\.gms\.ads\.APPLICATION_ID"\s+android:value=")[^"]+("\s*/>)',
        "`$1$realAppId`$2"
    )
} else {
    $metadata = @"

        <meta-data
            android:name="com.google.android.gms.ads.APPLICATION_ID"
            android:value="$realAppId" />
"@
    $manifest = [regex]::Replace($manifest, '(<application[\s\S]*?>)', ("`$1" + $metadata), 1)
}

Set-Content -Path $manifestPath -Value $manifest -Encoding UTF8

Write-Host "Formatting files and fetching packages..." -ForegroundColor Cyan
dart format lib/services/ad_service.dart
flutter pub get

Write-Host "Real AdMob IDs added successfully." -ForegroundColor Green
Write-Host "Next test: flutter run -d emulator-5554" -ForegroundColor Cyan
Write-Host "Release APK: flutter build apk --release" -ForegroundColor Cyan
