# Aktualizace Tranzit
# Stáhne nejnovější verzi z GitHubu a nahraje ji do této složky.
$ErrorActionPreference = 'Stop'
$repo = 'TNedoma/openttd-moderni'
$dir = $PSScriptRoot
$host.UI.RawUI.WindowTitle = 'Aktualizace Tranzit'

function Konec($text, $chyba) {
    Write-Host ''
    if ($chyba) { Write-Host $text -ForegroundColor Red } else { Write-Host $text -ForegroundColor Green }
    Write-Host ''
    Read-Host 'Stiskni Enter pro zavření'
    exit
}

# Zápis do složky hry (Program Files vyžaduje práva správce)
try {
    $test = Join-Path $dir '.zapis-test'
    Set-Content -Path $test -Value 'x'
    Remove-Item $test
} catch {
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) {
        Write-Host 'Složka hry vyžaduje práva správce, Windows se zeptá na povolení...'
        Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
        exit
    }
    Konec "Do složky $dir nejde zapisovat." $true
}

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'

$mistni = '0'
$verzeSoubor = Join-Path $dir 'verze.txt'
if (Test-Path $verzeSoubor) { $mistni = (Get-Content $verzeSoubor -Raw).Trim() }

Write-Host 'Zjišťuji nejnovější verzi...'
try {
    $nova = (Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/$repo/main/tranzit/verze.txt").Content
    if ($nova -is [byte[]]) { $nova = [Text.Encoding]::UTF8.GetString($nova) }
    $nova = $nova.Trim()
} catch {
    Konec "Nepodařilo se spojit s GitHubem: $($_.Exception.Message)" $true
}
# Grafika má vlastní verzi a stahuje se jen při změně
$mistniG = '0'
$grafSoubor = Join-Path $dir 'verze_grafika.txt'
if (Test-Path $grafSoubor) { $mistniG = (Get-Content $grafSoubor -Raw).Trim() }
$novaG = $mistniG
try {
    $novaG = (Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/$repo/main/tranzit/verze_grafika.txt").Content
    if ($novaG -is [byte[]]) { $novaG = [Text.Encoding]::UTF8.GetString($novaG) }
    $novaG = $novaG.Trim()
} catch { }
$delena = (Test-Path (Join-Path $dir 'Tranzit.pck')) -and (Test-Path (Join-Path $dir 'grafika.pck'))

Write-Host "Nainstalovaná verze: $mistni   Nejnovější verze: $nova"
try { $jeNovejsi = [version]$nova -gt [version]$mistni } catch { $jeNovejsi = $nova -ne $mistni }
$novaGrafika = $delena -and ($novaG -ne $mistniG)
if (-not $jeNovejsi -and -not $novaGrafika) { Konec 'Máš nejnovější verzi, není co aktualizovat.' $false }

# Počkat, až se hra zavře
$hra = Join-Path $dir 'Tranzit.exe'
for ($i = 0; $i -lt 60; $i++) {
    $bezi = Get-Process Tranzit -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $hra }
    if (-not $bezi) { break }
    if ($i -eq 0) { Write-Host 'Čekám, až se hra zavře...' }
    Start-Sleep -Seconds 1
}
if ($bezi) { Konec 'Hra pořád běží. Zavři ji a spusť Aktualizovat.bat znovu.' $true }

$tmp = Join-Path $env:TEMP ('tranzit-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$zaklad = "https://raw.githubusercontent.com/$repo/main/tranzit"
try {
    if ($delena) {
        # Rychlá aktualizace: jen program hry (pár MB), grafika jen když se změnila
        $soubory = @('Tranzit.pck', 'CTI-ME.txt', 'aktualizace.ps1', 'verze.txt')
        if ($novaGrafika) {
            Write-Host 'Stahuji novou grafiku (desítky MB, chvíli to potrvá)...'
            $soubory = @('grafika.pck', 'verze_grafika.txt') + $soubory
        }
        Write-Host "Stahuji verzi $nova..."
        foreach ($f in $soubory) {
            Invoke-WebRequest -UseBasicParsing "$zaklad/soubory/$f" -OutFile (Join-Path $tmp $f)
        }
        if ((Get-Item (Join-Path $tmp 'Tranzit.pck')).Length -lt 100000) { throw 'Stažený soubor Tranzit.pck je neúplný.' }
        Write-Host 'Kopíruji nové soubory...'
        foreach ($f in $soubory) { Copy-Item -Path (Join-Path $tmp $f) -Destination (Join-Path $dir $f) -Force }
    } else {
        # Stará instalace (vše v jednom EXE): stáhne se celý balíček
        Write-Host "Stahuji celou hru, verzi $nova..."
        $zip = Join-Path $tmp 'Tranzit.zip'
        Invoke-WebRequest -UseBasicParsing "$zaklad/Tranzit.zip" -OutFile $zip
        Write-Host 'Rozbaluji...'
        $ven = Join-Path $tmp 'ven'
        Expand-Archive -Path $zip -DestinationPath $ven
        $zdroj = $ven
        $obsah = @(Get-ChildItem $ven)
        if ($obsah.Count -eq 1 -and $obsah[0].PSIsContainer) { $zdroj = $obsah[0].FullName }
        if (-not (Test-Path (Join-Path $zdroj 'Tranzit.exe'))) { throw 'Stažený balíček neobsahuje Tranzit.exe.' }
        Write-Host 'Kopíruji nové soubory...'
        Copy-Item -Path (Join-Path $zdroj '*') -Destination $dir -Recurse -Force
    }
    Get-ChildItem $dir -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
} catch {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Konec "Aktualizace se nepovedla: $($_.Exception.Message)" $true
}
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "Hotovo, nainstalována verze $nova. Spouštím hru..." -ForegroundColor Green
Start-Process -FilePath $hra -WorkingDirectory $dir
Start-Sleep -Seconds 2
