# C3 mod menu installer for One Armed Robber.
# Finds the game, downloads UE4SS from its official GitHub releases, and installs the mod.
# Run it by double-clicking Install.bat.

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'

$GameFolderName = 'One-armed robber'
$ModName = 'OARModMenu'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path

function Say($msg, $color = 'Gray') { Write-Host $msg -ForegroundColor $color }

function Find-GameWin64 {
    $roots = New-Object System.Collections.Generic.List[string]
    foreach ($key in 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam', 'HKCU:\Software\Valve\Steam') {
        try {
            $p = Get-ItemProperty -Path $key -ErrorAction Stop
            foreach ($v in $p.InstallPath, $p.SteamPath) { if ($v) { $roots.Add(($v -replace '/', '\')) } }
        } catch {}
    }
    $roots.Add("${env:ProgramFiles(x86)}\Steam")
    $roots.Add("$env:ProgramFiles\Steam")

    $libraries = New-Object System.Collections.Generic.List[string]
    foreach ($r in ($roots | Select-Object -Unique)) {
        if (-not (Test-Path $r)) { continue }
        $libraries.Add($r)
        $vdf = Join-Path $r 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) {
                $libraries.Add(($m.Groups[1].Value -replace '\\\\', '\'))
            }
        }
    }
    foreach ($lib in ($libraries | Select-Object -Unique)) {
        $win64 = Join-Path $lib "steamapps\common\$GameFolderName\OAR\Binaries\Win64"
        if (Test-Path (Join-Path $win64 'OAR-Win64-Shipping.exe')) { return $win64 }
    }
    return $null
}

function Pick-GameFolder {
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = "Couldn't find One Armed Robber automatically. Pick its install folder (the one with OAR.exe)."
    if ($dlg.ShowDialog() -ne 'OK') { return $null }
    $win64 = Join-Path $dlg.SelectedPath 'OAR\Binaries\Win64'
    if (Test-Path (Join-Path $win64 'OAR-Win64-Shipping.exe')) { return $win64 }
    return $null
}

function Show-Banner {
    $art = @(
        '     ___________',
        '    / ____/__  /',
        '   / /     /_ <',
        '  / /___ ___/ /',
        '  \____//____/'
    )
    # Left-to-right gradient: pink-red -> red -> dark red.
    $stops = @(@(255, 107, 122), @(255, 42, 64), @(122, 0, 16))
    $width = ($art | Measure-Object -Property Length -Maximum).Maximum
    $vt = $false
    try { $vt = $Host.UI.SupportsVirtualTerminal } catch {}
    $esc = [char]27
    Write-Host ''
    foreach ($line in $art) {
        if ($vt) {
            $sb = New-Object System.Text.StringBuilder
            for ($i = 0; $i -lt $line.Length; $i++) {
                $t = if ($width -gt 1) { $i / ($width - 1) } else { 0 }
                if ($t -le 0.5) { $a = $stops[0]; $b = $stops[1]; $u = $t / 0.5 }
                else { $a = $stops[1]; $b = $stops[2]; $u = ($t - 0.5) / 0.5 }
                $r = [int]($a[0] + ($b[0] - $a[0]) * $u)
                $g = [int]($a[1] + ($b[1] - $a[1]) * $u)
                $bl = [int]($a[2] + ($b[2] - $a[2]) * $u)
                [void]$sb.Append("$esc[1;38;2;$r;$g;${bl}m").Append($line[$i])
            }
            [void]$sb.Append("$esc[0m")
            Write-Host $sb.ToString()
        } else {
            $half = [Math]::Min($line.Length, [int]($width / 2))
            Write-Host $line.Substring(0, $half) -ForegroundColor Red -NoNewline
            Write-Host $line.Substring($half) -ForegroundColor DarkRed
        }
    }
    Write-Host ''
    Write-Host '  One Armed Robber mod menu installer' -ForegroundColor Red
    Write-Host '  made by C3  |  github.com/c3ondeck  |  ko-fi.com/c3ondeck' -ForegroundColor DarkGray
    Write-Host ''
}

try { $Host.UI.RawUI.WindowTitle = 'C3 Installer' } catch {}

try {
    Show-Banner

    if (Get-Process -Name 'OAR-Win64-Shipping' -ErrorAction SilentlyContinue) {
        throw 'One Armed Robber is running. Close the game and run the installer again.'
    }

    Get-Process -Name 'C3', 'C3Menu' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

    $win64 = Find-GameWin64
    if (-not $win64) { $win64 = Pick-GameFolder }
    if (-not $win64) { throw "Couldn't find One Armed Robber." }
    Say "Game found: $win64" Green

    # Re-launch as admin if the game folder isn't writable.
    try {
        $probe = Join-Path $win64 '.oar_write_test'
        [IO.File]::WriteAllText($probe, 'x'); Remove-Item $probe -Force
    } catch {
        $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if (-not $isAdmin) {
            Say 'Game folder needs admin rights, asking Windows...' Yellow
            Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$($MyInvocation.MyCommand.Path)`""
            exit
        }
        throw
    }

    # UE4SS: skip the download if it's already installed.
    $hasUE4SS = (Test-Path (Join-Path $win64 'ue4ss\UE4SS.dll')) -or (Test-Path (Join-Path $win64 'UE4SS.dll'))
    if ($hasUE4SS) {
        Say 'UE4SS is already installed, keeping it.' Green
    } else {
        Say 'Downloading UE4SS (official GitHub release)...'
        $headers = @{ 'User-Agent' = 'oar-mod-menu-installer' }
        $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/UE4SS-RE/RE-UE4SS/releases/latest' -Headers $headers
        $asset = $release.assets | Where-Object { $_.name -like 'UE4SS_v*.zip' } | Select-Object -First 1
        if (-not $asset) { $asset = $release.assets | Where-Object { $_.name -like 'zDEV-UE4SS*.zip' } | Select-Object -First 1 }
        if (-not $asset) { throw "Couldn't find a UE4SS download in release $($release.tag_name)." }
        $zip = Join-Path $env:TEMP $asset.name
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -Headers $headers -UseBasicParsing
        Say "Installing $($asset.name)..."
        Expand-Archive -Path $zip -DestinationPath $win64 -Force
        Remove-Item $zip -Force
        Say 'UE4SS installed.' Green
    }

    # Mods folder: new UE4SS layout is Win64\ue4ss\Mods, older is Win64\Mods.
    $modsDir = Join-Path $win64 'ue4ss\Mods'
    if (-not (Test-Path $modsDir)) {
        if (Test-Path (Join-Path $win64 'Mods')) { $modsDir = Join-Path $win64 'Mods' }
        else { New-Item -ItemType Directory -Path $modsDir -Force | Out-Null }
    }

    $src = Join-Path $Here $ModName
    if (-not (Test-Path $src)) { throw "The $ModName folder must sit next to this installer. Extract the whole zip first." }
    $dest = Join-Path $modsDir $ModName
    if (Test-Path $dest) {
        # Keep the user's config.lua (filled-in class names) on reinstall.
        $oldCfg = Join-Path $dest 'Scripts\config.lua'
        $keepCfg = if (Test-Path $oldCfg) { Get-Content $oldCfg -Raw } else { $null }
        Remove-Item $dest -Recurse -Force
    }
    Copy-Item $src $dest -Recurse -Force
    if ($keepCfg) { Set-Content -Path (Join-Path $dest 'Scripts\config.lua') -Value $keepCfg -NoNewline }

    # Make sure mods.txt enables it.
    $modsTxt = Join-Path $modsDir 'mods.txt'
    if (Test-Path $modsTxt) {
        # LineTraceMod (a UE4SS example mod) also uses F3, which C3 needs for Midas Touch.
        $lines = Get-Content $modsTxt | Where-Object { $_ -notmatch "^\s*$ModName\s*:" } | ForEach-Object { $_ -replace '^\s*LineTraceMod\s*:\s*1', 'LineTraceMod : 0' }
        $lines = @("$ModName : 1") + $lines
        Set-Content -Path $modsTxt -Value $lines
    }
    Say "Mod installed: $dest" Green

    # Hide UE4SS's own console and debug window: the C3 window replaces them.
    $ini = Join-Path $win64 'ue4ss\UE4SS-settings.ini'
    if (-not (Test-Path $ini)) { $ini = Join-Path $win64 'UE4SS-settings.ini' }
    if (Test-Path $ini) {
        $text = Get-Content $ini -Raw
        foreach ($k in 'ConsoleEnabled', 'GuiConsoleEnabled', 'GuiConsoleVisible') {
            $text = [regex]::Replace($text, "(?m)^(\s*$k\s*=\s*)\d+", '${1}0')
        }
        Set-Content -Path $ini -Value $text -NoNewline
        Say 'UE4SS windows hidden.' Green
    }

    # Build the C3 window with Windows' built-in .NET Framework compiler.
    $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
    $menuSrc = Join-Path $Here 'C3Menu\C3Menu.cs'
    $menuExe = Join-Path $dest 'C3.exe'
    if (-not (Test-Path $csc)) { throw "Couldn't find the .NET Framework 4 compiler (csc.exe)." }
    Say 'Building the C3 menu window...'
    $out = & $csc /nologo /target:winexe /optimize+ "/out:$menuExe" /r:System.Windows.Forms.dll /r:System.Drawing.dll "$menuSrc" 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $menuExe)) { throw "Building C3.exe failed:`n$($out -join "`n")" }
    Say 'C3 menu built.' Green

    # Steam app id, so the shortcut can start the game too.
    $common = Split-Path (Split-Path (Split-Path (Split-Path $win64)))   # ...\steamapps\common\One-armed robber -> ...\common
    $steamapps = Split-Path $common
    $appId = $null
    foreach ($acf in (Get-ChildItem -Path $steamapps -Filter 'appmanifest_*.acf' -ErrorAction SilentlyContinue)) {
        $raw = Get-Content $acf.FullName -Raw
        if ($raw -match '"installdir"\s+"One-armed robber"' -and $raw -match '"appid"\s+"(\d+)"') { $appId = $Matches[1]; break }
    }
    if ($appId) { Set-Content -Path (Join-Path $dest 'appid.txt') -Value $appId -NoNewline }

    # Desktop shortcut: opens the C3 window and starts the game.
    try {
        $shell = New-Object -ComObject WScript.Shell
        $lnk = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'C3 - One Armed Robber.lnk'))
        $lnk.TargetPath = $menuExe
        $lnk.Arguments = '--launch'
        $lnk.WorkingDirectory = $dest
        $lnk.IconLocation = (Join-Path $win64 'OAR-Win64-Shipping.exe') + ',0'
        $lnk.Description = 'C3 mod menu for One Armed Robber'
        $lnk.Save()
        Say 'Desktop shortcut created: "C3 - One Armed Robber"' Green
    } catch { Say "Couldn't create the desktop shortcut, skipping." Yellow }

    Say "`nDone. Use the 'C3 - One Armed Robber' desktop shortcut, or start the game normally:" Cyan
    Say "the C3 window opens with it. Insert or F1 shows / hides it.`n" Cyan
} catch {
    Say "`nInstall failed: $($_.Exception.Message)`n" Red
}

if (-not $env:OAR_NO_PAUSE) { Read-Host 'Press Enter to close' | Out-Null }
