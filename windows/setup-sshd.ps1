#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Set up the OpenSSH server on this machine for key-only access from the LAN and Tailscale
.DESCRIPTION
    Must be run from an elevated (Administrator) PowerShell. Assumes sshd is already
    installed and running (it is: C:\Program Files\OpenSSH, config in C:\ProgramData\ssh).

    Steps (interactive menu by default, or pick with switches):
      -Key          Add a client public key. Admin accounts use
                    C:\ProgramData\ssh\administrators_authorized_keys (not ~\.ssh\authorized_keys).
      -Firewall     Allow sshd from the Tailscale range (100.64.0.0/10) on any network profile.
                    The existing "OpenSSH SSH Server Preview" rule keeps covering Private networks.
      -HomePrivate  Mark the currently connected network(s) as Private so the LAN rule applies.
                    Run this at home only — not on hotel/cafe wifi.
      -Shell        Make pwsh the default shell for SSH sessions (instead of cmd.exe).
      -Tailscale    Install Tailscale via winget (for access while away from home).
      -NoPassword   Disable password logins (key-only). Refuses if no authorized key exists.
                    Do this after confirming key login works.
.EXAMPLE
    .\setup-sshd.ps1
    .\setup-sshd.ps1 -Key -PublicKey (Get-Content .\linux-box.pub) -Firewall -HomePrivate -Shell
    .\setup-sshd.ps1 -NoPassword
#>
[CmdletBinding()]
param(
    [switch]$All,
    [switch]$Key,
    [string[]]$PublicKey,
    [switch]$Firewall,
    [switch]$HomePrivate,
    [switch]$Shell,
    [switch]$Tailscale,
    [switch]$NoPassword
)

Write-Host "=== OpenSSH Server Setup ===" -ForegroundColor Magenta

$IsElevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $IsElevated) {
    Write-Host "Run this from an elevated PowerShell (Run as Administrator)." -ForegroundColor Red
    return
}

$SshDir       = 'C:\ProgramData\ssh'
$SshdConfig   = Join-Path $SshDir 'sshd_config'
$AdminKeys    = Join-Path $SshDir 'administrators_authorized_keys'
$UserKeys     = Join-Path $HOME '.ssh\authorized_keys'
$SshdExe      = @('C:\Program Files\OpenSSH\sshd.exe', 'C:\Windows\System32\OpenSSH\sshd.exe') | Where-Object { Test-Path $_ } | Select-Object -First 1
$KeyPattern   = '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp\d+|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com) [A-Za-z0-9+/]+=*( .*)?$'

# The account that will log in over SSH (the user who launched the elevated shell).
$TargetIsAdmin = [bool](Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -ieq "$env:COMPUTERNAME\$env:USERNAME" })
$KeysFile = if ($TargetIsAdmin) { $AdminKeys } else { $UserKeys }

# Decide which steps to run
$AnySwitch = $All -or $Key -or [bool]$PublicKey -or $Firewall -or $HomePrivate -or $Shell -or $Tailscale -or $NoPassword
if ($All) {
    # -All excludes HomePrivate (network-specific) and NoPassword (do it after testing key login).
    $DoKey = $true; $DoFirewall = $true; $DoHomePrivate = $false; $DoShell = $true; $DoTailscale = $true; $DoNoPassword = $false
} elseif ($AnySwitch) {
    $DoKey = [bool]$Key -or [bool]$PublicKey
    $DoFirewall = [bool]$Firewall
    $DoHomePrivate = [bool]$HomePrivate
    $DoShell = [bool]$Shell
    $DoTailscale = [bool]$Tailscale
    $DoNoPassword = [bool]$NoPassword
} else {
    Write-Host "`nSelect steps:" -ForegroundColor Yellow
    Write-Host "  1) Add a client public key ($KeysFile)"
    Write-Host "  2) Firewall: allow sshd from Tailscale (100.64.0.0/10) on any network"
    Write-Host "  3) Mark current network(s) as Private (home only)"
    Write-Host "  4) Default SSH shell -> pwsh"
    Write-Host "  5) Install Tailscale (winget)"
    Write-Host "  6) Disable password logins (do after key login works)"
    Write-Host "  A) All (1,2,4,5)"
    Write-Host "  Q) Quit"
    Write-Host "Enter selection (e.g. '1,3' or 'A'):" -ForegroundColor Cyan -NoNewline
    $Choice = (Read-Host).Trim().ToUpper()
    if ($Choice -eq 'Q' -or [string]::IsNullOrWhiteSpace($Choice)) { Write-Host "Cancelled." -ForegroundColor Yellow; return }

    $DoKey = $false; $DoFirewall = $false; $DoHomePrivate = $false; $DoShell = $false; $DoTailscale = $false; $DoNoPassword = $false
    if ($Choice -eq 'A') {
        $DoKey = $true; $DoFirewall = $true; $DoShell = $true; $DoTailscale = $true
    } else {
        foreach ($P in ($Choice -split '[,\s]+' | Where-Object { $_ })) {
            switch ($P) {
                '1' { $DoKey = $true }
                '2' { $DoFirewall = $true }
                '3' { $DoHomePrivate = $true }
                '4' { $DoShell = $true }
                '5' { $DoTailscale = $true }
                '6' { $DoNoPassword = $true }
                default { Write-Host "Ignoring unknown selection: $P" -ForegroundColor Red }
            }
        }
    }
}

function Get-AuthorizedKeys {
    if (Test-Path $KeysFile) { @(Get-Content $KeysFile | Where-Object { $_ -match $KeyPattern }) } else { @() }
}

# Returns new sshd_config lines with the given directives set in the global section
# (before the first Match block, where sshd requires them).
function Set-SshdDirectives {
    param([string[]]$Lines, [System.Collections.IDictionary]$Directives)
    $Names = @($Directives.Keys)
    $MatchIdx = [array]::FindIndex([string[]]$Lines, [Predicate[string]]{ param($l) $l -match '^\s*Match\s' })
    if ($MatchIdx -lt 0) { $MatchIdx = $Lines.Count }
    $Global = @(); $Rest = @()
    if ($MatchIdx -gt 0) { $Global = $Lines[0..($MatchIdx - 1)] }
    if ($MatchIdx -lt $Lines.Count) { $Rest = $Lines[$MatchIdx..($Lines.Count - 1)] }
    # Drop existing active settings for these directives in the global section
    $Global = @($Global | Where-Object {
        $l = $_; -not ($Names | Where-Object { $l -match "^\s*$_\s" })
    })
    $Added = @('', '# Set by windows-config/windows/setup-sshd.ps1') + ($Names | ForEach-Object { "$_ $($Directives[$_])" }) + @('')
    @($Global) + $Added + @($Rest)
}

# 1. Authorized key
if ($DoKey) {
    Write-Host "`n--- Authorized key ---" -ForegroundColor Yellow
    if (-not $PublicKey) {
        Write-Host "On the Linux machine run:  cat ~/.ssh/id_ed25519.pub   (or ssh-keygen -t ed25519 first)" -ForegroundColor Cyan
        Write-Host "Paste the public key line:" -ForegroundColor Cyan -NoNewline
        $PublicKey = @(Read-Host)
    }
    $Existing = Get-AuthorizedKeys
    $New = @()
    foreach ($K in $PublicKey) {
        $K = $K.Trim()
        if (-not $K) { continue }
        if ($K -notmatch $KeyPattern) { Write-Host "  Not a valid public key, skipped: $($K.Substring(0, [Math]::Min(40, $K.Length)))..." -ForegroundColor Red; continue }
        $Blob = ($K -split ' ')[1]
        if ($Existing | Where-Object { ($_ -split ' ')[1] -eq $Blob }) { Write-Host "  Already authorized: $K" -ForegroundColor Green; continue }
        $New += $K
    }
    if ($New) {
        New-Item -ItemType Directory -Force (Split-Path $KeysFile) | Out-Null
        $Merged = @(if (Test-Path $KeysFile) { Get-Content $KeysFile }) + $New
        # sshd rejects a BOM, so write UTF-8 without one
        [IO.File]::WriteAllLines($KeysFile, [string[]]$Merged, (New-Object Text.UTF8Encoding $false))
        $New | ForEach-Object { Write-Host "  Added: $_" -ForegroundColor Green }
    }
    if ($TargetIsAdmin -and (Test-Path $KeysFile)) {
        # sshd ignores this file unless only Administrators and SYSTEM can access it
        icacls $KeysFile /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null
        Write-Host "  Permissions locked to Administrators + SYSTEM." -ForegroundColor Green
    }
}

# 2. Firewall
if ($DoFirewall) {
    Write-Host "`n--- Firewall ---" -ForegroundColor Yellow
    $RuleName = 'OpenSSH-Server-Tailscale'
    Get-NetFirewallRule -Name $RuleName -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -Name $RuleName -DisplayName 'OpenSSH Server (Tailscale)' `
        -Direction Inbound -Action Allow -Protocol TCP -LocalPort 22 -Profile Any `
        -RemoteAddress '100.64.0.0/10', 'fd7a:115c:a1e0::/48' | Out-Null
    Write-Host "  Allowed TCP 22 from Tailscale addresses on all network profiles." -ForegroundColor Green
    $Lan = Get-NetFirewallRule | Where-Object { $_.DisplayName -match 'OpenSSH' -and $_.Name -ne $RuleName -and $_.Direction -eq 'Inbound' }
    $Lan | ForEach-Object { Write-Host "  Existing rule '$($_.DisplayName)': Enabled=$($_.Enabled) Profile=$($_.Profile)" }
}

# 3. Mark current network(s) Private
if ($DoHomePrivate) {
    Write-Host "`n--- Network profile ---" -ForegroundColor Yellow
    $Profiles = Get-NetConnectionProfile | Where-Object { $_.NetworkCategory -eq 'Public' -and $_.InterfaceAlias -notmatch 'VPN|Tailscale' }
    if (-not $Profiles) { Write-Host "  No Public networks to change." -ForegroundColor Green }
    foreach ($P in $Profiles) {
        Write-Host "Mark '$($P.Name)' ($($P.InterfaceAlias)) as Private? Only do this for your home network. [y/N]:" -ForegroundColor Cyan -NoNewline
        if ((Read-Host).Trim() -match '^y') {
            Set-NetConnectionProfile -InterfaceIndex $P.InterfaceIndex -NetworkCategory Private
            Write-Host "  '$($P.Name)' is now Private." -ForegroundColor Green
        }
    }
}

# 4. Default shell
if ($DoShell) {
    Write-Host "`n--- Default shell ---" -ForegroundColor Yellow
    $Pwsh = (Get-Command pwsh -ErrorAction SilentlyContinue).Source
    if (-not $Pwsh) {
        Write-Host "  pwsh not found; leaving the default shell alone." -ForegroundColor Red
    } else {
        New-Item -Path 'HKLM:\SOFTWARE\OpenSSH' -Force | Out-Null
        New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -Value $Pwsh -PropertyType String -Force | Out-Null
        Write-Host "  DefaultShell = $Pwsh" -ForegroundColor Green
    }
}

# 5. Tailscale
if ($DoTailscale) {
    Write-Host "`n--- Tailscale ---" -ForegroundColor Yellow
    if (Get-Command tailscale -ErrorAction SilentlyContinue) {
        Write-Host "  Tailscale is already installed." -ForegroundColor Green
    } else {
        winget install --id Tailscale.Tailscale --exact --accept-package-agreements --accept-source-agreements
    }
    Write-Host "  Sign in from the tray icon (or 'tailscale up'), then do the same on the Linux machine with the same account." -ForegroundColor Cyan
}

# 6. Disable password logins
if ($DoNoPassword) {
    Write-Host "`n--- Disable password logins ---" -ForegroundColor Yellow
    if (-not (Get-AuthorizedKeys)) {
        Write-Host "  No keys in $KeysFile — refusing, you'd be locked out. Run step 1 first." -ForegroundColor Red
    } elseif (-not $SshdExe) {
        Write-Host "  sshd.exe not found." -ForegroundColor Red
    } else {
        $Backup = "$SshdConfig.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
        Copy-Item $SshdConfig $Backup
        $Lines = Set-SshdDirectives -Lines (Get-Content $SshdConfig) -Directives ([ordered]@{
            PasswordAuthentication       = 'no'
            KbdInteractiveAuthentication = 'no'
            PubkeyAuthentication         = 'yes'
        })
        [IO.File]::WriteAllLines($SshdConfig, [string[]]$Lines, (New-Object Text.UTF8Encoding $false))
        & $SshdExe -t 2>&1 | ForEach-Object { Write-Host "  $_" }
        if ($LASTEXITCODE -ne 0) {
            Copy-Item $Backup $SshdConfig -Force
            Write-Host "  sshd rejected the new config; restored $Backup." -ForegroundColor Red
        } else {
            Restart-Service sshd
            Write-Host "  Password logins disabled; sshd restarted. Backup: $Backup" -ForegroundColor Green
        }
    }
}

Write-Host "`nDone." -ForegroundColor Magenta
