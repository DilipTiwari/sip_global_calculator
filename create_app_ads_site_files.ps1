# create_app_ads_site_files.ps1
# Creates free GitHub Pages website files for AdMob app-ads.txt verification.
# Run this inside a folder/repo named DilipTiwari.github.io

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$appAds = "google.com, pub-7377609480198522, DIRECT, f08c47fec0942fa0"
Set-Content -Path ".\app-ads.txt" -Value $appAds -Encoding ASCII

$indexHtml = @'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>SIP Global Calculator</title>
</head>
<body style="font-family: Arial, sans-serif; max-width: 760px; margin: 40px auto; padding: 0 16px; line-height: 1.6;">
  <h1>SIP Global Calculator</h1>
  <p>SIP Global Calculator is an educational finance calculator app that helps users estimate SIP maturity value, currency rates, inflation-adjusted values, and share calculation results.</p>
  <p><a href="privacy.html">Privacy Policy</a></p>
  <p><a href="app-ads.txt">app-ads.txt</a></p>
</body>
</html>
'@
Set-Content -Path ".\index.html" -Value $indexHtml -Encoding UTF8

$privacyHtml = @'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Privacy Policy - SIP Global Calculator</title>
</head>
<body style="font-family: Arial, sans-serif; max-width: 760px; margin: 40px auto; padding: 0 16px; line-height: 1.6;">
  <h1>Privacy Policy</h1>
  <p><strong>App:</strong> SIP Global Calculator</p>
  <p>SIP Global Calculator is an educational finance calculator app. It does not provide investment advice and does not guarantee returns.</p>

  <h2>Information we collect</h2>
  <p>When a user signs up, the app may collect full name, email address, country, and state/region. This data is stored in Firebase to provide login, profile, and app access features.</p>
  <p>The app does not store user passwords in plain text. Password authentication is handled by Firebase Authentication.</p>

  <h2>Ads and third-party services</h2>
  <p>The app uses Google AdMob to show ads. AdMob may collect device identifiers, ad interaction data, and other data according to Google's policies.</p>

  <h2>How we use information</h2>
  <p>User information is used for account creation, login, app access, profile display, and app support.</p>

  <h2>Data deletion</h2>
  <p>Users may request deletion of their account and app data from inside the app where available, or by contacting the app owner.</p>

  <h2>Contact</h2>
  <p>For privacy questions or data deletion requests, contact: diliptiwari1dkt@gmail.com</p>

  <p>Last updated: June 2026</p>
</body>
</html>
'@
Set-Content -Path ".\privacy.html" -Value $privacyHtml -Encoding UTF8

Write-Host "Created app-ads.txt, index.html, and privacy.html successfully." -ForegroundColor Green
Write-Host "After pushing to GitHub Pages, check: https://DilipTiwari.github.io/app-ads.txt" -ForegroundColor Cyan
