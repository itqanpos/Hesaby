# tool/windows_update_smoke.ps1
#
# اختبار دخان لمسار التحديث على ويندوز: تنزيل (بيفترض إن الملف موجود) →
# استبدال → إعادة فتح التطبيق، وملفات المستخدم مش بتتلمس.
#
# بيشتغل على السكربت **الحقيقي** اللي التطبيق بيكتبه: بيولّده من
# `tool/print_update_script.dart` (نفس كود الإنتاج) مش نسخة مكتوبة بالإيد.
#
# الـ«exe» هنا ملف دُفعة صغير (`probe.cmd`) بيكتب علامة فيها محتوى
# `version.txt` وقت التشغيل — فلو العلامة فيها الإصدار الجديد، يبقى الاستبدال
# حصل **قبل** إعادة الفتح (الترتيب الصح)، ولو الملف مش موجود يبقى التطبيق
# مااتفتحش.
#
# الاستخدام:
#   pwsh tool/windows_update_smoke.ps1
#   pwsh tool/windows_update_smoke.ps1 -KeepArtifacts

param(
    [string]$WorkRoot = '',
    [switch]$KeepArtifacts
)

$ErrorActionPreference = 'Stop'
$failures = New-Object System.Collections.Generic.List[string]

function Check([string]$name, [scriptblock]$body) {
    try {
        & $body
        Write-Host "PASS  $name" -ForegroundColor Green
    } catch {
        $failures.Add("$name :: $($_.Exception.Message)")
        Write-Host "FAIL  $name :: $($_.Exception.Message)" -ForegroundColor Red
    }
}

if ([string]::IsNullOrWhiteSpace($WorkRoot)) {
    $WorkRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("hesaby-update-smoke-" + [guid]::NewGuid().ToString('N'))
}
$install = Join-Path $WorkRoot 'install'
$payload = Join-Path $WorkRoot 'payload'
$cleanup = Join-Path $WorkRoot 'cleanup'
$appData = Join-Path $WorkRoot 'appdata'

New-Item -ItemType Directory -Force -Path $install, $payload, $cleanup, $appData | Out-Null

# ─── التثبيت «القديم» ───
Set-Content -Path (Join-Path $install 'version.txt') -Value '1.0.0' -NoNewline
Set-Content -Path (Join-Path $install 'old-only.txt') -Value 'قديم' -NoNewline
New-Item -ItemType Directory -Force -Path (Join-Path $install 'data') | Out-Null
Set-Content -Path (Join-Path $install 'data\local.db') -Value 'بيانات المستخدم' -NoNewline
Set-Content -Path (Join-Path $appData 'settings.json') -Value '{"theme":"dark"}' -NoNewline

# ─── الحزمة «الجديدة» ───
Set-Content -Path (Join-Path $payload 'version.txt') -Value '2.0.0' -NoNewline
Set-Content -Path (Join-Path $payload 'new-only.txt') -Value 'جديد' -NoNewline

# الـexe الوهمي: بيكتب علامة فيها الإصدار اللي شافه وقت ما اشتغل.
$probe = Join-Path $install 'probe.cmd'
$marker = Join-Path $WorkRoot 'relaunch.txt'
@"
@echo off
set "V="
if exist "%~dp0version.txt" set /p V=<"%~dp0version.txt"
echo launched version=%V% > "$marker"
exit /b 0
"@ | Set-Content -Path $probe -Encoding ASCII

# ─── السكربت الحقيقي من التطبيق ───
$script = Join-Path $WorkRoot 'apply_update.cmd'
$pidToWait = 999999  # PID مش موجود: الاستنى بيرجع على طول
$dartArgs = @(
    'run', 'tool/print_update_script.dart',
    '--source', $payload,
    '--target', $install,
    '--exe', 'probe.cmd',
    '--pid', "$pidToWait",
    '--cleanup', $cleanup
)
if (-not (Get-Command dart -ErrorAction SilentlyContinue)) {
    throw 'dart مش على PATH — سكربت التوليد محتاج Flutter SDK'
}
$generated = & dart @dartArgs
if ($LASTEXITCODE -ne 0) { throw "dart run tool/print_update_script.dart فشل" }

# أي سطر قبل `@echo off` (زي "Running build hooks...") مش جزء من السكربت.
$start = -1
for ($i = 0; $i -lt $generated.Count; $i++) {
    if ($generated[$i] -match '^@echo off') { $start = $i; break }
}
if ($start -lt 0) { throw 'السكربت المتولّد مفيهوش @echo off' }
$generated = $generated[$start..($generated.Count - 1)]

Set-Content -Path $script -Value $generated -Encoding ASCII

Check 'السكربت اتولّد من كود الإنتاج وفيه robocopy' {
    $text = Get-Content $script -Raw
    if ($text -notmatch 'robocopy') { throw 'مفيش robocopy في السكربت' }
    if ($text -notmatch 'start ""') { throw 'مفيش إعادة فتح في السكربت' }
    if ($text -notmatch 'probe\.cmd') { throw 'اسم الـexe مش متغيّر' }
}

# ─── تشغيله زي ما التطبيق بيشغّله ───
& cmd /c "`"$script`""
if ($LASTEXITCODE -ne 0) { throw "apply_update.cmd رجع $LASTEXITCODE" }

# إعادة الفتح بتحصل بـ`start` (مفصولة)، فبنستنى العلامة تظهر.
$deadline = (Get-Date).AddSeconds(30)
while (-not (Test-Path $marker) -and (Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 300
}

Check 'ملفات الحزمة اتنسخت فوق القديمة' {
    $v = (Get-Content (Join-Path $install 'version.txt') -Raw).Trim()
    if ($v -ne '2.0.0') { throw "version.txt = $v" }
    if (-not (Test-Path (Join-Path $install 'new-only.txt'))) { throw 'new-only.txt مش موجود' }
}

Check 'ملف مش في الحزمة مااتمسحش' {
    if (-not (Test-Path (Join-Path $install 'old-only.txt'))) { throw 'old-only.txt اختفى' }
}

Check 'بيانات المستخدم مااتلمستش (data\ و %APPDATA%)' {
    $db = (Get-Content (Join-Path $install 'data\local.db') -Raw).Trim()
    if ($db -ne 'بيانات المستخدم') { throw "local.db اتغيّر: $db" }
    $settings = (Get-Content (Join-Path $appData 'settings.json') -Raw).Trim()
    if ($settings -notmatch 'dark') { throw "settings.json اتغيّر: $settings" }
}

Check 'التطبيق اتفتح تاني — وبعد الاستبدال' {
    if (-not (Test-Path $marker)) { throw 'مفيش علامة إعادة فتح' }
    $line = (Get-Content $marker -Raw).Trim()
    if ($line -notmatch 'version=2\.0\.0') { throw "العلامة: $line" }
}

if (-not $KeepArtifacts) {
    Remove-Item -Recurse -Force $WorkRoot -ErrorAction SilentlyContinue
} else {
    Write-Host "الملفات في: $WorkRoot"
}

if ($failures.Count -gt 0) {
    Write-Host ''
    Write-Host "فشل $($failures.Count):" -ForegroundColor Red
    $failures | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}

Write-Host ''
Write-Host 'كل خطوات التحديث عدّت.' -ForegroundColor Green
exit 0
