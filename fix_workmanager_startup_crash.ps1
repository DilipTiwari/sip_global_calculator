# Fix AndroidX WorkManager auto-start crash on some release APK installs.
# Run from the Flutter project root: sip_global_calculator

$ErrorActionPreference = "Stop"
$manifest = "android\app\src\main\AndroidManifest.xml"

if (!(Test-Path $manifest)) {
  Write-Host "ERROR: AndroidManifest.xml not found. Run this script from the Flutter project root." -ForegroundColor Red
  exit 1
}

$backup = "$manifest.bak_workmanager_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
Copy-Item $manifest $backup -Force
Write-Host "Backup created: $backup" -ForegroundColor Cyan

$text = Get-Content -Raw $manifest

# Add tools namespace if missing.
if ($text -notmatch 'xmlns:tools=') {
  $text = $text -replace '<manifest\s+xmlns:android="http://schemas.android.com/apk/res/android"', '<manifest xmlns:android="http://schemas.android.com/apk/res/android" xmlns:tools="http://schemas.android.com/tools"'
}

$providerBlock = @'
        <!-- Prevent WorkManager auto-start crash on some release installs. -->
        <provider
            android:name="androidx.startup.InitializationProvider"
            android:authorities="${applicationId}.androidx-startup"
            tools:node="merge">
            <meta-data
                android:name="androidx.work.WorkManagerInitializer"
                tools:node="remove" />
        </provider>
'@

# Insert provider removal only once, inside <application>.
if ($text -notmatch 'androidx\.work\.WorkManagerInitializer') {
  $text = $text -replace '(\s*</application>)', "`r`n$providerBlock`r`n`$1"
}

Set-Content -Encoding UTF8 $manifest $text
Write-Host "WorkManager startup crash patch applied." -ForegroundColor Green
Write-Host "Now run:" -ForegroundColor Yellow
Write-Host "flutter clean" -ForegroundColor Yellow
Write-Host "flutter pub get" -ForegroundColor Yellow
Write-Host "flutter build apk --release --no-shrink" -ForegroundColor Yellow
