# Thousand'ın Windows sürümünü derleme klasöründen kalıcı yerine kurar (kullanıcıya özel, yönetici gerekmez):
#   %LOCALAPPDATA%\Programs\Thousand\thousand.exe
# Masaüstü kısayolunu oraya çevirir ve "Thousand Esitleme" zamanlanmış görevini kurar: oturum açıkken 30 dakikada bir
# "thousand.exe --arka" çalışır (penceresiz; hesabı eşitler, yüzde yüz köprüsünü yazar, kapanır. Uygulama açıksa
# hiçbir şey yapmaz). Önce derle: flutter/ içinde  flutter build windows --release
# Çalıştır: powershell -ExecutionPolicy Bypass -File scripts\windows_kur.ps1
$ErrorActionPreference = 'Stop'
$kaynak = Join-Path $PSScriptRoot '..\flutter\build\windows\x64\runner\Release'
$hedef = Join-Path $env:LOCALAPPDATA 'Programs\Thousand'
if (-not (Test-Path (Join-Path $kaynak 'thousand.exe'))) { throw "Derleme yok: $kaynak" }
Get-Process thousand -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$hedef*" } | Stop-Process -Force
Start-Sleep -Milliseconds 500
New-Item -ItemType Directory -Force $hedef | Out-Null
robocopy $kaynak $hedef /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Kopyalanamadi (robocopy $LASTEXITCODE)" }
$exe = Join-Path $hedef 'thousand.exe'

$kisayol = 'C:\Ortak\Masaustu\Thousand.lnk'
if (-not (Test-Path (Split-Path $kisayol))) { $kisayol = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Thousand.lnk' }
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($kisayol)
$s.TargetPath = $exe; $s.WorkingDirectory = $hedef; $s.IconLocation = "$exe,0"; $s.Arguments = ''; $s.Save()

$eylem = New-ScheduledTaskAction -Execute $exe -Argument '--arka' -WorkingDirectory $hedef
$tetik = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) -RepetitionInterval (New-TimeSpan -Minutes 30)
$ayar = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 3)
Register-ScheduledTask -TaskName 'Thousand Esitleme' -Action $eylem -Trigger $tetik -Settings $ayar -Force `
  -Description 'Thousand: hesabi esitler ve yuzde yuz koprusunu yazar (penceresiz).' | Out-Null
"Kuruldu: $exe"
