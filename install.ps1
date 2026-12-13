# VODKA v0.7.0 with the Frame Warp + frame generation patch: one-command setup.
#
#   irm https://raw.githubusercontent.com/tomk134/vodka-fw/main/install.ps1 | iex
#
# What it does, in order:
#   1. asks for the folder of your own game dump (the one with game_scarlett_master.exe)
#   2. downloads VODKA v0.7.0 from skuza-oss/vodka and checks its SHA-256
#   3. runs VODKA's own scripts\get-runtimes.ps1 (D3D12, DLSS, Ray Reconstruction, Streamline, FSR, SDL3
#      from their publishers, each checked by that script)
#   4. downloads the patched build (vodka-fw.exe) and the settings, and checks their SHA-256
#   5. copies nvngx_latewarp.dll from your own THE FINALS install if it finds one (NVIDIA's file is not
#      downloaded or included; without it everything works except Frame Warp)
#   6. writes play.cmd / launch.ps1 and the settings
# Nothing is installed system-wide. No game files are downloaded.
#
# Without the questions: set VODKA_FW_GAME (game folder), VODKA_FW_DIR (install folder) and
# VODKA_FW_LATEWARP (path of nvngx_latewarp.dll, or "skip") before running it.
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $base = 'https://github.com/tomk134/vodka-fw/releases/download/v0.7.0-fw5'
    if ($env:VODKA_FW_BASE) { $base = $env:VODKA_FW_BASE.TrimEnd('/') }
    $vodkaZip = @{
        Url    = 'https://github.com/skuza-oss/vodka/releases/download/v0.7.0/vodka-win64.zip'
        Sha256 = '5b13c9a6b0df6579185e0d856c015afacced2a65d93d4817838ba18f98880a19'
    }
    $files = @{
        'vodka-fw.exe' = 'f4b5c94c18105faf4575ea7f7a7e898479f20a45eef113304bf6264dcb93abbd'
        'settings.ini' = '3675a1a8dd877ad263ceae9b2409b637445bcc116367cb1c5211d2e38c6fa2b0'
    }
    $gameExe = 'game_scarlett_master.exe'

    function Say([string]$text) { Write-Host $text -ForegroundColor Cyan }
    function Note([string]$text) { Write-Host "  $text" }
    function Get-Checked([string]$url, [string]$to, [string]$sha256) {
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $to
        $got = (Get-FileHash -Algorithm SHA256 -LiteralPath $to).Hash
        if ($got -ne $sha256.ToUpperInvariant()) {
            Remove-Item -LiteralPath $to -Force
            throw "checksum of $url is $got, expected ${sha256}: not installed"
        }
    }
    function Resolve-GameDir([string]$text) {
        if (-not $text) { return $null }
        $path = $text.Trim().Trim('"').Trim("'")
        if (-not $path) { return $null }
        if ((Split-Path -Leaf $path) -ieq $gameExe) { $path = Split-Path -Parent $path }
        if (Test-Path -LiteralPath (Join-Path $path $gameExe)) { return (Resolve-Path -LiteralPath $path).Path }
        return $null
    }

    if (-not [Environment]::Is64BitOperatingSystem) { throw 'VODKA needs 64-bit Windows.' }

    # --- the game ---------------------------------------------------------------------------------
    Say 'VODKA v0.7.0 + Frame Warp / frame generation patch'
    $gameDir = Resolve-GameDir $env:VODKA_FW_GAME
    if ($env:VODKA_FW_GAME -and -not $gameDir) { throw "VODKA_FW_GAME: no $gameExe in $($env:VODKA_FW_GAME)" }
    while (-not $gameDir) {
        $answer = Read-Host "Folder of your game dump (the one with $gameExe; you can drag it here)"
        $gameDir = Resolve-GameDir $answer
        if (-not $gameDir) { Write-Host "  no $gameExe there, try again (Ctrl+C stops)" -ForegroundColor Yellow }
    }
    Note "game:    $gameDir"

    $dir = $env:VODKA_FW_DIR
    if (-not $dir) { $dir = Join-Path $env:USERPROFILE 'Vodka-FW' }
    New-Item -ItemType Directory -Force $dir | Out-Null
    $dir = (Resolve-Path -LiteralPath $dir).Path
    Note "install: $dir"

    # --- the graphics card decides two settings ---------------------------------------------------
    $gpuName = ''
    $vramMb = 0
    $smi = Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue
    if ($smi) {
        $line = & $smi.Source --query-gpu=name,memory.total --format=csv,noheader,nounits 2>$null | Select-Object -First 1
        if ($line -match '^(.*),\s*(\d+)\s*$') { $gpuName = $Matches[1].Trim(); $vramMb = [int]$Matches[2] }
    }
    if (-not $gpuName) {
        $gpuName = (Get-CimInstance Win32_VideoController | Where-Object { $_.Name -match 'NVIDIA' } | Select-Object -First 1).Name
    }
    $frameGeneration = 'off'
    if ($gpuName -match 'RTX\s*50') { $frameGeneration = '4x' }
    elseif ($gpuName -match 'RTX\s*40') { $frameGeneration = '2x' }
    if ($gpuName) { Note "card:    $gpuName, $vramMb MB -> frame generation $frameGeneration" }
    else {
        Write-Host '  No NVIDIA card found. This setup is for RTX cards (DLSS, Reflex 2 Frame Warp); the game will' -ForegroundColor Yellow
        Write-Host '  start, but change Upscaler in the F10 menu and expect Frame Warp to do nothing.' -ForegroundColor Yellow
    }

    # --- VODKA v0.7.0 -----------------------------------------------------------------------------
    $temp = Join-Path ([IO.Path]::GetTempPath()) ("vodka-fw-" + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $temp | Out-Null
    try {
        Say 'Downloading VODKA v0.7.0 (skuza-oss/vodka)...'
        $zip = Join-Path $temp 'vodka-win64.zip'
        Get-Checked $vodkaZip.Url $zip $vodkaZip.Sha256
        $stage = Join-Path $temp 'vodka'
        Expand-Archive -LiteralPath $zip -DestinationPath $stage -Force
        # The shader replacements are this version's whole set: an older install's are removed first.
        $replacements = Join-Path $dir 'shader-replace'
        if (Test-Path -LiteralPath $replacements) { Remove-Item -LiteralPath $replacements -Recurse -Force }
        Copy-Item -Path (Join-Path $stage '*') -Destination $dir -Recurse -Force

        Say 'Downloading the patched build and its settings...'
        foreach ($name in $files.Keys) {
            Get-Checked "$base/$name" (Join-Path $temp $name) $files[$name]
        }
        Copy-Item -LiteralPath (Join-Path $temp 'vodka-fw.exe') -Destination (Join-Path $dir 'vodka-fw.exe') -Force

        Say 'Downloading the runtimes from their publishers (VODKA''s own get-runtimes.ps1)...'
        $getRuntimes = Join-Path $dir 'scripts\get-runtimes.ps1'
        $quoted = { param($s) "'" + $s.Replace("'", "''") + "'" }
        $command = "& $(& $quoted $getRuntimes) -Destination $(& $quoted $dir) -Components D3D12,DLSS,DLSSRR,Streamline,FSR,SDL3"
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $command
        if ($LASTEXITCODE -ne 0) { throw "get-runtimes.ps1 stopped with exit code $LASTEXITCODE (see its messages above)" }
        foreach ($need in 'D3D12\D3D12Core.dll', 'dlss\nvngx_dlss.dll', 'dlss\nvngx_dlssd.dll', 'streamline\sl.interposer.dll', 'SDL3.dll') {
            if (-not (Test-Path -LiteralPath (Join-Path $dir $need))) { throw "runtime missing after get-runtimes.ps1: $need" }
        }

        # --- NVIDIA's Frame Warp DLL: the user's own copy ----------------------------------------
        Say 'Frame Warp DLL (nvngx_latewarp.dll)...'
        $latewarpTo = Join-Path $dir 'dlss\nvngx_latewarp.dll'
        $latewarp = $null
        if ($env:VODKA_FW_LATEWARP -and $env:VODKA_FW_LATEWARP -ne 'skip') { $latewarp = $env:VODKA_FW_LATEWARP.Trim().Trim('"') }
        if (-not $latewarp -and $env:VODKA_FW_LATEWARP -ne 'skip') {
            $roots = @()
            try {
                $steam = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath
                if ($steam) {
                    $roots += $steam
                    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
                    if (Test-Path -LiteralPath $vdf) {
                        foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"')) {
                            $roots += $m.Groups[1].Value.Replace('\\', '\')
                        }
                    }
                }
            } catch {
                Note "Steam's folder was not read from the registry ($($_.Exception.Message)); looking no further for THE FINALS."
            }
            foreach ($root in ($roots | Select-Object -Unique)) {
                $candidate = Join-Path $root 'steamapps\common\THE FINALS\Engine\Plugins\Runtime\Nvidia\StreamlineCore\Binaries\ThirdParty\Win64\nvngx_latewarp.dll'
                if (Test-Path -LiteralPath $candidate) { $latewarp = $candidate; break }
            }
            if (-not $latewarp -and -not (Test-Path -LiteralPath $latewarpTo) -and -not $env:VODKA_FW_GAME) {
                Note 'Not found in a THE FINALS install. If you have the file, give its path; Enter skips it.'
                $answer = (Read-Host '  Path of nvngx_latewarp.dll').Trim().Trim('"')
                if ($answer) { $latewarp = $answer }
            }
        }
        if ($latewarp) {
            if (-not (Test-Path -LiteralPath $latewarp -PathType Leaf)) { throw "nvngx_latewarp.dll: no file at $latewarp" }
            $signature = Get-AuthenticodeSignature -LiteralPath $latewarp
            if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'NVIDIA') {
                throw "nvngx_latewarp.dll at $latewarp is not validly signed by NVIDIA (status $($signature.Status)): not copied"
            }
            Copy-Item -LiteralPath $latewarp -Destination $latewarpTo -Force
            Note "copied from $latewarp (signed by NVIDIA)"
        } elseif (Test-Path -LiteralPath $latewarpTo) {
            Note 'kept the one already in dlss\'
        } else {
            Write-Host '  Skipped. Everything else works; Frame Warp stays idle until nvngx_latewarp.dll' -ForegroundColor Yellow
            Write-Host "  (it ships with THE FINALS) is put in $dir\dlss" -ForegroundColor Yellow
        }

        # --- settings ----------------------------------------------------------------------------
        Say 'Settings...'
        $titleId = '7952987A'
        $manifest = Join-Path $gameDir 'MicrosoftGame.config'
        if (Test-Path -LiteralPath $manifest) {
            $found = [regex]::Match((Get-Content -LiteralPath $manifest -Raw), '<TitleId>\s*([0-9A-Fa-f]{1,8})\s*</TitleId>')
            if ($found.Success) { $titleId = ([Convert]::ToUInt32($found.Groups[1].Value, 16)).ToString('X8') }
        }
        $dataDir = Join-Path $env:APPDATA "Vodka\data\$titleId"
        New-Item -ItemType Directory -Force $dataDir | Out-Null
        $settings = Join-Path $dataDir 'settings.ini'
        $wanted = [ordered]@{
            upscaler           = 'dlss'
            upscaler_mode      = 'quality'
            ray_reconstruction = 'on'
            frame_generation   = $frameGeneration
            frame_generator    = 'dlss'
            reflex             = 'boost'
            frame_warp         = 'on'
            motion_blur        = 'off'
            aim_vignette       = 'off'
        }
        if (Test-Path -LiteralPath $settings) {
            $backup = "$settings.before-fw-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
            Copy-Item -LiteralPath $settings -Destination $backup
            Note "your settings were there already: kept a copy at $backup"
            $text = Get-Content -LiteralPath $settings -Raw
        } else {
            $text = Get-Content -LiteralPath (Join-Path $temp 'settings.ini') -Raw
        }
        foreach ($key in $wanted.Keys) {
            $line = "$key = $($wanted[$key])"
            $pattern = "(?m)^$([regex]::Escape($key))[ \t]*=[^\r\n]*"
            if ([regex]::IsMatch($text, $pattern)) { $text = [regex]::Replace($text, $pattern, $line) }
            elseif ($text -match '(?m)^\[picture\][^\r\n]*\r?\n') { $text = [regex]::Replace($text, '(?m)^(\[picture\][^\r\n]*\r?\n)', "`$1$line`r`n", 1) }
            else { $text = "[picture]`r`n$line`r`n" + $text }
        }
        [IO.File]::WriteAllText($settings, $text, (New-Object Text.UTF8Encoding $false))
        Note "settings: $settings"

        # --- launcher ----------------------------------------------------------------------------
        [IO.File]::WriteAllText((Join-Path $dir 'game-dir.txt'), "$gameDir`r`n", (New-Object Text.UTF8Encoding $false))
        # The size of the screen on the NVIDIA card, in real pixels (not scaled by the display's zoom).
        $resolution = ''
        try {
            $screen = Get-CimInstance Win32_VideoController |
                Where-Object { $_.CurrentHorizontalResolution -and $_.CurrentVerticalResolution } |
                Sort-Object { $_.Name -notmatch 'NVIDIA' } | Select-Object -First 1
            if ($screen) {
                $candidate = "$($screen.CurrentHorizontalResolution)x$($screen.CurrentVerticalResolution)"
                if ('3840x2160', '2560x1440', '1920x1080', '1664x936', '1280x720' -contains $candidate) { $resolution = $candidate }
            }
        } catch {
            Note "the screen's size was not read ($($_.Exception.Message)); VODKA picks the resolution"
        }
        $keptMips = ''
        if ($vramMb -ge 15000) { $keptMips = "`$env:LARP_KEPT_MIPS_MB = '2048'" }
        $launcher = @'
# Starts the game on VODKA v0.7.0's patched build (vodka-fw.exe). Written by install.ps1.
#   -Stock    run the unpatched vodka.exe instead
#   -NoWarp   no Frame Warp while frame generation runs
#   -Orbit 1  the warp moves the eye around the character as it turns (VODKA's own way; 0 to 1).
#             0, the default here, only turns the picture: nothing is uncovered beside the character.
#   -Pitch 1  the warp also makes the up/down turn it foretells from the stick (VODKA's own way; 0 to 1).
#             0, the default here: the picture is not pushed up or down by a turn the camera never makes.
#   -Intro    do not skip the intro
#   -Resolution 2560x1440   (3840x2160, 2560x1440, 1920x1080, 1664x936, 1280x720)
param([switch]$Intro, [string]$Resolution = '__RESOLUTION__', [switch]$Stock, [switch]$NoWarp,
    [string]$Orbit = '0', [string]$Pitch = '0')
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot

$gameDir = (Get-Content (Join-Path $here 'game-dir.txt') -TotalCount 1).Trim()
$title = Join-Path $gameDir 'game_scarlett_master.exe'
if (-not (Test-Path -LiteralPath $title)) { throw "no game at ${title}: fix game-dir.txt" }

# Only these switches: none taken over from the shell this is started in.
Get-ChildItem env:LARP_* | ForEach-Object { Remove-Item "env:$($_.Name)" }
$home_ = Join-Path $env:APPDATA 'Vodka'
$env:LARP_DATA_DIR = Join-Path $home_ 'data'
$env:LARP_CACHE_DIR = Join-Path $here 'cache'
$env:LARP_FRAME_RATE = '60'
if ($Resolution) { $env:LARP_RESOLUTION = $Resolution }
$env:LARP_DISPLAY_MODE = 'borderless'
$env:LARP_DLSS_PATH = Join-Path $here 'dlss'
$env:LARP_STREAMLINE_DIR = Join-Path $here 'streamline'
$env:LARP_FSR_PATH = Join-Path $here 'fsr'
$env:LARP_DLSS_PRESET = 'M'
$env:LARP_RR_PRESET = 'default'
__KEPT_MIPS__
# Reflex 2 Frame Warp together with frame generation (VODKA leaves the warp out otherwise).
$env:LARP_FRAME_WARP_WITH_FG = '1'
if ($NoWarp) { $env:LARP_FRAME_WARP_WITH_FG = '0' }
$env:LARP_FRAME_WARP_ORBIT = $Orbit
$env:LARP_FRAME_WARP_PITCH = $Pitch
# Add-ons you own, by store id, if the game does not see them:  $env:LARP_OWNED = 'ID1,ID2'
$exeName = 'vodka-fw.exe'
if ($Stock) { $exeName = 'vodka.exe' }

$logs = Join-Path $home_ 'logs'
New-Item -ItemType Directory -Force $env:LARP_CACHE_DIR, $env:LARP_DATA_DIR, $logs | Out-Null
$log = Join-Path $logs 'play.log'
Set-Location $here
$args_ = @('run', "`"$title`"", '--execute', '--')
if (-not $Intro) { $args_ += '-skipToIIS' }
Write-Host "VODKA ($exeName): $title"
Write-Host "saves: $($env:LARP_DATA_DIR)"
Write-Host "log:   $log"
$p = Start-Process -FilePath (Join-Path $here $exeName) -ArgumentList $args_ -NoNewWindow -PassThru `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err"
$null = $p.Handle
$p.WaitForExit()
Get-Content "$log.err" | Add-Content $log
Remove-Item -LiteralPath "$log.err"
Write-Host "exit $($p.ExitCode)"
exit $p.ExitCode
'@
        $launcher = $launcher.Replace('__RESOLUTION__', $resolution).Replace('__KEPT_MIPS__', $keptMips)
        [IO.File]::WriteAllText((Join-Path $dir 'launch.ps1'), ($launcher -replace "`r?`n", "`r`n"), (New-Object Text.ASCIIEncoding))
        $cmd = "@echo off`r`nstart `"VODKA`" /min powershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0launch.ps1`" %*`r`n"
        [IO.File]::WriteAllText((Join-Path $dir 'play.cmd'), $cmd, (New-Object Text.ASCIIEncoding))
    } finally {
        Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
    }

    Say 'Done.'
    Note "Start the game:  $dir\play.cmd"
    Note 'In game: F10 is the settings menu, F9 the overlay. Logs: %APPDATA%\Vodka\logs\play.log'
    Note 'Frame Warp with frame generation is experimental (NVIDIA does not support the two together).'
    Note 'play.cmd -NoWarp starts without it; play.cmd -Stock runs unpatched VODKA v0.7.0.'
}
