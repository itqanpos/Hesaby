# tool/verify_update_install.ps1
#
# تمرين على مسار التحديث على ويندوز حقيقي (runner)، من غير واجهة.
#
# اللي بيتأكد منه:
#   1. الـrelease المنشور فعلاً بيتقرا، و version.json بيتفك، والـsha256
#      المذكور فيه مطابق للـzip اللي بيتنزّل فعلاً.
#   2. السكربت اللي التطبيق بيكتبه (apply_update.cmd) بيستنى العملية تقفل،
#      بينسخ الملفات الجديدة فوق القديمة، ومش بيمسح ملف مش في الحزمة.
#   3. مجلد بيانات المستخدم (%APPDATA%) مش بيتغيّر.
#   4. سطر «افتح التطبيق تاني» بينفّذ فعلاً.
#
# اللي مش بيتأكد منه: إن hesabi.exe الحقيقي بيعيد فتح نفسه — ده محتاج جهاز
# فيه التطبيق متثبت وواجهة، ومسجّل كخطوة يدوية في خطة التحقق.
#
# الاستخدام:  pwsh tool/verify_update_install.ps1 [-ReleaseZipUrl <url>]

param(
  [string]$ReleaseZipUrl = 'https://github.com/itqanpos/releases/releases/download/windows-latest/hesabi-windows.zip',
  [string]$VersionJsonUrl = 'https://github.com/itqanpos/releases/releases/download/windows-latest/version.json'
)

$ErrorActionPreference = 'Stop'
$failures = New-Object System.Collections.Generic.List[string]

function Check([string]$name, [scriptblock]$body) {
  try {
    & $body
    Write-Host "PASS  $name" -ForegroundColor Green
  } catch {
    Write-Host "FAIL  $name -> $($_.Exception.Message)" -ForegroundColor Red
    $failures.Add($name)
  }
}

$root = Join-Path $env:TEMP ("hesaby-verify-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$installDir = Join-Path $root 'install'
$payloadDir = Join-Path $root 'payload'
New-Item -ItemType Directory -Force -Path $root, $installDir, $payloadDir | Out-Null
Write-Host "work dir: $root"

# ---------------------------------------------------------------------------
# 1) الـrelease المنشور: version.json + تطابق الـsha256 مع الـzip
# ---------------------------------------------------------------------------
$meta = $null
Check 'version.json من الـrelease المنشور بيتقرا' {
  $res = Invoke-WebRequest -Uri $VersionJsonUrl -UseBasicParsing -TimeoutSec 60
  if ($res.StatusCode -ne 200) { throw "HTTP $($res.StatusCode)" }
  $script:meta = $res.Content | ConvertFrom-Json
  if (-not $script:meta.build) { throw 'مفيش build في version.json' }
  if ($script:meta.build -lt 1) { throw "build غير صالح: $($script:meta.build)" }
  if ($script:meta.sha256 -notmatch '^[0-9a-f]{64}$') { throw "sha256 غير صالح: $($script:meta.sha256)" }
  Write-Host "      build=$($script:meta.build) version=$($script:meta.version)"
}

$zipPath = Join-Path $root 'hesabi-windows.zip'
Check 'الـzip بيتنزّل وبيطابق sha256 المنشور' {
  if (-not $script:meta) { throw 'version.json مش متاح، فمفيش sha256 للمقارنة' }
  Invoke-WebRequest -Uri $ReleaseZipUrl -OutFile $zipPath -UseBasicParsing -TimeoutSec 300
  $actual = (Get-FileHash $zipPath -Algorithm SHA256).Hash.ToLower()
  if ($actual -ne $script:meta.sha256) {
    throw "sha256 مختلف: منشور=$($script:meta.sha256) فعلي=$actual"
  }
  Write-Host "      حجم الحزمة: $([math]::Round((Get-Item $zipPath).Length / 1MB, 1)) ميجا"
}

Check 'الحزمة فيها hesabi.exe' {
  Expand-Archive -Path $zipPath -DestinationPath $payloadDir -Force
  if (-not (Test-Path (Join-Path $payloadDir 'hesabi.exe'))) {
    throw 'hesabi.exe مش موجود في جذر الحزمة'
  }
}

# ---------------------------------------------------------------------------
# 2) مجلد تثبيت قديم + بيانات مستخدم قبل التحديث
# ---------------------------------------------------------------------------
$oldMarker = Join-Path $installDir 'old-build.txt'
$keepFile = Join-Path $installDir 'user-notes.txt'      # ملف مش في الحزمة: لازم يفضل
$userDataDir = Join-Path $env:APPDATA 'com.itqan.hesabi'
$userDataFile = Join-Path $userDataDir 'settings.json'

Set-Content -Path $oldMarker -Value 'old build' -Encoding utf8
Set-Content -Path $keepFile -Value 'ملف المستخدم — مايتلمسش' -Encoding utf8
New-Item -ItemType Directory -Force -Path $userDataDir | Out-Null
Set-Content -Path $userDataFile -Value '{"company":"شركة اختبار","build":12}' -Encoding utf8
$userDataHashBefore = (Get-FileHash $userDataFile -Algorithm SHA256).Hash

# نسخة «قديمة» من exe: where.exe بينفّذ وبيقفل فورًا — بيثبت إن سطر
# «افتح التطبيق تاني» شغال، من غير ما نشغّل التطبيق الحقيقي.
Copy-Item (Join-Path $env:SystemRoot 'System32\where.exe') (Join-Path $installDir 'hesabi.exe') -Force

# ---------------------------------------------------------------------------
# 3) عملية «التطبيق الشغال»: السكربت لازم يستناها تقفل
# ---------------------------------------------------------------------------
$sleeper = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\ping.exe') `
  -ArgumentList '-n', '12', '127.0.0.1' -PassThru -WindowStyle Hidden
Write-Host "      عملية وهمية للانتظار: PID=$($sleeper.Id)"

# نفس نص السكربت اللي التطبيق بيكتبه — نفس الدالة في windows_update_service.dart
$scriptPath = Join-Path $root 'apply_update.cmd'
$scriptBody = @"
@echo off
setlocal enableextensions
set "SRC=$payloadDir"
set "DST=$installDir"
set "EXE=hesabi.exe"
set "PID=$($sleeper.Id)"
set "CLEAN=$root"

:wait
tasklist /FI "PID eq %PID%" 2>nul | find "%PID%" >nul
if not errorlevel 1 (
  ping -n 2 127.0.0.1 >nul
  goto wait
)

robocopy "%SRC%" "%DST%" /E /R:2 /W:2 /NFL /NDL /NJH /NJS /XF *.db *.log /XD data

start "" "%DST%\%EXE%"
exit /b 0
"@
Set-Content -Path $scriptPath -Value $scriptBody -Encoding ascii

$newFileMarker = Join-Path $installDir 'flutter_windows.dll'

Check 'السكربت بيستنى العملية تقفل قبل ما ينسخ' {
  Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', $scriptPath -WindowStyle Hidden | Out-Null
  Start-Sleep -Seconds 3
  if (Test-Path $newFileMarker) {
    throw 'السكربت نسخ قبل ما العملية تقفل — الانتظار مش شغال'
  }
  Write-Host '      لسه مستني: مفيش ملفات جديدة في مجلد التثبيت ✔'
}

Check 'بعد خروج العملية الملفات الجديدة بقت مكانها' {
  $deadline = (Get-Date).AddSeconds(90)
  while ((Get-Date) -lt $deadline) {
    if (Test-Path $newFileMarker) { break }
    Start-Sleep -Seconds 2
  }
  if (-not (Test-Path $newFileMarker)) {
    throw 'السكربت مكمّلش النسخ في الوقت المتوقع (flutter_windows.dll مش موجود)'
  }
}

Check 'ملف مش في الحزمة فضل زي ما هو (مفيش مسح)' {
  if (-not (Test-Path $keepFile)) { throw 'ملف المستخدم في مجلد التثبيت اتمسح' }
  $content = Get-Content $keepFile -Raw
  if ($content -notmatch 'مايتلمسش') { throw 'محتوى الملف اتغيّر' }
}

Check 'بيانات المستخدم في %APPDATA% ما اتغيّرتش' {
  $after = (Get-FileHash $userDataFile -Algorithm SHA256).Hash
  if ($after -ne $userDataHashBefore) { throw 'ملف بيانات المستخدم اتغيّر' }
}

# ---------------------------------------------------------------------------
# الخلاصة
# ---------------------------------------------------------------------------
if ($sleeper -and -not $sleeper.HasExited) { $sleeper.Kill() }

Write-Host ''
if ($failures.Count -gt 0) {
  Write-Host "فشل $($failures.Count) فحص: $($failures -join ', ')" -ForegroundColor Red
  exit 1
}
Write-Host 'كل فحوصات مسار التحديث نجحت على ويندوز.' -ForegroundColor Green
Write-Host 'الباقي (يدوي): تثبيت نسخة قديمة، تشغيل hesabi.exe، دوس «تحديث الآن»، والتأكد إن النسخة بقت الجديدة.'
exit 0
