#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Restore Windows configuration files from this repo to their system locations
.DESCRIPTION
    Reverse of sync-config.ps1: copies PowerShell profile, Neovim config, Windows Terminal
    settings, and AutoHotkey scripts from this repo back out to their live system locations.

    By default shows an interactive menu to pick which sections to restore. Use -All to
    restore everything non-interactively, or pass any combination of -Profile, -Nvim,
    -WinTerm, -Ahk, -Mpv, -PowerToys, -Installs, -Tweaks, -Opencode, -Claude, -Ssh, -AgentSession, -DefaultApps to restore specific sections.
.EXAMPLE
    .\restore-config.ps1
    .\restore-config.ps1 -All
    .\restore-config.ps1 -Profile -Ahk
    .\restore-config.ps1 -Installs
#>
[CmdletBinding()]
param(
    [switch]$All,
    [switch]$Profile,
    [switch]$Nvim,
    [switch]$WinTerm,
    [switch]$Ahk,
    [switch]$Mpv,
    [switch]$PowerToys,
    [switch]$Installs,
    [switch]$Fonts,
    [switch]$Ffmpeg,
    [switch]$PowerToysInstall,
    [switch]$Tweaks,
    [switch]$Opencode,
    [switch]$Claude,
    [switch]$Ssh,
    [switch]$AgentSession,
    [switch]$DefaultApps
)

Write-Host "=== Windows Configuration Restore ===" -ForegroundColor Magenta
# Windows-only config lives next to this script; config shared with Linux
# (nvim, mpv, opencode, claude, packages.tsv) lives at the repo root.
$ConfigRoot = $PSScriptRoot
$RepoRoot = Split-Path $PSScriptRoot -Parent

# winget "portable" packages (zoxide, fzf, ...) are meant to be reachable via a
# symlink in WinGet\Links or a PATH entry, but neither always happens — and an
# "already installed" result then leaves the command missing. Find the exe in the
# package folder and put that folder on the user PATH (and this session's).
function Add-WingetPackageToPath {
    param(
        [Parameter(Mandatory=$true)][string]$PackageId,
        [Parameter(Mandatory=$true)][string[]]$CommandNames
    )
    $env:PATH = @([Environment]::GetEnvironmentVariable('PATH','Machine'), [Environment]::GetEnvironmentVariable('PATH','User'), $env:PATH) -join ';'
    if ($CommandNames | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue }) { return }

    # Resolve the package folder first: -Recurse with a wildcard path filters instead of descending.
    $PackageDirs = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Directory -Filter "$($PackageId)_*" -ErrorAction SilentlyContinue
    $Exe = $PackageDirs | Get-ChildItem -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.BaseName -in ($CommandNames | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_) }) -and $_.Extension -eq '.exe' } |
        Select-Object -First 1
    if (-not $Exe) {
        Write-Host "  $PackageId reports installed, but its command isn't on PATH and its exe wasn't found." -ForegroundColor Red
        return
    }

    $Dir = $Exe.DirectoryName
    $UserPath = [Environment]::GetEnvironmentVariable('PATH', 'User')
    $Parts = if ($UserPath) { $UserPath.Split(';') | Where-Object { $_ } } else { @() }
    if (($Parts | ForEach-Object { $_.TrimEnd('\').ToLowerInvariant() }) -notcontains $Dir.TrimEnd('\').ToLowerInvariant()) {
        [Environment]::SetEnvironmentVariable('PATH', (($Parts + $Dir) -join ';'), 'User')
    }
    $env:PATH = "$env:PATH;$Dir"
    Write-Host "  Added to user PATH (open a new terminal): $Dir" -ForegroundColor Green
}

function Install-WingetPackageIfMissing {
    param(
        [string[]]$CommandNames = @(),
        # For apps that don't put an exe on PATH (e.g. Everything)
        [string[]]$Paths = @(),
        [Parameter(Mandatory=$true)][string]$PackageId,
        [Parameter(Mandatory=$true)][string]$DisplayName,
        # Exact version to install and pin; checked against `<command> --version`
        [string]$Version
    )

    $Found = $null
    foreach ($CommandName in $CommandNames) {
        $Found = Get-Command $CommandName -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($Found) { break }
    }
    if (-not $Found) {
        foreach ($Path in $Paths) {
            if (Test-Path $Path) { $Found = $Path; break }
        }
    }

    if ($Found) {
        if ($Version -and $Found -is [System.Management.Automation.CommandInfo]) {
            $line = (& $Found.Source --version 2>$null | Select-Object -First 1)
            if ($line -match '(\d+\.\d+\.\d+)' -and $Matches[1] -ne $Version) {
                Write-Host "$DisplayName $($Matches[1]) is installed, but $Version is wanted. Uninstall it and re-run to get $Version." -ForegroundColor Yellow
                return
            }
        }
        Write-Host "$DisplayName is already installed." -ForegroundColor Green
        return
    }

    $Winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $Winget) {
        Write-Host "winget is not available, so $DisplayName could not be installed automatically." -ForegroundColor Red
        return
    }

    Write-Host "Installing $DisplayName..." -ForegroundColor Cyan
    try {
        $VersionArgs = if ($Version) { @('--version', $Version) } else { @() }
        & $Winget.Source install --id $PackageId --exact @VersionArgs --accept-package-agreements --accept-source-agreements 2>&1 | ForEach-Object { Write-Host $_ }
        $code = $LASTEXITCODE
        if ($Version -and $code -eq 0) {
            # Pin so `winget upgrade --all` leaves the exact version alone
            & $Winget.Source pin add --id $PackageId --exact --version $Version 2>&1 | ForEach-Object { Write-Host $_ }
        }

        # winget exit codes that mean "nothing to do" — treat as success so the
        # restore loop keeps going on machines where the package is already current.
        $okCodes = @(
            0,
            -1978335189,  # APPINSTALLER_CLI_ERROR_UPDATE_NOT_APPLICABLE (no update)
            -1978335135,  # APPINSTALLER_CLI_ERROR_PACKAGE_ALREADY_INSTALLED
            -1978334975   # APPINSTALLER_CLI_ERROR_NO_APPLICABLE_INSTALLER (sometimes for already-installed)
        )
        if ($okCodes -contains $code) {
            Write-Host "$DisplayName is up to date." -ForegroundColor Green
            if ($CommandNames) { Add-WingetPackageToPath -PackageId $PackageId -CommandNames $CommandNames }
        } else {
            Write-Host "Failed to install $DisplayName (exit code $code). Continuing." -ForegroundColor Red
        }
    } catch {
        Write-Host "Error installing ${DisplayName}: $($_.Exception.Message). Continuing." -ForegroundColor Red
    }
}

# AutoHotkey can be installed machine-wide or per-user (winget may pick either).
$AhkRoots = @("$env:ProgramFiles\AutoHotkey", "$env:LOCALAPPDATA\Programs\AutoHotkey")

# The AutoHotkey folder that has v2 in it, or $null
function Get-AutoHotkeyRoot {
    $AhkRoots | Where-Object { Test-Path "$_\v2\AutoHotkey64.exe" } | Select-Object -First 1
}

function Test-AutoHotkeyV1 {
    [bool]($AhkRoots | Where-Object { (Test-Path "$_\AutoHotkeyU64.exe") -or (Test-Path "$_\v1*\AutoHotkeyU64.exe") })
}

# Synced JSON settings store the home folder as {{HOME}} (see sync-config.ps1).
function Restore-HomePath([string]$Path) {
    $Text = [IO.File]::ReadAllText($Path)
    if ($Text.Contains('{{HOME}}')) {
        [IO.File]::WriteAllText($Path, $Text.Replace('{{HOME}}', $env:USERPROFILE.Replace('\', '\\')), (New-Object Text.UTF8Encoding $false))
    }
}

# Decide which sections to run
$AnySwitch = $All -or $Profile -or $Nvim -or $WinTerm -or $Ahk -or $Mpv -or $PowerToys -or $Installs -or $Fonts -or $Ffmpeg -or $PowerToysInstall -or $Tweaks -or $Opencode -or $Claude -or $Ssh -or $AgentSession -or $DefaultApps
if ($All) {
    # -All intentionally excludes PowerToysInstall (heavy update); pass it explicitly when wanted.
    $DoProfile = $true; $DoNvim = $true; $DoWinTerm = $true; $DoAhk = $true; $DoMpv = $true; $DoPowerToys = $true; $DoInstalls = $true; $DoFonts = $true; $DoFfmpeg = $true; $DoPowerToysInstall = $false; $DoTweaks = $true; $DoOpencode = $true; $DoClaude = $true; $DoSsh = $true; $DoAgentSession = $true; $DoDefaultApps = $true
} elseif ($AnySwitch) {
    $DoProfile = [bool]$Profile
    $DoNvim = [bool]$Nvim
    $DoWinTerm = [bool]$WinTerm
    $DoAhk = [bool]$Ahk
    $DoMpv = [bool]$Mpv
    $DoPowerToys = [bool]$PowerToys
    $DoInstalls = [bool]$Installs
    $DoFonts = [bool]$Fonts
    $DoFfmpeg = [bool]$Ffmpeg
    $DoPowerToysInstall = [bool]$PowerToysInstall
    $DoTweaks = [bool]$Tweaks
    $DoOpencode = [bool]$Opencode
    $DoClaude = [bool]$Claude
    $DoSsh = [bool]$Ssh
    $DoAgentSession = [bool]$AgentSession
    $DoDefaultApps = [bool]$DefaultApps
} else {
    Write-Host "`nSelect what to restore:" -ForegroundColor Yellow
    Write-Host "  1) PowerShell profile"
    Write-Host "  2) Neovim config"
    Write-Host "  3) Windows Terminal settings"
    Write-Host "  4) AutoHotkey scripts"
    Write-Host "  5) mpv config"
    Write-Host "  6) PowerToys settings"
    Write-Host "  7) Installs (everything in packages.tsv with a winget id)"
    Write-Host "  8) Fonts (CaskaydiaMono Nerd Font)"
    Write-Host "  9) ffmpeg (>= 8.1, user PATH)"
    Write-Host " 10) PowerToys install/update (heavy; not included in 'All')"
    Write-Host " 11) Windows tweaks (dark mode, animation effects off, taskbar End Task, clipboard history)"
    Write-Host " 12) opencode config (~\.config\opencode)"
    Write-Host " 13) Claude Code config (~\.claude)"
    Write-Host " 14) SSH setup (Include ~\.ssh\hosts.conf in ~\.ssh\config; template if missing)"
    Write-Host " 15) agent-session (clone to ~\dev, build with cargo)"
    Write-Host " 16) Default apps: mpv for videos (one click in Settings)"
    Write-Host "  A) All (excludes PowerToys install)"
    Write-Host "  Q) Quit"
    Write-Host "Enter selection (e.g. '1,3' or 'A'):" -ForegroundColor Cyan -NoNewline
    $Choice = (Read-Host).Trim().ToUpper()

    if ($Choice -eq 'Q' -or [string]::IsNullOrWhiteSpace($Choice)) {
        Write-Host "Cancelled." -ForegroundColor Yellow
        return
    }

    $DoProfile = $false; $DoNvim = $false; $DoWinTerm = $false; $DoAhk = $false; $DoMpv = $false; $DoPowerToys = $false; $DoInstalls = $false; $DoFonts = $false; $DoFfmpeg = $false; $DoPowerToysInstall = $false; $DoTweaks = $false; $DoOpencode = $false; $DoClaude = $false; $DoSsh = $false; $DoAgentSession = $false; $DoDefaultApps = $false
    if ($Choice -eq 'A') {
        $DoProfile = $true; $DoNvim = $true; $DoWinTerm = $true; $DoAhk = $true; $DoMpv = $true; $DoPowerToys = $true; $DoInstalls = $true; $DoFonts = $true; $DoFfmpeg = $true; $DoTweaks = $true; $DoOpencode = $true; $DoClaude = $true; $DoSsh = $true; $DoAgentSession = $true; $DoDefaultApps = $true
    } else {
        $Parts = $Choice -split '[,\s]+' | Where-Object { $_ }
        foreach ($P in $Parts) {
            switch ($P) {
                '1'  { $DoProfile = $true }
                '2'  { $DoNvim = $true }
                '3'  { $DoWinTerm = $true }
                '4'  { $DoAhk = $true }
                '5'  { $DoMpv = $true }
                '6'  { $DoPowerToys = $true }
                '7'  { $DoInstalls = $true }
                '8'  { $DoFonts = $true }
                '9'  { $DoFfmpeg = $true }
                '10' { $DoPowerToysInstall = $true }
                '11' { $DoTweaks = $true }
                '12' { $DoOpencode = $true }
                '13' { $DoClaude = $true }
                '14' { $DoSsh = $true }
                '15' { $DoAgentSession = $true }
                '16' { $DoDefaultApps = $true }
                default { Write-Host "Ignoring unknown selection: $P" -ForegroundColor Red }
            }
        }
    }

    if (-not ($DoProfile -or $DoNvim -or $DoWinTerm -or $DoAhk -or $DoMpv -or $DoPowerToys -or $DoInstalls -or $DoFonts -or $DoFfmpeg -or $DoPowerToysInstall -or $DoTweaks -or $DoOpencode -or $DoClaude -or $DoSsh -or $DoAgentSession -or $DoDefaultApps)) {
        Write-Host "Nothing selected. Cancelled." -ForegroundColor Yellow
        return
    }
}

# 1. Restore PowerShell profile
if ($DoProfile) {
    Write-Host "`n--- Restoring PowerShell Profile ---" -ForegroundColor Yellow
    $ProfileSource = Join-Path $ConfigRoot "pwsh\Microsoft.PowerShell_profile.ps1"
    # Always target PowerShell 7's profile, even when this script runs under Windows PowerShell 5.1
    $ProfileTarget = Join-Path ([Environment]::GetFolderPath('MyDocuments')) "PowerShell\Microsoft.PowerShell_profile.ps1"
    $ProfileTargetDir = Split-Path $ProfileTarget -Parent

    if (!(Test-Path $ProfileTargetDir)) {
        New-Item -ItemType Directory -Path $ProfileTargetDir -Force | Out-Null
        Write-Host "Created PowerShell profile directory" -ForegroundColor Green
    }

    Write-Host "Restoring PowerShell profile from: $ProfileSource" -ForegroundColor Cyan
    Write-Host "Restoring to: $ProfileTarget" -ForegroundColor Cyan

    if (Test-Path $ProfileSource) {
        try {
            Copy-Item $ProfileSource $ProfileTarget -Force
            Write-Host "PowerShell profile restored successfully!" -ForegroundColor Green
        } catch {
            Write-Host "Error restoring PowerShell profile: $($_.Exception.Message)" -ForegroundColor Red
        }
    } else {
        Write-Host "Warning: PowerShell profile not found at $ProfileSource" -ForegroundColor Red
    }
}

# 2. Restore Neovim Configuration
if ($DoNvim) {
    Write-Host "`n--- Restoring Neovim Configuration ---" -ForegroundColor Yellow
    $SourceDir = Join-Path $RepoRoot "nvim"
    $TargetDir = "$env:LOCALAPPDATA\nvim"

    if (!(Test-Path $TargetDir)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    }

    Write-Host "Restoring Neovim config from: $SourceDir" -ForegroundColor Cyan
    Write-Host "Restoring to: $TargetDir" -ForegroundColor Cyan

    $ItemsToCopy = @(
        "init.lua",
        "lua"
    )

    foreach ($Item in $ItemsToCopy) {
        $SourcePath = Join-Path $SourceDir $Item
        $TargetPath = Join-Path $TargetDir $Item

        if (Test-Path $SourcePath) {
            if (Test-Path $TargetPath) {
                Write-Host "Updating existing: $Item" -ForegroundColor Yellow
                Remove-Item $TargetPath -Recurse -Force
            }

            Write-Host "Copying: $Item" -ForegroundColor Green
            Copy-Item $SourcePath $TargetPath -Recurse -Force
        } else {
            Write-Host "Warning: $Item not found in repo" -ForegroundColor Red
        }
    }
}

# 3. Restore Windows Terminal settings
if ($DoWinTerm) {
    Write-Host "`n--- Restoring Windows Terminal Settings ---" -ForegroundColor Yellow
    $WinTermSource = Join-Path $ConfigRoot "winterm\settings.json"
    $WinTermTarget = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
    $WinTermTargetDir = Split-Path $WinTermTarget -Parent

    Write-Host "Restoring Windows Terminal settings from: $WinTermSource" -ForegroundColor Cyan
    Write-Host "Restoring to: $WinTermTarget" -ForegroundColor Cyan

    if (Test-Path $WinTermSource) {
        if (!(Test-Path $WinTermTargetDir)) {
            Write-Host "Warning: Windows Terminal is not installed (target dir missing): $WinTermTargetDir" -ForegroundColor Red
        } else {
            try {
                Copy-Item $WinTermSource $WinTermTarget -Force
                Restore-HomePath $WinTermTarget
                Write-Host "Windows Terminal settings restored successfully!" -ForegroundColor Green
            } catch {
                Write-Host "Error restoring Windows Terminal settings: $($_.Exception.Message)" -ForegroundColor Red
            }

            # Make Windows Terminal the default terminal app (Settings > System > For developers > Terminal),
            # so pwsh/cmd launched from Explorer, Run, etc. open in it instead of the legacy console host
            try {
                $StartupKey = 'HKCU:\Console\%%Startup'
                if (!(Test-Path $StartupKey)) { New-Item -Path $StartupKey -Force | Out-Null }
                New-ItemProperty -Path $StartupKey -Name 'DelegationConsole'  -Value '{2EACA947-7F5F-4CFA-BA87-8F7FBEEFBE69}' -PropertyType String -Force | Out-Null
                New-ItemProperty -Path $StartupKey -Name 'DelegationTerminal' -Value '{E12CFF52-A866-4C77-9A90-F570A7AA2C6B}' -PropertyType String -Force | Out-Null
                Write-Host "Windows Terminal set as the default terminal app." -ForegroundColor Green
            } catch {
                Write-Host "Error setting Windows Terminal as default terminal app: $($_.Exception.Message)" -ForegroundColor Red
            }
        }
    } else {
        Write-Host "Warning: Windows Terminal settings not found at $WinTermSource" -ForegroundColor Red
    }
}

# 4. Restore AutoHotkey scripts
if ($DoAhk) {
    Write-Host "`n--- Restoring AutoHotkey Scripts ---" -ForegroundColor Yellow
    $AhkSourceDir = Join-Path $ConfigRoot "ahk"
    $AhkStartupDir = [Environment]::GetFolderPath('Startup')

    Write-Host "Restoring AutoHotkey scripts from: $AhkSourceDir" -ForegroundColor Cyan

    # Scripts in ahk\ need both versions; -Installs puts in v2, then v1 alongside it.
    $AhkV1 = Test-AutoHotkeyV1
    $AhkV2 = [bool](Get-AutoHotkeyRoot)

    if (-not ($AhkV1 -and $AhkV2)) {
        $Missing = @(if (-not $AhkV1) { 'v1' }; if (-not $AhkV2) { 'v2' }) -join ' and '
        Write-Host "AutoHotkey $Missing is not installed. Run restore-config.ps1 -Installs to install it." -ForegroundColor Yellow
    }

    if (Test-Path $AhkSourceDir) {
        $AhkFiles = Get-ChildItem "$AhkSourceDir\*.ahk" -ErrorAction SilentlyContinue
        if ($AhkFiles.Count -gt 0) {
            if (!(Test-Path $AhkStartupDir)) {
                New-Item -ItemType Directory -Path $AhkStartupDir -Force | Out-Null
            }

            foreach ($File in $AhkFiles) {
                $StartupPath = Join-Path $AhkStartupDir $File.Name
                Copy-Item $File.FullName $StartupPath -Force
                Write-Host "Restored to Startup: $($File.Name)" -ForegroundColor Green
            }
            Write-Host "AutoHotkey scripts restored successfully to: $AhkStartupDir" -ForegroundColor Green
        } else {
            Write-Host "No AutoHotkey scripts found in repo" -ForegroundColor Yellow
        }
    } else {
        Write-Host "Warning: ahk directory not found at $AhkSourceDir" -ForegroundColor Red
    }
}

# 5. Restore mpv config
if ($DoMpv) {
    Write-Host "`n--- Restoring mpv Config ---" -ForegroundColor Yellow
    $MpvSourceDir = Join-Path $RepoRoot "mpv"
    $MpvTargetDir = "$env:APPDATA\mpv"

    if (!(Test-Path $MpvTargetDir)) {
        New-Item -ItemType Directory -Path $MpvTargetDir -Force | Out-Null
    }

    Write-Host "Restoring mpv config from: $MpvSourceDir" -ForegroundColor Cyan
    Write-Host "Restoring to: $MpvTargetDir" -ForegroundColor Cyan

    $ItemsToCopy = @(
        "mpv.conf",
        "input.conf",
        "scripts"
    )

    foreach ($Item in $ItemsToCopy) {
        $SourcePath = Join-Path $MpvSourceDir $Item
        $TargetPath = Join-Path $MpvTargetDir $Item

        if (Test-Path $SourcePath) {
            if (Test-Path $TargetPath) {
                Write-Host "Updating existing: $Item" -ForegroundColor Yellow
                Remove-Item $TargetPath -Recurse -Force
            }

            Write-Host "Copying: $Item" -ForegroundColor Green
            Copy-Item $SourcePath $TargetPath -Recurse -Force
        } else {
            Write-Host "Warning: $Item not found in repo" -ForegroundColor Yellow
        }
    }
}

# 6. Restore PowerToys settings
if ($DoPowerToys) {
    Write-Host "`n--- Restoring PowerToys Settings ---" -ForegroundColor Yellow
    $PowerToysSourceDir = Join-Path $ConfigRoot "powertoys"
    $PowerToysTargetDir = "$env:LOCALAPPDATA\Microsoft\PowerToys"

    if (!(Test-Path $PowerToysTargetDir)) {
        New-Item -ItemType Directory -Path $PowerToysTargetDir -Force | Out-Null
    }

    Write-Host "Restoring PowerToys settings from: $PowerToysSourceDir" -ForegroundColor Cyan
    Write-Host "Restoring to: $PowerToysTargetDir" -ForegroundColor Cyan

    if (Test-Path $PowerToysSourceDir) {
        $SettingsFiles = Get-ChildItem -LiteralPath $PowerToysSourceDir -Recurse -Filter settings.json -File -ErrorAction SilentlyContinue
        if ($SettingsFiles) {
            foreach ($File in $SettingsFiles) {
                $RelativePath = $File.FullName.Substring($PowerToysSourceDir.Length).TrimStart('\')
                $TargetPath = Join-Path $PowerToysTargetDir $RelativePath
                $TargetParent = Split-Path $TargetPath -Parent

                if (!(Test-Path $TargetParent)) {
                    New-Item -ItemType Directory -Path $TargetParent -Force | Out-Null
                }

                Copy-Item $File.FullName $TargetPath -Force
                Restore-HomePath $TargetPath
                Write-Host "Restored: $RelativePath" -ForegroundColor Green
            }
            Write-Host "PowerToys settings restored successfully!" -ForegroundColor Green
        } else {
            Write-Host "Warning: No PowerToys settings.json files found in repo at $PowerToysSourceDir" -ForegroundColor Yellow
        }
    } else {
        Write-Host "Warning: PowerToys settings not found in repo at $PowerToysSourceDir" -ForegroundColor Yellow
    }
}

# 7. Install packages
if ($DoInstalls) {
    Write-Host "`n--- Installing Packages ---" -ForegroundColor Yellow
    # PowerToys is intentionally NOT in this bundle — its update is heavy.
    # Use option 10 / -PowerToysInstall to install or update it.
    # The list is shared with linux/restore-config.sh; rows with no winget id are Linux-only.
    # Note: don't name this $Installs — PowerShell variable names are case-insensitive,
    # so it would collide with the [switch]$Installs parameter and fail to convert.
    $PackagesFile = Join-Path $RepoRoot "packages.tsv"
    $InstallList = @(Get-Content $PackagesFile |
        Where-Object { $_ -and -not $_.StartsWith('#') } |
        ConvertFrom-Csv -Delimiter "`t" |
        Where-Object { $_.winget -ne '-' } |
        ForEach-Object {
            $Checks = $_.check -split ','
            $pkg = @{
                DisplayName  = $_.name
                PackageId    = $_.winget
                CommandNames = @($Checks | Where-Object { $_ -notmatch '\\' })
                Paths        = @($Checks | Where-Object { $_ -match '\\' } | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_) })
            }
            if ($_.version -ne '-') { $pkg.Version = $_.version }
            $pkg
        })
    foreach ($pkg in $InstallList) {
        try {
            Install-WingetPackageIfMissing @pkg -ErrorAction Continue
        } catch {
            Write-Host "Skipping $($pkg.DisplayName): $($_.Exception.Message)" -ForegroundColor Red
        }
    }

    # AutoHotkey v1, side by side with v2 (some scripts in ahk\ need each).
    # winget's AutoHotkey.AutoHotkey can only hold one version, so use v2's own
    # version installer, which puts v1 in Program Files\AutoHotkey\v1.x.
    $AhkV1Version = '1.1.37.02'
    # winget may install v2 machine-wide or per-user; v1 goes wherever v2 is.
    $AhkRoot = Get-AutoHotkeyRoot
    if (Test-AutoHotkeyV1) {
        Write-Host "AutoHotkey v1 is already installed." -ForegroundColor Green
    } elseif (-not $AhkRoot -or !(Test-Path "$AhkRoot\UX\install-version.ahk")) {
        Write-Host "AutoHotkey v1 needs AutoHotkey v2, which isn't in Program Files or %LOCALAPPDATA%\Programs. Skipping." -ForegroundColor Red
    } else {
        Write-Host "Installing AutoHotkey v1 ($AhkV1Version) alongside v2..." -ForegroundColor Cyan
        Write-Host "  Approve the AutoHotkey admin prompt, then click OK on its 'is now installed' message." -ForegroundColor Yellow
        try {
            Start-Process "$AhkRoot\v2\AutoHotkey64.exe" -ArgumentList "`"$AhkRoot\UX\install-version.ahk`"", $AhkV1Version -Wait
            if (Test-Path "$AhkRoot\v$AhkV1Version\AutoHotkeyU64.exe") {
                Write-Host "AutoHotkey v1 installed: $AhkRoot\v$AhkV1Version" -ForegroundColor Green
            } else {
                Write-Host "AutoHotkey v1 was not installed (prompt declined?). Continuing." -ForegroundColor Red
            }
        } catch {
            Write-Host "Error installing AutoHotkey v1: $($_.Exception.Message). Continuing." -ForegroundColor Red
        }
    }
}

# 8. Install Nerd Fonts
if ($DoFonts) {
    Write-Host "`n--- Installing Nerd Fonts ---" -ForegroundColor Yellow
    $FontDir = "$env:LOCALAPPDATA\Microsoft\Windows\Fonts"
    $RegPath = "HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts"

    $FontList = @(
        @{ Name = "CaskaydiaMono Nerd Font"; ZipName = "CascadiaMono"; InstalledPattern = "CaskaydiaMono*" }
    )

    if (!(Test-Path $FontDir)) { New-Item -ItemType Directory -Path $FontDir -Force | Out-Null }

    foreach ($Font in $FontList) {
        Write-Host "`n  $($Font.Name)" -ForegroundColor Yellow

        $AlreadyInstalled = Get-ChildItem $FontDir -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -like $Font.InstalledPattern }

        if ($AlreadyInstalled) {
            Write-Host "  Already installed." -ForegroundColor Green
            continue
        }

        $Url    = "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/$($Font.ZipName).zip"
        $TmpZip = Join-Path $env:TEMP "$($Font.ZipName).zip"
        $TmpDir = Join-Path $env:TEMP $Font.ZipName

        Write-Host "  Downloading from: $Url" -ForegroundColor Cyan
        try {
            Invoke-WebRequest $Url -OutFile $TmpZip -UseBasicParsing
            Expand-Archive $TmpZip -DestinationPath $TmpDir -Force

            $Installed = 0
            Get-ChildItem "$TmpDir\*.ttf" | ForEach-Object {
                $Dest = Join-Path $FontDir $_.Name
                Copy-Item $_.FullName $Dest -Force
                $RegName = $_.BaseName + " (TrueType)"
                Set-ItemProperty -Path $RegPath -Name $RegName -Value $Dest -Type String -Force
                $Installed++
            }

            Write-Host "  Installed $Installed font files." -ForegroundColor Green
        } catch {
            Write-Host "  Error installing $($Font.Name): $($_.Exception.Message)" -ForegroundColor Red
        } finally {
            Remove-Item $TmpZip, $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

# 9. Install / update ffmpeg (>= 8.1)
if ($DoFfmpeg) {
    Write-Host "`n--- Installing ffmpeg (>= 8.1) ---" -ForegroundColor Yellow
    $FfmpegScript = Join-Path $ConfigRoot "pwsh\install-ffmpeg.ps1"
    if (Test-Path $FfmpegScript) {
        try {
            & $FfmpegScript
        } catch {
            Write-Host "Error running install-ffmpeg.ps1: $($_.Exception.Message). Continuing." -ForegroundColor Red
        }
    } else {
        Write-Host "Warning: install-ffmpeg.ps1 not found at $FfmpegScript" -ForegroundColor Red
    }
}

# 10. Install / update PowerToys (heavy; opt-in)
if ($DoPowerToysInstall) {
    Write-Host "`n--- Installing PowerToys (heavy) ---" -ForegroundColor Yellow
    try {
        Install-WingetPackageIfMissing -CommandNames PowerToys.exe -PackageId Microsoft.PowerToys -DisplayName "PowerToys" -ErrorAction Continue
    } catch {
        Write-Host "Skipping PowerToys: $($_.Exception.Message)" -ForegroundColor Red
    }
}

# 11. Windows tweaks: dark mode, animation effects off, taskbar "End Task", clipboard history
if ($DoTweaks) {
    Write-Host "`n--- Applying Windows Tweaks ---" -ForegroundColor Yellow

    function Set-RegistryValue {
        param(
            [Parameter(Mandatory=$true)][string]$Path,
            [Parameter(Mandatory=$true)][string]$Name,
            [Parameter(Mandatory=$true)]$Value,
            [ValidateSet('DWord','String')][string]$Type = 'DWord',
            [string]$Label
        )
        if (-not $Label) { $Label = $Name }
        try {
            if (!(Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
            New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
            Write-Host "  $Label" -ForegroundColor Green
        } catch {
            Write-Host "  Failed: $Label - $($_.Exception.Message)" -ForegroundColor Red
        }
    }

    # Win32 helpers: apply the animation setting live and tell running apps the theme changed.
    if (-not ('WinTweakNative' -as [type])) {
        try {
            Add-Type -Namespace '' -Name 'WinTweakNative' -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll", SetLastError = true)]
public static extern bool SystemParametersInfo(uint uiAction, uint uiParam, System.IntPtr pvParam, uint fWinIni);

[System.Runtime.InteropServices.DllImport("user32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Auto)]
public static extern System.IntPtr SendMessageTimeout(System.IntPtr hWnd, uint Msg, System.IntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out System.UIntPtr lpdwResult);
'@ -ErrorAction Stop
        } catch {
            Write-Host "  Note: could not load Win32 helpers, applying registry values only." -ForegroundColor Yellow
        }
    }

    # --- Dark mode (apps + system chrome) ---
    Write-Host "`n  Dark mode:" -ForegroundColor Cyan
    $PersonalizeKey = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize"
    Set-RegistryValue -Path $PersonalizeKey -Name 'AppsUseLightTheme'   -Value 0 -Label 'Apps set to dark'
    Set-RegistryValue -Path $PersonalizeKey -Name 'SystemUsesLightTheme' -Value 0 -Label 'Taskbar/Start set to dark'

    # --- Animation effects off (Settings > Accessibility > Visual effects) ---
    # This toggle and nothing else: it leaves MinAnimate, TaskbarAnimations and the
    # Performance Options preset (VisualFXSetting) alone, exactly as Windows does.
    Write-Host "`n  Animation effects:" -ForegroundColor Cyan
    $AnimationSet = $false
    if ('WinTweakNative' -as [type]) {
        # SPI_SETCLIENTAREAANIMATION (0x1043) with pvParam = 0 is that toggle, off.
        # SPIF_UPDATEINIFILE|SPIF_SENDCHANGE = 3 persists it and notifies running apps.
        try {
            $AnimationSet = [WinTweakNative]::SystemParametersInfo(0x1043, 0, [System.IntPtr]::Zero, 3)
            if ($AnimationSet) { Write-Host "  Animation effects off" -ForegroundColor Green }
        } catch {
            Write-Host "  SystemParametersInfo failed: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
    if (-not $AnimationSet) {
        # Fallback: the toggle is backed by bit 0x02 of byte 4 of UserPreferencesMask.
        # Takes effect at next sign-in rather than immediately.
        try {
            $DesktopKey = "HKCU:\Control Panel\Desktop"
            $Mask = (Get-ItemProperty -Path $DesktopKey -Name 'UserPreferencesMask' -ErrorAction Stop).UserPreferencesMask
            if ($Mask.Count -ge 5) {
                $Mask[4] = $Mask[4] -band 0xFD
                Set-ItemProperty -Path $DesktopKey -Name 'UserPreferencesMask' -Value $Mask -Force
                Write-Host "  Animation effects off (registry; applies at next sign-in)" -ForegroundColor Green
            } else {
                Write-Host "  Failed: UserPreferencesMask is shorter than expected" -ForegroundColor Red
            }
        } catch {
            Write-Host "  Failed: animation effects - $($_.Exception.Message)" -ForegroundColor Red
        }
    }

    # --- Taskbar right-click "End task" ---
    Write-Host "`n  Taskbar End Task:" -ForegroundColor Cyan
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings" -Name 'TaskbarEndTask' -Value 1 -Label 'End task enabled in taskbar right-click menu'

    # --- Clipboard history (Win+V) ---
    Write-Host "`n  Clipboard history:" -ForegroundColor Cyan
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Clipboard" -Name 'EnableClipboardHistory' -Value 1 -Label 'Clipboard history on (Win+V)'

    # Nudge running apps to pick up the new theme.
    if ('WinTweakNative' -as [type]) {
        $Result = [System.UIntPtr]::Zero
        try {
            # HWND_BROADCAST = 0xFFFF, WM_SETTINGCHANGE = 0x1A, SMTO_ABORTIFHUNG = 0x2
            [void][WinTweakNative]::SendMessageTimeout([System.IntPtr]0xFFFF, 0x1A, [System.IntPtr]::Zero, 'ImmersiveColorSet', 2, 1000, [ref]$Result)
        } catch { }
    }

    Write-Host "`n  Applied. Restart Explorer (or sign out) for the taskbar changes to show." -ForegroundColor Yellow
    Write-Host "  Restart Explorer now with: Stop-Process -Name explorer -Force" -ForegroundColor Cyan
}

# 12. Restore opencode config
if ($DoOpencode) {
    Write-Host "`n--- Restoring opencode Config ---" -ForegroundColor Yellow
    # Files under $Root (relative), minus what opencode regenerates on startup
    # (node_modules, lockfiles, its own .gitignore) and restore backups.
    function Get-OpencodeFiles {
        param([Parameter(Mandatory=$true)][string]$Root)
        $Root = (Resolve-Path -LiteralPath $Root).Path.TrimEnd('\', '/')
        Get-ChildItem -LiteralPath $Root -Recurse -File -Force | ForEach-Object {
            $_.FullName.Substring($Root.Length + 1)
        } | Where-Object {
            $Parts = $_ -split '[\\/]'
            -not ($Parts -contains 'node_modules') -and
            $Parts[-1] -notin @('bun.lock', 'package-lock.json', '.gitignore') -and
            $Parts[-1] -notlike '*.bak.*'
        } | Sort-Object
    }

    # opencode uses the same layout as on Linux, so the repo copy is shared with
    # linux/sync-config.sh and linux/restore-config.sh.
    $XdgConfig = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { Join-Path $env:USERPROFILE ".config" }
    $SourceDir = Join-Path $RepoRoot "opencode"
    $TargetDir = Join-Path $XdgConfig "opencode"

    Write-Host "Restoring opencode config from: $SourceDir" -ForegroundColor Cyan
    Write-Host "Restoring to: $TargetDir" -ForegroundColor Cyan

    if (!(Test-Path $SourceDir)) {
        Write-Host "Warning: opencode config not found in repo" -ForegroundColor Red
    } else {
        # Files only present locally are left alone; restore never deletes.
        foreach ($Rel in Get-OpencodeFiles $SourceDir) {
            $Source = Join-Path $SourceDir $Rel
            $Target = Join-Path $TargetDir $Rel
            try {
                if ((Test-Path -LiteralPath $Target) -and ((Get-FileHash -LiteralPath $Source).Hash -eq (Get-FileHash -LiteralPath $Target).Hash)) {
                    Write-Host "  unchanged: $Rel" -ForegroundColor DarkGray
                    continue
                }
                $TargetParent = Split-Path $Target -Parent
                if (!(Test-Path $TargetParent)) { New-Item -ItemType Directory -Path $TargetParent -Force | Out-Null }
                if (Test-Path -LiteralPath $Target) {
                    $Backup = "$Target.bak.$(Get-Date -Format yyyyMMddHHmmss)"
                    Copy-Item -LiteralPath $Target $Backup -Force
                    Write-Host "  backed up: $Rel -> $(Split-Path $Backup -Leaf)" -ForegroundColor Yellow
                }
                Copy-Item -LiteralPath $Source $Target -Force
                Write-Host "  restored: $Rel" -ForegroundColor Green
            } catch {
                Write-Host "  failed: $Rel - $($_.Exception.Message)" -ForegroundColor Red
            }
        }

        if (!(Get-Command opencode -ErrorAction SilentlyContinue)) {
            Write-Host "opencode is not installed. Install it with: npm install -g @opencode/cli" -ForegroundColor Yellow
        }
    }
}

# 13. Restore Claude Code config
if ($DoClaude) {
    Write-Host "`n--- Restoring Claude Code Config ---" -ForegroundColor Yellow
    # Same layout as on Linux, so the repo copy is shared with linux/restore-config.sh.
    $SourceDir = Join-Path $RepoRoot "claude"
    $TargetDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE ".claude" }
    # Claude Code keeps UI state and MCP servers in .claude.json, which sits next
    # to ~/.claude (or inside CLAUDE_CONFIG_DIR) and is mostly its own runtime state.
    # global-config.json lists only the keys to merge into it.
    $GlobalConfig = if ($env:CLAUDE_CONFIG_DIR) { Join-Path $env:CLAUDE_CONFIG_DIR ".claude.json" } else { Join-Path $env:USERPROFILE ".claude.json" }

    Write-Host "Restoring Claude Code config from: $SourceDir" -ForegroundColor Cyan
    Write-Host "Restoring to: $TargetDir" -ForegroundColor Cyan

    if (!(Test-Path $SourceDir)) {
        Write-Host "Warning: Claude Code config not found in repo" -ForegroundColor Red
    } else {
        $SourceRoot = (Resolve-Path -LiteralPath $SourceDir).Path.TrimEnd('\', '/')
        $Files = Get-ChildItem -LiteralPath $SourceRoot -Recurse -File -Force | ForEach-Object {
            $_.FullName.Substring($SourceRoot.Length + 1)
        } | Where-Object { $_ -ne 'global-config.json' -and $_ -notlike '*.bak.*' } | Sort-Object

        # Files only present locally are left alone; restore never deletes.
        foreach ($Rel in $Files) {
            $Source = Join-Path $SourceDir $Rel
            $Target = Join-Path $TargetDir $Rel
            try {
                if ((Test-Path -LiteralPath $Target) -and ((Get-FileHash -LiteralPath $Source).Hash -eq (Get-FileHash -LiteralPath $Target).Hash)) {
                    Write-Host "  unchanged: $Rel" -ForegroundColor DarkGray
                    continue
                }
                $TargetParent = Split-Path $Target -Parent
                if (!(Test-Path $TargetParent)) { New-Item -ItemType Directory -Path $TargetParent -Force | Out-Null }
                if (Test-Path -LiteralPath $Target) {
                    $Backup = "$Target.bak.$(Get-Date -Format yyyyMMddHHmmss)"
                    Copy-Item -LiteralPath $Target $Backup -Force
                    Write-Host "  backed up: $Rel -> $(Split-Path $Backup -Leaf)" -ForegroundColor Yellow
                }
                Copy-Item -LiteralPath $Source $Target -Force
                Write-Host "  restored: $Rel" -ForegroundColor Green
            } catch {
                Write-Host "  failed: $Rel - $($_.Exception.Message)" -ForegroundColor Red
            }
        }

        $MergeSource = Join-Path $SourceDir "global-config.json"
        if (Test-Path -LiteralPath $MergeSource) {
            if (!(Get-Command node -ErrorAction SilentlyContinue)) {
                Write-Host "  skipped: global-config.json (needs node; run -Installs)" -ForegroundColor Yellow
            } else {
                # Merge key by key; MCP servers by name, so machine-only servers stay.
                # Windows can't spawn npx's .cmd shim directly, so wrap it in cmd /c.
                # Kept free of double quotes: Windows PowerShell 5.1 mangles them in native args.
                $MergeJs = @'
const fs = require('fs');
const [src, dst, win] = process.argv.slice(1);
const want = JSON.parse(fs.readFileSync(src, 'utf8'));
const live = fs.existsSync(dst) ? JSON.parse(fs.readFileSync(dst, 'utf8')) : {};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const changed = [];
for (const [key, value] of Object.entries(want)) {
  if (key === 'mcpServers') {
    live.mcpServers = live.mcpServers || {};
    for (let [name, server] of Object.entries(value)) {
      if (win === '1' && server.command === 'npx')
        server = { ...server, command: 'cmd', args: ['/c', 'npx', ...(server.args || [])] };
      if (!same(live.mcpServers[name], server)) { live.mcpServers[name] = server; changed.push('mcpServers.' + name); }
    }
  } else if (!same(live[key], value)) { live[key] = value; changed.push(key); }
}
if (changed.length && fs.existsSync(dst)) {
  const d = new Date(), p = (n) => String(n).padStart(2, '0');
  const stamp = d.getFullYear() + p(d.getMonth() + 1) + p(d.getDate()) + p(d.getHours()) + p(d.getMinutes()) + p(d.getSeconds());
  fs.copyFileSync(dst, dst + '.bak.' + stamp);
  console.log('backup ' + dst + '.bak.' + stamp);
}
if (changed.length) fs.writeFileSync(dst, JSON.stringify(live, null, 2));
for (const c of changed) console.log('merged ' + c);
'@
                $Out = @(node -e $MergeJs $MergeSource $GlobalConfig 1 2>&1)
                if ($LASTEXITCODE -ne 0) {
                    Write-Host "  failed: global-config.json - $($Out -join ' ')" -ForegroundColor Red
                } elseif ($Out.Count -eq 0) {
                    Write-Host "  unchanged: global-config.json -> $GlobalConfig" -ForegroundColor DarkGray
                } else {
                    foreach ($Line in $Out) {
                        if ($Line -like 'backup *') { Write-Host "  backed up: $(Split-Path $GlobalConfig -Leaf) -> $(Split-Path ($Line.Substring(7)) -Leaf)" -ForegroundColor Yellow }
                        else { Write-Host "  merged: $($Line.Substring(7)) -> $(Split-Path $GlobalConfig -Leaf)" -ForegroundColor Green }
                    }
                }
            }
        }

        if (!(Get-Command claude -ErrorAction SilentlyContinue)) {
            Write-Host "Claude Code is not installed. Install it with -Installs" -ForegroundColor Yellow
        }
    }
}

# 14. SSH setup: ~\.ssh\hosts.conf holds the aliases push/pull use
if ($DoSsh) {
    Write-Host "`n--- SSH Setup ---" -ForegroundColor Yellow
    # hosts.conf is machine-local and never in the repo (each site has its own
    # hosts); restore only creates it from the template when it's missing.
    # ~\.ssh\config only gains an Include line, so entries already in it keep working.
    $SshSource = Join-Path $RepoRoot "ssh\hosts.conf.example"
    $SshDir = Join-Path $env:USERPROFILE ".ssh"
    $SshTarget = Join-Path $SshDir "hosts.conf"
    $SshConfig = Join-Path $SshDir "config"

    if (!(Test-Path -LiteralPath $SshSource)) {
        Write-Host "Warning: ssh\hosts.conf.example not found in repo" -ForegroundColor Red
    } else {
        try {
            if (!(Test-Path $SshDir)) { New-Item -ItemType Directory -Path $SshDir -Force | Out-Null }
            if (Test-Path -LiteralPath $SshTarget) {
                Write-Host "  kept: hosts.conf (machine-local, never overwritten)" -ForegroundColor DarkGray
            } else {
                Copy-Item -LiteralPath $SshSource $SshTarget
                Write-Host "  created: hosts.conf from the template. Add your hosts: $SshTarget" -ForegroundColor Green
            }

            $Lines = if (Test-Path -LiteralPath $SshConfig) { @(Get-Content -LiteralPath $SshConfig) } else { @() }
            if ($Lines -match '^\s*Include\s+(~/\.ssh/)?hosts\.conf\s*$') {
                Write-Host "  unchanged: config (already includes hosts.conf)" -ForegroundColor DarkGray
            } else {
                if (Test-Path -LiteralPath $SshConfig) {
                    $Backup = "$SshConfig.bak.$(Get-Date -Format yyyyMMddHHmmss)"
                    Copy-Item -LiteralPath $SshConfig $Backup -Force
                    Write-Host "  backed up: config -> $(Split-Path $Backup -Leaf)" -ForegroundColor Yellow
                }
                # At the top, so the aliases apply everywhere and win over later entries.
                [IO.File]::WriteAllLines($SshConfig, [string[]](@('Include hosts.conf', '') + $Lines))
                Write-Host "  added: 'Include hosts.conf' at the top of config" -ForegroundColor Green
            }
        } catch {
            Write-Host "Error restoring SSH hosts: $($_.Exception.Message)" -ForegroundColor Red
        }
    }

    if (-not [Environment]::GetEnvironmentVariable('MIRROR_HOST', 'User')) {
        Write-Host "Set the default host for push/pull: set-env MIRROR_HOST <host>" -ForegroundColor Yellow
    }
}

# 15. agent-session: clone (or update) ~\dev\agent-session and build it with cargo
if ($DoAgentSession) {
    Write-Host "`n--- agent-session ---" -ForegroundColor Yellow
    $AsDir = Join-Path $env:USERPROFILE "dev\agent-session"
    # Pick up tools that -Installs just added to PATH.
    $env:PATH = @([Environment]::GetEnvironmentVariable('PATH', 'Machine'), [Environment]::GetEnvironmentVariable('PATH', 'User'), $env:PATH) -join ';'
    $AsMissing = @('git', 'cargo', 'rustup') | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) }
    if ($AsMissing) {
        Write-Host "Skipped: needs $($AsMissing -join ', ') (run -Installs, then a new terminal)" -ForegroundColor Red
    } else {
        if (Test-Path (Join-Path $AsDir '.git')) {
            Write-Host "Updating $AsDir" -ForegroundColor Cyan
            git -C $AsDir pull --ff-only
            if ($LASTEXITCODE -ne 0) { Write-Host "  Couldn't fast-forward (local commits?); building what's there." -ForegroundColor Yellow }
        } else {
            Write-Host "Cloning into $AsDir" -ForegroundColor Cyan
            New-Item -ItemType Directory -Path (Split-Path $AsDir -Parent) -Force | Out-Null
            git clone https://github.com/sambeebe/agent-session $AsDir
        }

        # SQLite is compiled in, so the build needs a C compiler. Without Visual Studio
        # Build Tools, use Rust's GNU toolchain with MinGW gcc (agent-session's README).
        $Vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
        $HasMsvc = (Test-Path $Vswhere) -and [bool](& $Vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)
        $AsToolchain = @()
        if (-not $HasMsvc) {
            if (Get-Command gcc -ErrorAction SilentlyContinue) {
                rustup toolchain install stable-x86_64-pc-windows-gnu --profile minimal
                $AsToolchain = @('+stable-x86_64-pc-windows-gnu')
            } else {
                Write-Host "Can't build: needs gcc (run -Installs) or Visual Studio Build Tools" -ForegroundColor Red
            }
        }
        if (-not (Test-Path (Join-Path $AsDir 'Cargo.toml'))) {
            Write-Host "Not built: no clone at $AsDir" -ForegroundColor Red
        } elseif ($HasMsvc -or $AsToolchain) {
            cargo @AsToolchain install --locked --path $AsDir
            if ($LASTEXITCODE -eq 0) { Write-Host "agent-session installed (~\.cargo\bin)" -ForegroundColor Green }
            else { Write-Host "agent-session build failed (cargo exit $LASTEXITCODE)" -ForegroundColor Red }
        }

        $FzfVersion = "$(fzf --version 2>$null)" -replace ' .*'
        if (-not $FzfVersion) { Write-Host "agent-session needs fzf 0.58+ at run time (run -Installs)" -ForegroundColor Yellow }
        elseif ([version]$FzfVersion -lt [version]'0.58') { Write-Host "fzf $FzfVersion is too old for agent-session (needs 0.58+)" -ForegroundColor Yellow }
    }
}

# 16. Default apps: mpv for video files (after -Installs, so mpv is there)
if ($DoDefaultApps) {
    Write-Host "`n--- Default Apps: mpv for videos ---" -ForegroundColor Yellow
    $VideoExts = '.mp4', '.mkv', '.mov', '.webm', '.avi', '.m4v', '.wmv', '.flv', '.mpg', '.mpeg', '.ts', '.m2ts', '.3gp', '.ogv'
    # What each type opens with now (newer builds keep it under UserChoiceLatest).
    $NotMpv = @($VideoExts | Where-Object {
        $Key = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\$_"
        $ProgId = (Get-ItemProperty "$Key\UserChoiceLatest\ProgId" -ErrorAction SilentlyContinue).ProgId
        if (-not $ProgId) { $ProgId = (Get-ItemProperty "$Key\UserChoice" -ErrorAction SilentlyContinue).ProgId }
        $ProgId -notmatch 'mpv'
    })
    $MpvExe = Get-Command mpv.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $NotMpv) {
        Write-Host "  unchanged: mpv already opens all $($VideoExts.Count) video types" -ForegroundColor DarkGray
    } elseif (-not $MpvExe) {
        Write-Host "mpv isn't installed (run -Installs)" -ForegroundColor Red
    } else {
        # Windows protects defaults with a hash, so a script can't set them. It can register
        # mpv for these types and open mpv's Default Apps page, where one click on
        # "Set default" makes it the default for all of them.
        $Machine = (Get-ItemProperty 'HKLM:\SOFTWARE\RegisteredApplications' -ErrorAction SilentlyContinue).mpv
        if ($Machine) {
            $Page = 'ms-settings:defaultapps?registeredAppMachine=mpv'
        } else {
            # Per-user registration. Keys are only created when missing: New-Item -Force on an
            # existing registry key would replace it, and some of these are shared with other apps.
            function Confirm-RegKey([string]$Path) { if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null } }
            $ProgIdKey = 'HKCU:\Software\Classes\mpv.video'
            Confirm-RegKey "$ProgIdKey\shell\open\command"
            Confirm-RegKey "$ProgIdKey\DefaultIcon"
            Set-Item -LiteralPath $ProgIdKey -Value 'Video (mpv)'
            Set-Item -LiteralPath "$ProgIdKey\shell\open\command" -Value ('"{0}" "%1"' -f $MpvExe.Source)
            Set-Item -LiteralPath "$ProgIdKey\DefaultIcon" -Value ('"{0}",0' -f $MpvExe.Source)
            $CapKey = 'HKCU:\Software\mpv\Capabilities'
            Confirm-RegKey "$CapKey\FileAssociations"
            Set-ItemProperty -LiteralPath $CapKey -Name ApplicationName -Value 'mpv'
            Set-ItemProperty -LiteralPath $CapKey -Name ApplicationDescription -Value 'mpv media player'
            foreach ($Ext in $VideoExts) {
                Set-ItemProperty -LiteralPath "$CapKey\FileAssociations" -Name $Ext -Value 'mpv.video'
                Confirm-RegKey "HKCU:\Software\Classes\$Ext\OpenWithProgids"
                Set-ItemProperty -LiteralPath "HKCU:\Software\Classes\$Ext\OpenWithProgids" -Name 'mpv.video' -Value ''
            }
            Confirm-RegKey 'HKCU:\Software\RegisteredApplications'
            Set-ItemProperty -LiteralPath 'HKCU:\Software\RegisteredApplications' -Name 'mpv' -Value 'Software\mpv\Capabilities'
            Write-Host "  registered mpv for $($VideoExts.Count) video types (this user)" -ForegroundColor Green
            $Page = 'ms-settings:defaultapps?registeredAppUser=mpv'
        }
        Write-Host "  not mpv yet: $($NotMpv -join ' ')" -ForegroundColor Yellow
        Write-Host "  Opening mpv's page in Default Apps: click 'Set default' at the top." -ForegroundColor Cyan
        Start-Process $Page
    }
}

Write-Host "`n=== Configuration Restore Complete ===" -ForegroundColor Magenta
Write-Host "Restored from: $RepoRoot" -ForegroundColor Cyan
