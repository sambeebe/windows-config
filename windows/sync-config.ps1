#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Sync Windows configuration files
.DESCRIPTION
    Copies PowerShell profile, Neovim config, Windows Terminal settings, and AutoHotkey
    scripts from their live system locations into this repo.

    By default shows an interactive menu to pick which sections to sync. Use -All to sync
    everything non-interactively, or pass any combination of -Profile, -Nvim, -WinTerm,
    -Ahk, -Mpv, -PowerToys, -Opencode, -Claude to sync specific sections.
.EXAMPLE
    .\sync-config.ps1
    .\sync-config.ps1 -All
    .\sync-config.ps1 -Nvim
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
    [switch]$Opencode,
    [switch]$Claude
)

Write-Host "=== Windows Configuration Sync ===" -ForegroundColor Magenta
# Windows-only config lives next to this script; config shared with Linux
# (nvim, mpv, opencode, claude) lives at the repo root.
$ConfigRoot = $PSScriptRoot
$RepoRoot = Split-Path $PSScriptRoot -Parent

# The repo is public: synced JSON settings get the home folder written as {{HOME}};
# restore-config.ps1 puts the real path back.
function Protect-HomePath([string]$Path) {
    $HomeJson = [regex]::Escape($env:USERPROFILE.Replace('\', '\\'))
    $Text = [IO.File]::ReadAllText($Path)
    $New = [regex]::Replace($Text, $HomeJson, '{{HOME}}', 'IgnoreCase')
    if ($New -ne $Text) { [IO.File]::WriteAllText($Path, $New, (New-Object Text.UTF8Encoding $false)) }
}

# Decide which sections to run
$AnySwitch = $All -or $Profile -or $Nvim -or $WinTerm -or $Ahk -or $Mpv -or $PowerToys -or $Opencode -or $Claude
if ($All) {
    $DoProfile = $true; $DoNvim = $true; $DoWinTerm = $true; $DoAhk = $true; $DoMpv = $true; $DoPowerToys = $true; $DoOpencode = $true; $DoClaude = $true
} elseif ($AnySwitch) {
    $DoProfile = [bool]$Profile
    $DoNvim = [bool]$Nvim
    $DoWinTerm = [bool]$WinTerm
    $DoAhk = [bool]$Ahk
    $DoMpv = [bool]$Mpv
    $DoPowerToys = [bool]$PowerToys
    $DoOpencode = [bool]$Opencode
    $DoClaude = [bool]$Claude
} else {
    Write-Host "`nSelect what to sync:" -ForegroundColor Yellow
    Write-Host "  1) PowerShell profile"
    Write-Host "  2) Neovim config"
    Write-Host "  3) Windows Terminal settings"
    Write-Host "  4) AutoHotkey scripts"
    Write-Host "  5) mpv config"
    Write-Host "  6) PowerToys settings"
    Write-Host "  7) opencode config (~\.config\opencode)"
    Write-Host "  8) Claude Code config (~\.claude)"
    Write-Host "  A) All"
    Write-Host "  Q) Quit"
    Write-Host "Enter selection (e.g. '1,3' or 'A'):" -ForegroundColor Cyan -NoNewline
    $Choice = (Read-Host).Trim().ToUpper()

    if ($Choice -eq 'Q' -or [string]::IsNullOrWhiteSpace($Choice)) {
        Write-Host "Cancelled." -ForegroundColor Yellow
        return
    }

    $DoProfile = $false; $DoNvim = $false; $DoWinTerm = $false; $DoAhk = $false; $DoMpv = $false; $DoPowerToys = $false; $DoOpencode = $false; $DoClaude = $false
    if ($Choice -eq 'A') {
        $DoProfile = $true; $DoNvim = $true; $DoWinTerm = $true; $DoAhk = $true; $DoMpv = $true; $DoPowerToys = $true; $DoOpencode = $true; $DoClaude = $true
    } else {
        $Parts = $Choice -split '[,\s]+' | Where-Object { $_ }
        foreach ($P in $Parts) {
            switch ($P) {
                '1' { $DoProfile = $true }
                '2' { $DoNvim = $true }
                '3' { $DoWinTerm = $true }
                '4' { $DoAhk = $true }
                '5' { $DoMpv = $true }
                '6' { $DoPowerToys = $true }
                '7' { $DoOpencode = $true }
                '8' { $DoClaude = $true }
                default { Write-Host "Ignoring unknown selection: $P" -ForegroundColor Red }
            }
        }
    }

    if (-not ($DoProfile -or $DoNvim -or $DoWinTerm -or $DoAhk -or $DoMpv -or $DoPowerToys -or $DoOpencode -or $DoClaude)) {
        Write-Host "Nothing selected. Cancelled." -ForegroundColor Yellow
        return
    }
}

# 1. Copy PowerShell profile to pwsh directory
if ($DoProfile) {
    Write-Host "`n--- Copying PowerShell Profile to pwsh directory ---" -ForegroundColor Yellow
    $ProfileSource = "$env:USERPROFILE\Documents_LOCAL\PowerShell\Microsoft.PowerShell_profile.ps1"
    $PwshDir = Join-Path $ConfigRoot "pwsh"
    $ProfileTarget = Join-Path $PwshDir "Microsoft.PowerShell_profile.ps1"

    if (!(Test-Path $PwshDir)) {
        New-Item -ItemType Directory -Path $PwshDir -Force | Out-Null
        Write-Host "Created pwsh directory" -ForegroundColor Green
    }

    Write-Host "Copying PowerShell profile from: $ProfileSource" -ForegroundColor Cyan
    Write-Host "Copying to: $ProfileTarget" -ForegroundColor Cyan

    if (Test-Path $ProfileSource) {
        try {
            Copy-Item $ProfileSource $ProfileTarget -Force
            Write-Host "PowerShell profile copied successfully!" -ForegroundColor Green
        } catch {
            Write-Host "Error copying PowerShell profile: $($_.Exception.Message)" -ForegroundColor Red
        }
    } else {
        Write-Host "Warning: PowerShell profile not found at $ProfileSource" -ForegroundColor Red
    }
}

# 2. Sync Neovim Configuration
if ($DoNvim) {
    Write-Host "`n--- Syncing Neovim Configuration ---" -ForegroundColor Yellow
    $SourceDir = "$env:LOCALAPPDATA\nvim"
    $TargetDir = Join-Path $RepoRoot "nvim"
    if (!(Test-Path $TargetDir)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    }

    Write-Host "Syncing Neovim config from: $SourceDir" -ForegroundColor Cyan
    Write-Host "Syncing to: $TargetDir" -ForegroundColor Cyan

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
            Write-Host "Warning: $Item not found in source" -ForegroundColor Red
        }
    }
}

# 3. Copy Windows Terminal settings
if ($DoWinTerm) {
    Write-Host "`n--- Copying Windows Terminal Settings ---" -ForegroundColor Yellow
    $WinTermSource = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
    $WinTermDir = Join-Path $ConfigRoot "winterm"
    $WinTermTarget = Join-Path $WinTermDir "settings.json"

    if (!(Test-Path $WinTermDir)) {
        New-Item -ItemType Directory -Path $WinTermDir -Force | Out-Null
        Write-Host "Created winterm directory" -ForegroundColor Green
    }

    Write-Host "Copying Windows Terminal settings from: $WinTermSource" -ForegroundColor Cyan
    Write-Host "Copying to: $WinTermTarget" -ForegroundColor Cyan

    if (Test-Path $WinTermSource) {
        try {
            Copy-Item $WinTermSource $WinTermTarget -Force
            Protect-HomePath $WinTermTarget
            Write-Host "Windows Terminal settings copied successfully!" -ForegroundColor Green
        } catch {
            Write-Host "Error copying Windows Terminal settings: $($_.Exception.Message)" -ForegroundColor Red
        }
    } else {
        Write-Host "Warning: Windows Terminal settings not found at $WinTermSource" -ForegroundColor Red
    }
}

# 4. Sync AutoHotkey scripts
if ($DoAhk) {
    Write-Host "`n--- Syncing AutoHotkey Scripts ---" -ForegroundColor Yellow
    $AhkSourcePattern = @(
        "$env:USERPROFILE\*.ahk",
        "$env:USERPROFILE\Desktop\*.ahk"
    )
    $AhkTargetDir = Join-Path $ConfigRoot "ahk"

    if (!(Test-Path $AhkTargetDir)) {
        New-Item -ItemType Directory -Path $AhkTargetDir -Force | Out-Null
        Write-Host "Created ahk directory" -ForegroundColor Green
    }

    Write-Host "Syncing AutoHotkey scripts to: $AhkTargetDir" -ForegroundColor Cyan

    $AhkFiles = @()
    foreach ($Pattern in $AhkSourcePattern) {
        $Found = Get-ChildItem $Pattern -ErrorAction SilentlyContinue
        if ($Found) {
            $AhkFiles += $Found
        }
    }

    if ($AhkFiles.Count -gt 0) {
        foreach ($File in $AhkFiles) {
            $TargetPath = Join-Path $AhkTargetDir $File.Name
            Copy-Item $File.FullName $TargetPath -Force
            Write-Host "Synced: $($File.Name)" -ForegroundColor Green
        }
        Write-Host "AutoHotkey scripts synced successfully!" -ForegroundColor Green
    } else {
        Write-Host "No AutoHotkey scripts found to sync" -ForegroundColor Yellow
    }
}

# 5. Sync mpv config
if ($DoMpv) {
    Write-Host "`n--- Syncing mpv Config ---" -ForegroundColor Yellow
    $MpvSourceDir = "$env:APPDATA\mpv"
    $MpvTargetDir = Join-Path $RepoRoot "mpv"

    if (!(Test-Path $MpvTargetDir)) {
        New-Item -ItemType Directory -Path $MpvTargetDir -Force | Out-Null
        Write-Host "Created mpv directory" -ForegroundColor Green
    }

    Write-Host "Syncing mpv config from: $MpvSourceDir" -ForegroundColor Cyan
    Write-Host "Syncing to: $MpvTargetDir" -ForegroundColor Cyan

    $ItemsToCopy = @(
        "mpv.conf",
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
            Write-Host "Warning: $Item not found in source" -ForegroundColor Yellow
        }
    }
}

# 6. Sync PowerToys settings
if ($DoPowerToys) {
    Write-Host "`n--- Syncing PowerToys Settings ---" -ForegroundColor Yellow
    $PowerToysSourceDir = "$env:LOCALAPPDATA\Microsoft\PowerToys"
    $PowerToysTargetDir = Join-Path $ConfigRoot "powertoys"

    if (!(Test-Path $PowerToysTargetDir)) {
        New-Item -ItemType Directory -Path $PowerToysTargetDir -Force | Out-Null
        Write-Host "Created powertoys directory" -ForegroundColor Green
    }

    Write-Host "Syncing PowerToys settings from: $PowerToysSourceDir" -ForegroundColor Cyan
    Write-Host "Syncing to: $PowerToysTargetDir" -ForegroundColor Cyan

    if (Test-Path $PowerToysSourceDir) {
        Get-ChildItem -LiteralPath $PowerToysTargetDir -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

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
                Protect-HomePath $TargetPath
                Write-Host "Synced: $RelativePath" -ForegroundColor Green
            }
            Write-Host "PowerToys settings synced successfully!" -ForegroundColor Green
        } else {
            Write-Host "Warning: No PowerToys settings.json files found in $PowerToysSourceDir" -ForegroundColor Yellow
        }
    } else {
        Write-Host "Warning: PowerToys settings not found at $PowerToysSourceDir" -ForegroundColor Yellow
    }
}

# 7. Sync opencode config
if ($DoOpencode) {
    Write-Host "`n--- Syncing opencode Config ---" -ForegroundColor Yellow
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
    $SourceDir = Join-Path $XdgConfig "opencode"
    $TargetDir = Join-Path $RepoRoot "opencode"

    Write-Host "Syncing opencode config from: $SourceDir" -ForegroundColor Cyan
    Write-Host "Syncing to: $TargetDir" -ForegroundColor Cyan

    if (!(Test-Path $SourceDir)) {
        Write-Host "Warning: opencode config not found at $SourceDir" -ForegroundColor Red
    } else {
        $Files = @(Get-OpencodeFiles $SourceDir)

        # The repo is public. A provider key written inline (rather than as {env:VAR}
        # or {file:path}) must never be copied in. Report file:line only, never the value.
        $Secrets = @($Files | Where-Object { $_ -match '\.jsonc?$' } | ForEach-Object {
            $Rel = $_
            Select-String -LiteralPath (Join-Path $SourceDir $Rel) -Pattern '"(api_?key|token|secret|password)"\s*:\s*"[^"{]' |
                ForEach-Object { "  ${Rel}:$($_.LineNumber)" }
        })

        if ($Secrets.Count -gt 0) {
            Write-Host "Refusing to sync: these lines look like inline secrets (use {env:VAR} instead):" -ForegroundColor Red
            $Secrets | ForEach-Object { Write-Host $_ -ForegroundColor Red }
        } else {
            try {
                # Mirror, so files deleted locally disappear from the repo too.
                if (Test-Path $TargetDir) { Remove-Item $TargetDir -Recurse -Force }
                foreach ($Rel in $Files) {
                    $Target = Join-Path $TargetDir $Rel
                    $TargetParent = Split-Path $Target -Parent
                    if (!(Test-Path $TargetParent)) { New-Item -ItemType Directory -Path $TargetParent -Force | Out-Null }
                    Copy-Item -LiteralPath (Join-Path $SourceDir $Rel) $Target -Force
                    Write-Host "Copying: $Rel" -ForegroundColor Green
                }
            } catch {
                Write-Host "Error syncing opencode config: $($_.Exception.Message)" -ForegroundColor Red
            }
        }
    }
}

# 8. Sync Claude Code config
if ($DoClaude) {
    Write-Host "`n--- Syncing Claude Code Config ---" -ForegroundColor Yellow
    # ~/.claude is mostly Claude Code's own state (credentials, history, sessions,
    # caches), so only these hand-written paths are synced. skills\synced and
    # skills\.trash belong to the claude.ai skill sync. mods\ holds plugin mods
    # (loaded via CLAUDE_CODE_PLUGIN_DIRS in settings.json), minus what Claude Code
    # generates in them on load. claude\global-config.json in the repo is
    # maintained by hand and left alone (see restore-config.ps1).
    $ClaudePaths = @('settings.json', 'keybindings.json', 'CLAUDE.md', 'statusline.sh',
                     'commands', 'agents', 'hooks', 'output-styles', 'skills', 'mods')
    function Get-ClaudeFiles {
        param([Parameter(Mandatory=$true)][string]$Root)
        $Root = (Resolve-Path -LiteralPath $Root).Path.TrimEnd('\', '/')
        @(foreach ($P in $ClaudePaths) {
            $Full = Join-Path $Root $P
            if (Test-Path -LiteralPath $Full -PathType Leaf) { $P }
            elseif (Test-Path -LiteralPath $Full -PathType Container) {
                Get-ChildItem -LiteralPath $Full -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($Root.Length + 1) }
            }
        }) | Where-Object {
            $Parts = $_ -split '[\\/]'
            -not ($Parts[0] -eq 'skills' -and $Parts.Count -gt 2 -and $Parts[1] -in @('synced', '.trash')) -and
            -not ($Parts[0] -eq 'mods' -and (($Parts -contains 'node_modules') -or
                  ($Parts.Count -gt 4 -and $Parts[2] -eq '.claude-plugin' -and $Parts[3] -eq 'types') -or
                  ($Parts.Count -eq 3 -and $Parts[2] -eq 'tsconfig.json'))) -and
            $Parts[-1] -notlike '*.bak.*'
        } | Sort-Object
    }

    # Same layout as on Linux, so the repo copy is shared with linux/sync-config.sh.
    $SourceDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE ".claude" }
    $TargetDir = Join-Path $RepoRoot "claude"

    Write-Host "Syncing Claude Code config from: $SourceDir" -ForegroundColor Cyan
    Write-Host "Syncing to: $TargetDir" -ForegroundColor Cyan

    if (!(Test-Path $SourceDir)) {
        Write-Host "Warning: Claude Code config not found at $SourceDir" -ForegroundColor Red
    } else {
        $Files = @(Get-ClaudeFiles $SourceDir)

        # The repo is public. An env var or key in settings.json with a secret-looking
        # name and a literal value must never be copied in. Report file:line only.
        $Secrets = @($Files | Where-Object { $_ -match '\.jsonc?$' } | ForEach-Object {
            $Rel = $_
            Select-String -LiteralPath (Join-Path $SourceDir $Rel) -Pattern '"[A-Za-z0-9_]*(api_?key|token|secret|password)"\s*:\s*"[^"]' |
                ForEach-Object { "  ${Rel}:$($_.LineNumber)" }
        })

        if ($Secrets.Count -gt 0) {
            Write-Host "Refusing to sync: these lines look like inline secrets:" -ForegroundColor Red
            $Secrets | ForEach-Object { Write-Host $_ -ForegroundColor Red }
        } else {
            try {
                # Mirror the synced paths, so files deleted locally disappear from the repo too.
                foreach ($P in $ClaudePaths) {
                    $Old = Join-Path $TargetDir $P
                    if (Test-Path -LiteralPath $Old) { Remove-Item -LiteralPath $Old -Recurse -Force }
                }
                foreach ($Rel in $Files) {
                    $Target = Join-Path $TargetDir $Rel
                    $TargetParent = Split-Path $Target -Parent
                    if (!(Test-Path $TargetParent)) { New-Item -ItemType Directory -Path $TargetParent -Force | Out-Null }
                    Copy-Item -LiteralPath (Join-Path $SourceDir $Rel) $Target -Force
                    Write-Host "Copying: $Rel" -ForegroundColor Green
                }
            } catch {
                Write-Host "Error syncing Claude Code config: $($_.Exception.Message)" -ForegroundColor Red
            }
        }
    }
}

Write-Host "`n=== Configuration Sync Complete ===" -ForegroundColor Magenta
Write-Host "Synced to: $RepoRoot" -ForegroundColor Cyan
