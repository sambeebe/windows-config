function nvmpv { nvim $env:APPDATA\mpv\mpv.conf }
function nvloc { nvim (Join-Path (Split-Path $PROFILE -Parent) 'local.ps1') }

function Invoke-TabCycle {
    param([int]$Direction)

    $line = $null
    $cursor = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line,[ref]$cursor)

    # Determine base path from command line
    if ([string]::IsNullOrWhiteSpace($line)) {
        $base = ".\"
    }
    elseif ($line -match '^\.\\(.*\\)?') {
        $base = ".\" + $Matches[1]
    }
    else {
        if ($Direction -gt 0) {
            [Microsoft.PowerShell.PSConsoleReadLine]::TabCompleteNext()
        } else {
            [Microsoft.PowerShell.PSConsoleReadLine]::TabCompletePrevious()
        }
        return
    }

    $resolved = Resolve-Path $base -ErrorAction SilentlyContinue
    if (-not $resolved) { return }

    $dir = $resolved.Path

    # Refresh candidate list when directory changes
    if (
        -not $script:__cycleList -or
        $script:__cycleDir -ne $dir
    ) {

        $script:__cycleDir = $dir

        $script:__cycleList =
            Get-ChildItem $dir |
            Sort-Object @{Expression={$_.PSIsContainer};Descending=$true}, Name

        $script:__cycleIndex = -1
    }

    $count = $script:__cycleList.Count
    if ($count -eq 0) { return }

    $script:__cycleIndex = ($script:__cycleIndex + $Direction) % $count
    if ($script:__cycleIndex -lt 0) { $script:__cycleIndex += $count }

    $item = $script:__cycleList[$script:__cycleIndex]

    $replacement = Join-Path $base $item.Name

    [Microsoft.PowerShell.PSConsoleReadLine]::Replace(
        0,
        $line.Length,
        $replacement
    )
}

# Tab → forward
Set-PSReadLineKeyHandler -Key Tab -Description 'next file or completion' -ScriptBlock {
    Invoke-TabCycle 1
}

# Shift+Tab → backward
Set-PSReadLineKeyHandler -Key Shift+Tab -Description 'previous file or completion' -ScriptBlock {
    Invoke-TabCycle -1
}

# Right arrow → expand folder
Set-PSReadLineKeyHandler -Key RightArrow -Description 'go into the folder shown, or move right' -ScriptBlock {

    $line = $null
    $cursor = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line,[ref]$cursor)

    if ($line -like ".\*" -and (Test-Path $line -PathType Container)) {

        if (-not $line.EndsWith("\")) {
            [Microsoft.PowerShell.PSConsoleReadLine]::Insert("\")
        }

        $script:__cycleList = $null
        return
    }

    [Microsoft.PowerShell.PSConsoleReadLine]::ForwardChar()
}

# Reset state when a command runs
Set-PSReadLineOption -AddToHistoryHandler {
    $script:__cycleList = $null
    return $true
}

function y($in){
    yt-dlp $in
}
function resume {
    cd $HOME\dev\resume
    nvim Sam_Beebe_Resume.md
}
function notes {
    cd $HOME\notes
    nvim notes.txt
}

function Compare-Files {
    param(
        [Parameter(Mandatory=$true)] [string]$File1,
        [Parameter(Mandatory=$true)] [string]$File2
    )

    $h1 = (Get-FileHash -Path $File1 -Algorithm SHA256).Hash
    $h2 = (Get-FileHash -Path $File2 -Algorithm SHA256).Hash

    if ($h1 -eq $h2) {
        Write-Output "Identical"
    } else {
        Write-Output "Different"
    }
}

Set-Alias cf Compare-Files



# function Prompt {
#     $loc = $executionContext.SessionState.Path.CurrentLocation
#
#     if ($loc.Provider.Name -eq 'FileSystem') {
#         # Emit OSC 9;9 with the FULL path so Windows Terminal can track CWD for pane splits
#         $osc = "`e]9;9;`"$($loc.ProviderPath)`"`e\"
#         Write-Host $osc -NoNewline
#     }
#
#     $path = $loc.ProviderPath
#
#     # Collapse long paths like C:\Users\JohnDoe\Documents\Dev\Project -> C:\...\Project
#     $maxParts = 3
#     $parts = ($path -split '[\\/]') | Where-Object { $_ }
#     if ($parts.Count -gt $maxParts) {
#         $shortPath = "$($parts[0])\...\$($parts[-2])\$($parts[-1])"
#     } else {
#         $shortPath = $path
#     }
#
#     # Print shortened path in white
#     Write-Host $shortPath -ForegroundColor White
#
#     # New line for command input with cyan >
#     Write-Host ('>' * ($nestedPromptLevel + 1)) -ForegroundColor Cyan -NoNewline
#
#     return ' '
# }



function Prompt {
    $loc = $executionContext.SessionState.Path.CurrentLocation

    if ($loc.Provider.Name -eq 'FileSystem') {
        # Emit OSC 9;9 with the FULL path so Windows Terminal can track CWD for pane splits
        $osc = "`e]9;9;`"$($loc.ProviderPath)`"`e\"
        Write-Host $osc -NoNewline
    }

    $path = $loc.ProviderPath.TrimEnd('\', '/')
    $parts = ($path -split '[\\\\/]') | Where-Object { $_ }
    $drive = if ($parts.Count -gt 0 -and $parts[0] -match '^[A-Za-z]:$') { $parts[0] } else { $loc.Drive.Name }
    $folderParts = if ($parts.Count -gt 1) { $parts[1..($parts.Count - 1)] } else { @() }
    $folderSuffix = if ($folderParts.Count -gt 2) { $folderParts[-2..-1] } else { $folderParts }
    $folderPath = if ($folderSuffix.Count -gt 0) { $folderSuffix -join '\' } else { '\' }
    # Explicitly set the path color to white/gray, chevron in cyan
    Write-Host "[$drive]" -ForegroundColor DarkGray -NoNewline
    Write-Host " $folderPath" -ForegroundColor White -NoNewline
    Write-Host (' >' * ($nestedPromptLevel + 1)) -ForegroundColor Cyan -NoNewline

    return ' '
}


function zz { cd .. }
function zzz { cd ..\..}
function mkcd($in) { mkdir $in && cd $in }

Set-Alias oc opencode
# Shadows MinGW's assembler (as.exe) at the prompt only; builds still find it.
Set-Alias as agent-session

Set-Alias nuke "C:\Program Files\Nuke15.2v5\Nuke15.2.exe"



# Add to your PowerShell profile ($PROFILE)
function Stop-NukeSessions {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        # Change if you want to narrow/expand which apps are targeted
        [string]$NamePattern = 'Nuke*',

        # Preview what would be killed without actually killing
        [switch]$DryRun
    )

    $procs = Get-Process -Name $NamePattern -ErrorAction SilentlyContinue

    if (-not $procs) {
        Write-Host "No Nuke processes found matching '$NamePattern'."
        return
    }

    if ($DryRun) {
        Write-Host "Would kill $($procs.Count) process(es):"
        $procs | Select-Object Id, Name, MainWindowTitle | Format-Table -AutoSize
        return
    }

    if ($PSCmdlet.ShouldProcess(($procs | Select-Object -Expand Name -Unique) -join ', ', "Stop-Process -Force")) {
        $procs | Stop-Process -Force -ErrorAction SilentlyContinue
        Write-Host "Killed $($procs.Count) Nuke process(es)." -ForegroundColor Yellow
        $procs | Select-Object Id, Name, MainWindowTitle | Format-Table -AutoSize
    }
}

# Handy alias: run `nuke-kill` to terminate all Nuke sessions
Set-Alias nkk Stop-NukeSessions

function runc {
    param(
        [int]$n,
        [string]$cmd
    )

    for ($i = 1; $i -le $n; $i++) {
        Write-Host "Run #$i" -ForegroundColor Cyan
        Invoke-Expression $cmd
    }
}

# if cd is run on a file, go to that file's pdir
Remove-Item Alias:cd -ErrorAction SilentlyContinue
function cd {
    [CmdletBinding(DefaultParameterSetName='Path')]
    param(
        [Parameter(Mandatory=$true, ValueFromPipeline=$true, Position=0)]
        [Alias('PSPath','Target')]
        [string]$Path
    )

    $resolvedPath = Resolve-Path -Path $Path -ErrorAction SilentlyContinue
    if ($resolvedPath) {
        if (Test-Path -Path $resolvedPath.Path -PathType Container) {
            Set-Location -Path $resolvedPath.Path
        }
        else {
            Set-Location -Path (Split-Path -Path $resolvedPath.Path -Parent)
        }
    }
    else {
        $parentDir = Split-Path -Path $Path -Parent
        if ($parentDir -and (Test-Path -Path $parentDir -PathType Container)) {
            Set-Location -Path $parentDir
        }
        else {
            Write-Warning "Cannot find path '$Path' or its parent directory"
        }
    }

}
# Invoke-Expression (&starship init powershell)

# execute Unreal .py remotely
function ru {
    param([string]$script)
    python $HOME\scripts\remote-unreal.py $script
}

#https://medium.com/@reallydontaskmetosignin/the-single-most-important-powershell-command-that-you-will-ever-learn-407daab0a18d
del alias:history -force 2> $null
function history {Get-Content (Get-PSReadlineOption).HistorySavePath
}

function e() {
    $proc = Start-Process explorer . -PassThru
    Start-Sleep -Milliseconds 800

    # Bring the window to front using AppActivate
    try {
        $shell = New-Object -ComObject Shell.Application
        $shell.Windows() | Where-Object { $_.HWND -eq $proc.MainWindowHandle } | ForEach-Object {
            $_.Visible = $true
        }

        # Alternative method using ShowWindowAsync
        Add-Type -TypeDefinition @"
            using System;
            using System.Runtime.InteropServices;
            public class User32 {
                [DllImport("user32.dll")]
                public static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);
                [DllImport("user32.dll")]
                public static extern bool SetForegroundWindow(IntPtr hWnd);
            }
"@ -ErrorAction SilentlyContinue

        if ($proc.MainWindowHandle -ne [IntPtr]::Zero) {
            [User32]::ShowWindowAsync($proc.MainWindowHandle, 9) # SW_RESTORE
            [User32]::SetForegroundWindow($proc.MainWindowHandle)
        }
    }
    catch {
        # Fallback: just activate any explorer window
        Get-Process explorer | Where-Object { $_.MainWindowTitle -ne "" } | ForEach-Object {
            $_.MainWindowHandle | ForEach-Object {
                [User32]::SetForegroundWindow($_)
            }
        } | Select-Object -First 1
    }
}
function gs { git status }
function gsf {
    git status --short | fzf | ForEach-Object {
        $file = ($_ -replace '^.{3}', '')
        if ($file) {
            nvim $file
        }
    }
}
function gap {
    param([Parameter(ValueFromRemainingArguments=$true)][string[]]$msg)
    $m = $msg -join ' '
    git add . && git commit -m "$m" && git push
}
function ggx {
    param([int]$n = 10)
    git log --oneline --graph --decorate -n $n
}

function uz {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true, Position=0)]
        [string]$Path,
        [switch]$Delete,
        [switch]$Keep
    )

    $zip = Resolve-Path -LiteralPath $Path -ErrorAction SilentlyContinue
    if (-not $zip) {
        Write-Host "File not found: $Path" -ForegroundColor Red
        return
    }
    if ([System.IO.Path]::GetExtension($zip.Path) -ne '.zip') {
        Write-Host "Not a .zip file: $($zip.Path)" -ForegroundColor Red
        return
    }

    $parent = Split-Path $zip.Path -Parent
    $base = [System.IO.Path]::GetFileNameWithoutExtension($zip.Path)
    $dest = Join-Path $parent $base

    if (Test-Path $dest) {
        Write-Host "Destination already exists: $dest" -ForegroundColor Red
        return
    }

    try {
        Expand-Archive -LiteralPath $zip.Path -DestinationPath $dest -Force
        Write-Host "Extracted to: $dest" -ForegroundColor Green
    } catch {
        Write-Host "Extraction failed: $($_.Exception.Message)" -ForegroundColor Red
        return
    }

    if ($Keep) { return }

    if ($Delete) {
        Remove-Item -LiteralPath $zip.Path -Force
        Write-Host "Deleted: $($zip.Path)" -ForegroundColor Yellow
        return
    }

    $archive = Join-Path $parent "zip_archive"
    if (!(Test-Path $archive)) {
        New-Item -ItemType Directory -Path $archive -Force | Out-Null
    }
    Move-Item -LiteralPath $zip.Path -Destination $archive -Force
    Write-Host "Archived to: $archive" -ForegroundColor Cyan
}

function n($in) { nvim $in }

function Get-FzfPathCandidate {
    param(
        [ValidateSet('Any', 'File', 'Directory')]
        [string]$Type = 'Any'
    )

    if (Get-Command fd -ErrorAction SilentlyContinue) {
        $fdArgs = @('--hidden', '--follow', '--exclude', '.git')
        switch ($Type) {
            'File' { $fdArgs += @('--type', 'f') }
            'Directory' { $fdArgs += @('--type', 'd') }
            default { $fdArgs += @('--type', 'f', '--type', 'd') }
        }

        & fd @fdArgs
        return
    }

    $items = Get-ChildItem -Force -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '[\\/]\.git([\\/]|$)' }

    switch ($Type) {
        'File' { $items = $items | Where-Object { -not $_.PSIsContainer } }
        'Directory' { $items = $items | Where-Object { $_.PSIsContainer } }
    }

    $items | ForEach-Object {
        Resolve-Path -LiteralPath $_.FullName -Relative -ErrorAction SilentlyContinue
    }
}

function Resolve-FzfPath {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return $null
    }

    try {
        (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    } catch {
        return $null
    }
}

function Select-FzfPath {
    param(
        [ValidateSet('Any', 'File', 'Directory')]
        [string]$Type = 'Any',

        [string]$Prompt = 'path> '
    )

    if (-not (Get-Command fzf -ErrorAction SilentlyContinue)) {
        Write-Warning 'fzf is not installed or not on PATH.'
        return $null
    }

    $selected = Get-FzfPathCandidate -Type $Type | fzf --height 40% --layout=reverse --prompt $Prompt
    Resolve-FzfPath $selected
}

function Copy-FzfPath {
    $path = Select-FzfPath -Prompt 'copy path> '
    if (-not $path) { return }

    $path | Set-Clipboard
    Write-Output "Copied: $path"
}

function Edit-FzfFile {
    $path = Select-FzfPath -Type File -Prompt 'nvim file> '
    if (-not $path) { return }

    nvim $path
}

function Open-FzfPath {
    $path = Select-FzfPath -Prompt 'explorer> '
    if (-not $path) { return }

    if (Test-Path -LiteralPath $path -PathType Container) {
        explorer.exe $path
    } else {
        explorer.exe /select,$path
    }
}

function Set-FzfLocation {
    $path = Select-FzfPath -Type Directory -Prompt 'cd> '
    if (-not $path) { return }

    Set-Location -LiteralPath $path
}

function Edit-FzfGitFile {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Write-Warning 'git is not installed or not on PATH.'
        return
    }

    if (-not (Get-Command fzf -ErrorAction SilentlyContinue)) {
        Write-Warning 'fzf is not installed or not on PATH.'
        return
    }

    $selected = git status --short | fzf --height 40% --layout=reverse --prompt 'git file> '
    if ([string]::IsNullOrWhiteSpace($selected)) { return }

    $path = ($selected -replace '^.{3}', '')
    if ($path -match ' -> ') {
        $path = ($path -split ' -> ')[-1]
    }

    $resolved = Resolve-FzfPath $path
    if ($resolved) {
        nvim $resolved
    }
}

function Copy-FzfHistory {
    if (-not (Get-Command fzf -ErrorAction SilentlyContinue)) {
        Write-Warning 'fzf is not installed or not on PATH.'
        return
    }

    $historyPath = $null
    try {
        $historyPath = (Get-PSReadLineOption).HistorySavePath
    } catch {
    }

    $history = if ($historyPath -and (Test-Path -LiteralPath $historyPath)) {
        @(Get-Content -LiteralPath $historyPath -ErrorAction SilentlyContinue)
    } else {
        @(Get-History | ForEach-Object { $_.CommandLine })
    }

    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $commands = for ($i = $history.Count - 1; $i -ge 0; $i--) {
        $line = [string]$history[$i]
        if (-not [string]::IsNullOrWhiteSpace($line) -and $seen.Add($line)) {
            $line
        }
    }

    $selected = $commands | fzf --height 40% --layout=reverse --prompt 'history> '
    if ([string]::IsNullOrWhiteSpace($selected)) { return }

    $selected | Set-Clipboard
    Write-Output 'Copied command to clipboard.'
}

function Show-SixelImage {
    param(
        [Parameter(Mandatory=$true, Position=0, ValueFromPipeline=$true, ValueFromPipelineByPropertyName=$true)]
        [Alias('FullName')]
        [string]$Path,

        [Parameter(Position=1)]
        [AllowEmptyString()]
        [string]$Resize = '600x',

        [switch]$NoResize
    )

    process {
        if (-not (Get-Command magick -ErrorAction SilentlyContinue)) {
            Write-Warning 'magick is not installed or not on PATH.'
            return
        }

        $resolved = Resolve-FzfPath $Path
        if (-not $resolved) {
            Write-Warning "Image not found: $Path"
            return
        }

        $magickArgs = @($resolved)
        if (-not $NoResize -and -not [string]::IsNullOrWhiteSpace($Resize)) {
            $magickArgs += @('-resize', $Resize)
        }
        $magickArgs += 'sixel:-'

        & magick @magickArgs
    }
}

function Show-FzfSixelImage {
    param(
        [Parameter(Position=0)]
        [AllowEmptyString()]
        [string]$Resize = '600x',

        [switch]$NoResize
    )

    $path = Select-FzfPath -Type File -Prompt 'sixel image> '
    if (-not $path) { return }

    Show-SixelImage -Path $path -Resize $Resize -NoResize:$NoResize
}

Set-Alias fc Copy-FzfPath -Force
Set-Alias fn Edit-FzfFile
Set-Alias fe Open-FzfPath
Set-Alias fcd Set-FzfLocation
Set-Alias fgf Edit-FzfGitFile
Set-Alias fh Copy-FzfHistory
Set-Alias six Show-SixelImage
Set-Alias fsix Show-FzfSixelImage

function nvr {
    $latest = Get-ChildItem -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $latest) {
        Write-Host "No files in $(Get-Location)" -ForegroundColor Yellow
        return
    }
    nvim $latest.FullName
}

function nvl { nvr }

function fnv {
    param([Parameter(ValueFromRemainingArguments=$true)][string[]]$Query)
    $q = ($Query -join ' ')
    $env:FNV_Q = $q
    try {
        nvim -c "lua require('telescope.builtin').find_files({default_text = vim.env.FNV_Q or ''})"
    } finally {
        Remove-Item Env:FNV_Q -ErrorAction SilentlyContinue
    }
}

function nvcon() {
    cd "$env:LOCALAPPDATA\nvim"
    nvim "$env:LOCALAPPDATA\nvim\init.lua"
}
function nvpro() {nvim $profile}
function get-env {
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Name
    )

    [Environment]::GetEnvironmentVariable($Name, "User")
}

function set-env {
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Name,

        [Parameter(Mandatory = $true, Position = 1)]
        [AllowEmptyString()]
        [string]$Value
    )

    [Environment]::SetEnvironmentVariable($Name, $Value, "User")
    Set-Item -Path "Env:$Name" -Value $Value
    [Environment]::GetEnvironmentVariable($Name, "User")
}

# Every env var in this session, sorted. Values of secret-looking names
# (keys, tokens, passwords) are masked unless -Reveal; -Filter matches names.
function list-env {
    param(
        [Parameter(Position = 0)]
        [string]$Filter,

        [Alias("r")]
        [switch]$Reveal
    )

    $secret = 'KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIAL|AUTH'
    Get-ChildItem Env: |
        Where-Object { -not $Filter -or $_.Name -like "*$Filter*" } |
        Sort-Object Name |
        ForEach-Object {
            $value = if (-not $Reveal -and $_.Name -match $secret) { '********' } else { $_.Value }
            "$($_.Name)=$value"
        }
}

# ---- push / pull: copy to the same place on another machine ---------------
# A path under your home folder maps to the same path under the other machine's
# home: C:\Users\you\dev\x here is ~/dev/x there. Hosts are the aliases in
# ~\.ssh\hosts.conf (machine-local, never in the repo). With no host: argument the
# default is $env:MIRROR_HOST (set-env MIRROR_HOST <host>).
#   push <path>... [host:]          here -> same path on host
#   pull <path>... [host:]          host -> same path here ('renders/*.exr' works)
#   push <path>... host:<remote>    explicit destination (ending in / = folder)
#   pull host:<remote> [<folder>]   explicit source, into . by default
#   -n                              show the sftp commands, copy nothing
#   -h                              examples
# Paths outside home have no mirror: they go to (and come from) ~/inbox there.
# Uses sftp rather than scp: one connection, creates missing folders, and works
# the same whatever OS or shell the other machine runs.
function Show-MirrorHelp {
    $h = if ($env:MIRROR_HOST) { $env:MIRROR_HOST } else { 'myhost' }
    $default = if ($env:MIRROR_HOST) { "$h (MIRROR_HOST)" } else { "none set; examples use $h (set-env MIRROR_HOST $h)" }
    @"
push / pull: copy to the same place on another machine
Default host: $default. Hosts are the aliases in ~\.ssh\hosts.conf.
The part of the path after your home folder stays the same: $HOME\X here is ~/X there.
Existing files are overwritten. Examples, run from $HOME\dev\proj:

Send
  push out.mp4                   -> $h ~/dev/proj/out.mp4
  push renders                   whole folder -> $h ~/dev/proj/renders/
  push a.txt b.txt renders       several at once, same rule for each
  push *.exr                     wildcard, expanded here
  push $HOME\notes.md   full paths work too -> $h ~/notes.md
  push D:\temp\clip.mov          outside home -> $h ~/inbox/clip.mov

Get back
  pull out.mp4                   $h ~/dev/proj/out.mp4 -> .\out.mp4
  pull renders                   whole folder back
  pull renders/*.exr             wildcard, matched on $h
  pull D:\temp\clip.mov          $h ~/inbox/clip.mov -> D:\temp

Exact location on the other side
  push out.mp4 ${h}:/tmp/               into /tmp/ (trailing / = folder)
  push out.mp4 ${h}:~/Videos/final.mp4  different folder and name
  pull ${h}:~/Downloads/clip.mp4        anything there -> current folder
  pull ${h}:/etc/fstab $HOME\Desktop   -> a folder you choose

Other
  push -n renders                dry run: show what would happen, copy nothing
  push out.mp4 otherhost:        another host from hosts.conf
  ssh $h / sftp $h / scp out.mp4 ${h}:   plain ssh tools use the same aliases
"@
}

function Get-MirrorPath([string]$Path) {
    # Home-relative path with / separators, '' for home itself, $null outside it.
    $homeDir = [IO.Path]::TrimEndingDirectorySeparator($HOME)
    $full = [IO.Path]::TrimEndingDirectorySeparator($Path)
    if ($full -eq $homeDir) { return '' }
    if (-not $full.StartsWith("$homeDir\", 'OrdinalIgnoreCase')) { return $null }
    # Windows ignores case and Linux doesn't, so use the on-disk spelling of each
    # part that exists: after `cd dev\Proj` a push still lands in dev/proj there.
    $opts = [IO.EnumerationOptions]@{ MatchCasing = 'CaseInsensitive'; AttributesToSkip = 0 }
    $dir = $homeDir
    $parts = foreach ($seg in $full.Substring($homeDir.Length + 1).Split('\')) {
        $hit = if ($dir -and $seg -notmatch '[*?]' -and [IO.Directory]::Exists($dir)) {
            [IO.Directory]::EnumerateFileSystemEntries($dir, $seg, $opts) | Select-Object -First 1
        }
        if ($hit) { $dir = $hit; Split-Path $hit -Leaf } else { $dir = $null; $seg }
    }
    $parts -join '/'
}

function ConvertTo-SftpArg([string]$Path, [switch]$Glob) {
    # Inside "..." sftp treats nothing as a wildcard; -Glob leaves * and ? outside.
    $q = $Path.Replace('"', '\"')
    if ($Glob) { $q = $q.Replace('*', '"*"').Replace('?', '"?"') }
    "`"$q`""
}

function Invoke-Mirror {
    param([string]$Mode, [string[]]$Items, [switch]$DryRun)

    $hostName = $null; $remote = ''; $paths = @()
    $noCtl = "${Mode}: names with control characters (like newlines) aren't supported"
    if ($Items -match '[\x00-\x1f\x7f]') { Write-Host $noCtl -ForegroundColor Red; return }
    foreach ($a in $Items) {
        # host: or host:path; 2+ characters before the colon, so C:\x stays a path
        if ($a -match '^([A-Za-z][\w.@-]+):(.*)$') {
            if ($hostName) { Write-Host "${Mode}: give one host: at most" -ForegroundColor Red; return }
            $hostName = $Matches[1]; $remote = $Matches[2] -replace '\\', '/'
        } else { $paths += $a }
    }
    $explicit = $remote -ne ''
    if ($remote -match '^~(/|$)') { $remote = $remote.Substring(1).TrimStart('/') }   # sftp starts in home
    if ($explicit -and -not $remote) { $remote = '.' }
    if ($Mode -eq 'pull' -and $explicit) {
        if ($paths.Count -gt 1) { Write-Host "pull host:path takes at most one local folder" -ForegroundColor Red; return }
    } elseif (-not $paths) { Write-Host "usage: $Mode <path>... [host:]   ($Mode -h for examples)" -ForegroundColor Red; return }
    if (-not $hostName) {
        $hostName = $env:MIRROR_HOST
        # Must look like a host: one starting with - would be read as an sftp option.
        if ($hostName -and $hostName -notmatch '^[A-Za-z][\w.@-]*$') { Write-Host "${Mode}: MIRROR_HOST isn't a host name: $hostName" -ForegroundColor Red; return }
    }
    if (-not $hostName) { Write-Host "${Mode}: no host. Name one ($Mode file <host>:) or set a default: set-env MIRROR_HOST <host>" -ForegroundColor Red; return }

    $homeSlash = $HOME -replace '\\', '/'
    $batch = [Collections.Generic.List[string]]::new()
    $batch.Add('@progress')
    $made = @{}
    function Add-RemoteDir([string]$Dir) {
        # sftp's mkdir makes one level, so create each; existing ones just fail quietly.
        if ($Dir -in '', '.', '/') { return }
        $segs = @($Dir.Split('/') | Where-Object { $_ })
        $lead = if ($Dir.StartsWith('/')) { '/' } else { '' }
        for ($i = 0; $i -lt $segs.Count; $i++) {
            $d = $lead + ($segs[0..$i] -join '/')
            if (-not $made.ContainsKey($d)) { $made[$d] = 1; $batch.Add("-@mkdir $(ConvertTo-SftpArg $d)") }
        }
    }
    function Get-RemoteParent([string]$P) {
        $i = $P.LastIndexOf('/')
        if ($i -lt 0) { '.' } elseif ($i -eq 0) { '/' } else { $P.Substring(0, $i) }
    }

    if ($Mode -eq 'push') {
        $sources = foreach ($p in $paths) {
            $found = if (Test-Path -LiteralPath $p) { Get-Item -LiteralPath $p -Force }
                     elseif ($p -match '[*?]') { Get-Item -Path $p -ErrorAction SilentlyContinue }
            if (-not $found) { Write-Host "push: not found: $p" -ForegroundColor Red; return }
            $found.FullName
        }
        foreach ($src in $sources) {
            $rel = Get-MirrorPath $src
            $local = if ($rel) { "$homeSlash/$rel" } else { $src -replace '\\', '/' }
            if ($explicit) {
                if ($remote -eq '.' -or $remote.EndsWith('/') -or @($sources).Count -gt 1) {
                    $dir = $remote.TrimEnd('/'); if (-not $dir) { $dir = '/' }; $dest = $dir
                } else { $dir = Get-RemoteParent $remote; $dest = $remote }
            } elseif ($rel -eq '') { Write-Host "push: won't copy your whole home folder" -ForegroundColor Red; return }
            elseif ($null -eq $rel) { $dir = 'inbox'; $dest = $dir }
            else { $dir = Get-RemoteParent $rel; $dest = $dir }
            $shown = if ($dest -match '^/') { $dest } elseif ($dest -eq '.') { '~' } else { "~/$dest" }
            Write-Host "push $src -> ${hostName}:$shown" -ForegroundColor DarkGray
            Add-RemoteDir $dir
            $batch.Add("@put -R $(ConvertTo-SftpArg $local) $(ConvertTo-SftpArg $dest)")
        }
    } else {
        $jobs = [Collections.Generic.List[object]]::new()
        if ($explicit) {
            $to = if ($paths) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($paths[0]) } else { $PWD.ProviderPath }
            $jobs.Add(@($remote, $to))
        } else {
            foreach ($p in $paths) {
                $full = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($p))
                $rel = Get-MirrorPath $full
                if ($rel -eq '') { Write-Host "pull: won't copy your whole home folder" -ForegroundColor Red; return }
                $from = if ($null -eq $rel) { "inbox/$(Split-Path $full -Leaf)" } else { $rel }
                $jobs.Add(@($from, (Split-Path $full -Parent)))
            }
        }
        foreach ($job in $jobs) {
            $from, $to = $job
            Write-Host "pull ${hostName}:$from -> $to" -ForegroundColor DarkGray
            if (-not $DryRun) { New-Item -ItemType Directory -Path $to -Force | Out-Null }
            $batch.Add("@get -R $(ConvertTo-SftpArg $from -Glob) $(ConvertTo-SftpArg ($to -replace '\\', '/'))")
        }
    }

    # A newline in a name would start a new sftp command, and "!cmd" runs a local
    # shell command. Arguments are checked up front; this catches names a wildcard found.
    if ($batch -match '[\x00-\x1f\x7f]') { Write-Host $noCtl -ForegroundColor Red; return }
    if ($DryRun) { $batch | ForEach-Object { "  sftp $hostName> $_" }; return }
    $batchFile = [IO.Path]::GetTempFileName(); $errFile = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($batchFile, ($batch -join "`n") + "`n")
        # BatchMode=no before -b keeps password/passphrase prompts working.
        sftp -o BatchMode=no -b $batchFile $hostName 2> $errFile
        $code = $LASTEXITCODE
        Get-Content -LiteralPath $errFile | Where-Object { $_ -notlike 'remote mkdir "*' } | ForEach-Object { Write-Host $_ -ForegroundColor Red }
        if ($code) { Write-Host "$Mode failed (sftp exit $code)" -ForegroundColor Red }
    } finally {
        Remove-Item -LiteralPath $batchFile, $errFile -Force -ErrorAction SilentlyContinue
    }
}

function push {
    param([Alias('n')][switch]$DryRun, [Alias('h')][switch]$Help, [Parameter(ValueFromRemainingArguments)][string[]]$Items)
    if ($Help -or $Items -contains '--help') { Show-MirrorHelp; return }
    Invoke-Mirror push $Items -DryRun:$DryRun
}
function pull {
    param([Alias('n')][switch]$DryRun, [Alias('h')][switch]$Help, [Parameter(ValueFromRemainingArguments)][string[]]$Items)
    if ($Help -or $Items -contains '--help') { Show-MirrorHelp; return }
    Invoke-Mirror pull $Items -DryRun:$DryRun
}
Set-Alias cpremote push

function Copy-ClipboardToRemote {
    param(
        [Parameter(Position = 0)]
        [ValidatePattern('^[A-Za-z0-9_./~:-]+$')]
        [string]$RemoteDir = "~/fromwindows"
    )

    # The default host from push/pull (an alias in ~\.ssh\hosts.conf).
    $target = $env:MIRROR_HOST
    if ($target -notmatch '^[A-Za-z][\w.@-]*$') { throw "Set a default host first: set-env MIRROR_HOST <host>" }
    $RemoteDir = $RemoteDir.TrimEnd('/')
    if ($RemoteDir -notmatch '^(~(/[A-Za-z0-9_./-]+)?|/[A-Za-z0-9_./-]+)$' -or $RemoteDir -match '(^|/)\.\.(/|$)') {
        throw "Unsafe remote directory: $RemoteDir"
    }

    $timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
    $remotePath = "$RemoteDir/$timestamp.txt"
    $tempFile = Join-Path ([System.IO.Path]::GetTempPath()) "clipboard-$timestamp.txt"

    try {
        $text = Get-Clipboard -Raw
        if ($null -eq $text) {
            $text = ""
        }

        [System.IO.File]::WriteAllText($tempFile, $text, [System.Text.UTF8Encoding]::new($false))

        ssh $target "mkdir -p $RemoteDir"
        if ($LASTEXITCODE -ne 0) {
            return
        }

        scp $tempFile "${target}:$remotePath"
        if ($LASTEXITCODE -eq 0) {
            Write-Output "Sent clipboard to ${target}:$remotePath"
        }
    }
    finally {
        Remove-Item -LiteralPath $tempFile -Force -ErrorAction SilentlyContinue
    }
}

Set-Alias cbremote Copy-ClipboardToRemote

function Sync-SquidHttp {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$TargetPath = ".",

        [switch]$Force,

        # Default: port 8000 on the default host (MIRROR_HOST), e.g. `serve` in zsh
        [string]$BaseUrl
    )

    if (-not $BaseUrl) {
        $Addr = if ($env:MIRROR_HOST) { (ssh -G $env:MIRROR_HOST 2>$null | Select-String '^hostname (\S+)').Matches | ForEach-Object { $_.Groups[1].Value } }
        if (-not $Addr) { throw "Pass -BaseUrl, or set a default host: set-env MIRROR_HOST <host>" }
        $BaseUrl = "http://${Addr}:8000/"
    }

    try {
        $targetRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($TargetPath)
    } catch {
        throw "Invalid target folder: $TargetPath"
    }

    if (Test-Path -LiteralPath $targetRoot -PathType Leaf) {
        throw "Target is a file, expected a folder: $targetRoot"
    }

    New-Item -ItemType Directory -Path $targetRoot -Force | Out-Null

    $baseUri = [System.Uri]::new($BaseUrl.TrimEnd("/") + "/")

    Write-Host "$($baseUri.AbsoluteUri) -> $targetRoot" -ForegroundColor DarkGray

    $counts = @{
        Downloaded = 0
        Skipped = 0
        Failed = 0
    }

    $seenDirectories = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    function ConvertFrom-SquidRelativeUriPath {
        param([Parameter(Mandatory = $true)][string]$RelativeUriPath)

        $localPath = $targetRoot
        foreach ($encodedSegment in ($RelativeUriPath.Trim("/") -split "/")) {
            if ([string]::IsNullOrWhiteSpace($encodedSegment)) {
                continue
            }

            $segment = [System.Uri]::UnescapeDataString($encodedSegment)
            if (
                [string]::IsNullOrWhiteSpace($segment) -or
                $segment -eq "." -or
                $segment -eq ".." -or
                $segment.IndexOfAny([System.IO.Path]::GetInvalidFileNameChars()) -ge 0
            ) {
                Write-Warning "Skipping URL with unsupported local path: $RelativeUriPath"
                return $null
            }

            $localPath = Join-Path $localPath $segment
        }

        $localPath
    }

    function Sync-SquidHttpDirectory {
        param([Parameter(Mandatory = $true)][System.Uri]$DirectoryUri)

        if (-not $seenDirectories.Add($DirectoryUri.AbsoluteUri)) {
            return
        }

        try {
            $links = (Invoke-WebRequest -Uri $DirectoryUri.AbsoluteUri -TimeoutSec 30).Links
        } catch {
            Write-Warning "Cannot read $($DirectoryUri.AbsoluteUri): $($_.Exception.Message)"
            $counts.Failed++
            return
        }

        foreach ($link in $links) {
            $href = [System.Net.WebUtility]::HtmlDecode([string]$link.href).Trim()
            if (
                [string]::IsNullOrWhiteSpace($href) -or
                $href -eq "../" -or
                $href.StartsWith("#") -or
                $href.StartsWith("?")
            ) {
                continue
            }

            try {
                $childUri = [System.Uri]::new($DirectoryUri, $href)
            } catch {
                continue
            }

            if (
                $childUri.Scheme -ne $baseUri.Scheme -or
                $childUri.Authority -ne $baseUri.Authority -or
                -not $childUri.AbsolutePath.StartsWith($baseUri.AbsolutePath, [System.StringComparison]::OrdinalIgnoreCase)
            ) {
                continue
            }

            $relativeUriPath = $childUri.AbsolutePath.Substring($baseUri.AbsolutePath.Length)
            if ([string]::IsNullOrWhiteSpace($relativeUriPath)) {
                continue
            }

            $destination = ConvertFrom-SquidRelativeUriPath $relativeUriPath
            if ([string]::IsNullOrWhiteSpace($destination)) {
                $counts.Skipped++
                continue
            }

            if ($childUri.AbsolutePath.EndsWith("/")) {
                New-Item -ItemType Directory -Path $destination -Force | Out-Null
                Sync-SquidHttpDirectory $childUri
                continue
            }

            $relativeDisplayPath = ([System.Uri]::UnescapeDataString($relativeUriPath) -replace "/", "\")
            if (-not $Force -and (Test-Path -LiteralPath $destination -PathType Leaf)) {
                Write-Host "skip  $relativeDisplayPath" -ForegroundColor DarkGray
                $counts.Skipped++
                continue
            }

            New-Item -ItemType Directory -Path (Split-Path $destination -Parent) -Force | Out-Null

            Write-Host "get   $relativeDisplayPath" -ForegroundColor Cyan
            curl.exe -fL --progress-bar -o $destination $childUri.AbsoluteUri
            if ($LASTEXITCODE -eq 0) {
                $counts.Downloaded++
            } else {
                Write-Warning "Download failed: $($childUri.AbsoluteUri)"
                Remove-Item -LiteralPath $destination -Force -ErrorAction SilentlyContinue
                $counts.Failed++
            }
        }
    }

    Sync-SquidHttpDirectory $baseUri

    Write-Host ("Done. Downloaded {0}, skipped {1}, failed {2}." -f $counts.Downloaded, $counts.Skipped, $counts.Failed) -ForegroundColor Green
}

Set-Alias squidsync Sync-SquidHttp

function sync253 {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$TargetPath = ".",

        [switch]$SkipExisting
    )

    Sync-SquidHttp -TargetPath $TargetPath -Force:(!$SkipExisting)
}

function Apply-ClipboardGitPatch {
    $clipboard = Get-Clipboard -Raw
    if ([string]::IsNullOrWhiteSpace($clipboard)) {
        throw "Clipboard is empty."
    }

    $fencedDiff = [regex]::Match(
        $clipboard,
        '\A\s*```diff[ \t]*\r?\n(?<patch>.*)(?<newline>\r?\n)```[ \t]*\s*\z',
        [System.Text.RegularExpressions.RegexOptions]::Singleline
    )
    if (-not $fencedDiff.Success) {
        throw "Clipboard must contain exactly one fenced diff code block."
    }

    $patch = $fencedDiff.Groups["patch"].Value + $fencedDiff.Groups["newline"].Value
    if ($patch -notmatch '(?m)^diff --git a/.+ b/.+$') {
        throw "Clipboard diff is missing a 'diff --git a/path b/path' header."
    }

    $repoRoot = & git rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($repoRoot)) {
        throw "Current directory is not inside a Git repository."
    }
    $repoRoot = $repoRoot.Trim()

    $tempFile = Join-Path ([System.IO.Path]::GetTempPath()) ("clipboard-patch-{0}.diff" -f [guid]::NewGuid().ToString("N"))
    try {
        [System.IO.File]::WriteAllText($tempFile, $patch, [System.Text.UTF8Encoding]::new($false))

        & git -C $repoRoot apply --check -- $tempFile
        if ($LASTEXITCODE -ne 0) {
            throw "Clipboard patch failed git apply --check."
        }

        & git -C $repoRoot apply -- $tempFile
        if ($LASTEXITCODE -ne 0) {
            throw "git apply failed."
        }

        Write-Host "Applied clipboard patch in: $repoRoot" -ForegroundColor Green
    }
    finally {
        Remove-Item -LiteralPath $tempFile -Force -ErrorAction SilentlyContinue
    }
}

Set-Alias gpatch Apply-ClipboardGitPatch

function pyzip {
    param(
        [Parameter(Position = 0)]
        [string]$Path = ".",

        [switch]$Hash
    )

    $resolved = Resolve-Path -LiteralPath $Path -ErrorAction SilentlyContinue
    if (-not $resolved) {
        Write-Host "Path not found: $Path" -ForegroundColor Red
        return
    }

    $target = $resolved.Path
    if (-not (Test-Path -LiteralPath $target -PathType Container)) {
        Write-Host "Not a directory: $target" -ForegroundColor Red
        return
    }

    $dirNames = @(
        "venv", ".venv", "env", ".env",
        "build", "dist", "__pycache__",
        ".pytest_cache", ".mypy_cache", ".ruff_cache",
        ".tox", ".nox", "htmlcov", ".eggs"
    )
    $filePatterns = @(
        "*.egg-info",
        "*.pyc",
        "*.pyo",
        ".coverage"
    )

    foreach ($name in $dirNames) {
        Get-ChildItem -LiteralPath $target -Directory -Recurse -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq $name } |
            ForEach-Object {
                Remove-Item -LiteralPath $_.FullName -Recurse -Force
                Write-Host "Removed directory: $($_.FullName)" -ForegroundColor Yellow
            }
    }

    foreach ($pattern in $filePatterns) {
        Get-ChildItem -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue |
            Where-Object { -not $_.PSIsContainer -and $_.Name -like $pattern } |
            ForEach-Object {
                Remove-Item -LiteralPath $_.FullName -Force
                Write-Host "Removed file: $($_.FullName)" -ForegroundColor Yellow
            }
    }

    $parent = Split-Path $target -Parent
    $name = Split-Path $target -Leaf
    $zipPath = Join-Path $parent ($name + ".zip")

    if (Test-Path -LiteralPath $zipPath) {
        Remove-Item -LiteralPath $zipPath -Force
    }

    Compress-Archive -LiteralPath $target -DestinationPath $zipPath -Force

    if ($Hash) {
        $shortHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.Substring(0, 8).ToLowerInvariant()
        $hashedZipPath = Join-Path $parent ("{0}-{1}.zip" -f $name, $shortHash)

        if (Test-Path -LiteralPath $hashedZipPath) {
            Remove-Item -LiteralPath $hashedZipPath -Force
        }

        Move-Item -LiteralPath $zipPath -Destination $hashedZipPath
        $zipPath = $hashedZipPath
    }

    Write-Host "Created zip: $zipPath" -ForegroundColor Green
}

function mi($in) {mediainfo $in}
function ffp($in) {ffprobe -hide_banner $in}
function ffs($in) {ffprobe -v error -show_streams -select_streams v:0 $in}

function fff($in) {
    ffprobe -v error -count_frames -select_streams v:0 `
        -show_entries stream=nb_read_frames `
        -of default=nokey=1:noprint_wrappers=1 $in
}

function tv {
    param(
        [Parameter(Mandatory=$true, Position=0)] [string]$Path,
        [Parameter(Position=1)] [int]$Frames = 5
    )

    $resolved = Resolve-Path -LiteralPath $Path -ErrorAction SilentlyContinue
    if (-not $resolved) {
        Write-Host "File not found: $Path" -ForegroundColor Red
        return
    }

    $src = $resolved.Path
    $dir = Split-Path $src -Parent
    $base = [System.IO.Path]::GetFileNameWithoutExtension($src)
    $ext = [System.IO.Path]::GetExtension($src)
    $out = Join-Path $dir ("{0}_trim{1}f{2}" -f $base, $Frames, $ext)

    ffmpeg -y -i $src -frames:v $Frames -c copy $out
    if ($LASTEXITCODE -ne 0) {
        ffmpeg -y -i $src -frames:v $Frames $out
    }
    Write-Host "Wrote: $out" -ForegroundColor Green
}

Set-PSReadLineOption -PredictionSource History
Set-PSReadLineOption -PredictionViewStyle ListView

function lsd {
    dir | Sort-Object LastWriteTime -Descending |
        Format-Table @{Label="LastWriteTime"; Expression={$_.LastWriteTime}; Width=20},
                     @{Label="Name"; Expression={$_.Name}; Width=40} -AutoSize
}

function lsn {
    dir | Sort-Object Name |
        Format-Table @{Label="LastWriteTime"; Expression={$_.LastWriteTime}; Width=20},
                     @{Label="Name"; Expression={$_.Name}; Width=40} -AutoSize
}

function lsnr {
    dir | Sort-Object Name -Descending |
        Format-Table @{Label="LastWriteTime"; Expression={$_.LastWriteTime}; Width=20},
                     @{Label="Name"; Expression={$_.Name}; Width=40} -AutoSize
}

function lss {
    dir | Sort-Object Length -Descending |
        Format-Table @{Label="Size(KB)"; Expression={[math]::Round($_.Length / 1KB,2)}; Width=10},
                     @{Label="LastWriteTime"; Expression={$_.LastWriteTime}; Width=20},
                     @{Label="Name"; Expression={$_.Name}; Width=40} -AutoSize
}

function lsext {
    dir | Sort-Object Extension |
        Format-Table @{Label="Extension"; Expression={$_.Extension}; Width=10},
                     @{Label="LastWriteTime"; Expression={$_.LastWriteTime}; Width=20},
                     @{Label="Name"; Expression={$_.Name}; Width=40} -AutoSize
}

function lsc {
    dir | Sort-Object CreationTime -Descending |
        Format-Table @{Label="CreationTime"; Expression={$_.CreationTime}; Width=20},
                     @{Label="Name"; Expression={$_.Name}; Width=40} -AutoSize
}

function lshelp {
    @"
Available directory listing helpers:

  lsd   - List by LastWriteTime (descending, newest first)
  lsn   - List by Name (ascending, A → Z)
  lsnr  - List by Name (descending, Z → A)
  lss   - List by Size (descending, largest first)
  lsext - List by Extension (ascending)
  lsc   - List by CreationTime (descending, newest first)

Aliases:
  ls -> lsd
   l -> lsd
"@
}

# Aliases
Set-Alias ls lsd
Set-Alias d  lsd
Set-Alias l  lsn

# rm with Unix-style flags, since Remove-Item can't parse -rf:
#   rm file    rm -r dir    rm -rf a b *.tmp
# -r removes folders; -f also removes hidden/read-only items and stays quiet
# about paths that don't exist. Without -r a folder is refused, not prompted.
Remove-Item Alias:rm -Force -ErrorAction SilentlyContinue
function rm {
    $recurse = $false; $force = $false; $paths = @()
    foreach ($a in $args) {
        if ("$a" -cmatch '^-[rRf]+$') {
            if ("$a" -match 'r') { $recurse = $true }
            if ("$a" -cmatch 'f') { $force = $true }
        } else { $paths += "$a" }
    }
    if (-not $paths) { Write-Error 'usage: rm [-rf] <path>...'; return }
    foreach ($p in $paths) {
        $items = @(Get-Item -Path $p -Force -ErrorAction SilentlyContinue)
        if (-not $items) {
            if (-not $force) { Write-Error "rm: no such file or folder: $p" }
            continue
        }
        foreach ($item in $items) {
            if ($item.PSIsContainer -and -not $recurse) {
                Write-Error "rm: $($item.FullName) is a folder (use -r)"
                continue
            }
            Remove-Item -LiteralPath $item.FullName -Recurse:$recurse -Force:$force
        }
    }
}


function cpath {
    param(
        [Parameter(ValueFromPipeline=$true, ValueFromRemainingArguments=$true)]
        [string]$Path
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        # No arg: use current dir
        $full = (Get-Location).Path
    } else {
        $full = (Resolve-Path -Path $Path -ErrorAction Stop).Path
    }

    $full | Set-Clipboard
    Write-Output "Copied: $full"
}

# Short alias
Set-Alias c cpath

# ---- cpu / gpu: what's using the machine right now, busiest first ----------
#   cpu   gpu          top 12, measured over about a second
#   cpu 25   gpu -mem  more rows; sort by RAM / VRAM instead
# Processes with the same name are added together (Count says how many).
function cpu([int]$Top = 12, [switch]$Mem) {
    # These counters only go up, so usage is the change between two reads.
    $read = {
        Get-CimInstance Win32_PerfRawData_PerfProc_Process -Property Name, IDProcess, PercentProcessorTime, WorkingSetPrivate, Timestamp_Sys100NS |
            Where-Object { $_.IDProcess -notin 0, $PID }  # not the totals, nor this shell, busy measuring
    }
    $before = @{}
    & $read | ForEach-Object { $before[$_.IDProcess] = $_ }
    Start-Sleep -Milliseconds 500
    $rows = & $read | ForEach-Object {
        $old = $before[$_.IDProcess]
        $share = if ($old) { ($_.PercentProcessorTime - $old.PercentProcessorTime) / ($_.Timestamp_Sys100NS - $old.Timestamp_Sys100NS) } else { 0 }
        [pscustomobject]@{
            Name  = $_.Name -replace '#\d+$'
            Usage = [math]::Max(0.0, 100 * $share / [Environment]::ProcessorCount)
            Bytes = $_.WorkingSetPrivate
        }
    }
    $os = Get-CimInstance Win32_OperatingSystem -Property TotalVisibleMemorySize, FreePhysicalMemory
    $total = ($rows | Measure-Object Usage -Sum).Sum
    "CPU {0:N0}% busy, RAM {1:N1} of {2:N1} GB used" -f $total, (($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB), ($os.TotalVisibleMemorySize / 1MB)
    Show-Usage $rows 'CPU %' 'RAM MB' $Top $Mem
}

function gpu([int]$Top = 12, [switch]$Mem) {
    $read = { Get-CimInstance Win32_PerfRawData_GPUPerformanceCounters_GPUEngine -Property Name, UtilizationPercentage, Timestamp_Sys100NS }
    $before = @{}
    & $read | ForEach-Object { $before[$_.Name] = $_ }
    Start-Sleep -Milliseconds 700
    # A process has a row per engine (3D, copy, video...). Like Task Manager, count its busiest one.
    $busiest = @{}
    & $read | ForEach-Object {
        $old = $before[$_.Name]
        if ($old -and $_.Name -match '^pid_(\d+)_') {
            $id = [int]$Matches[1]
            $usage = 100 * ($_.UtilizationPercentage - $old.UtilizationPercentage) / ($_.Timestamp_Sys100NS - $old.Timestamp_Sys100NS)
            $busiest[$id] = [math]::Max([double]$busiest[$id], $usage)
        }
    }
    $names = @{}
    Get-Process | ForEach-Object { $names[$_.Id] = $_.Name }
    # LocalUsage, not DedicatedUsage: that one can claim more memory than the card has.
    $rows = Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUProcessMemory -Property Name, LocalUsage | ForEach-Object {
        $id = [int]($_.Name -replace '^pid_(\d+)_.*', '$1')
        [pscustomobject]@{ Name = $names[$id] ?? "pid $id"; Usage = [double]$busiest[$id]; Bytes = $_.LocalUsage }
        $busiest.Remove($id)  # with two GPUs a process has two memory rows: count its usage once
    }
    if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
        nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu --format=csv,noheader,nounits | ForEach-Object {
            $name, $busy, $used, $size, $temp = $_ -split ', '
            "{0}: {1}% busy, VRAM {2:N1} of {3:N1} GB used, {4}°C" -f $name, $busy, ($used / 1KB), ($size / 1KB), $temp
        }
    }
    Show-Usage $rows 'GPU %' 'VRAM MB' $Top $Mem
}

function Show-Usage($Rows, [string]$UsageLabel, [string]$MemLabel, [int]$Top, [bool]$ByMem) {
    $order = if ($ByMem) { $MemLabel, $UsageLabel } else { $UsageLabel, $MemLabel }
    $Rows | Group-Object Name | ForEach-Object {
        [pscustomobject]@{
            Name        = $_.Name
            $UsageLabel = [math]::Round(($_.Group | Measure-Object Usage -Sum).Sum, 1)
            $MemLabel   = [int](($_.Group | Measure-Object Bytes -Sum).Sum / 1MB)
            Count       = $_.Count
        }
    } | Sort-Object $order -Descending | Select-Object -First $Top |
        Format-Table Name, @{ Name = $UsageLabel; Expression = $UsageLabel; FormatString = 'N1' }, $MemLabel, Count -AutoSize
}

# ---- keys: the shortcuts we've set up, read live from each app's config ----
#   keys              all of them, system-wide ones last (nearest the prompt)
#   keys win+w        only rows containing that text (key, app or description)
# AutoHotkey descriptions are the comment on or right above each hotkey.
function keys([string]$Filter) {
    $rows = [Collections.Generic.List[object]]::new()
    function Add-Key($App, $Keys, $Does) { $rows.Add([pscustomobject]@{ App = $App; Keys = $Keys; Does = "$Does".Trim() }) }
    function Read-Json($Path) { if (Test-Path $Path) { Get-Content $Path -Raw | ConvertFrom-Json } }
    # ctrl+shift+d -> Ctrl+Shift+D
    function Format-Key($Keys) { (Get-Culture).TextInfo.ToTitleCase("$Keys".ToLower()) }
    # switchToTab, next-file, open_in_explorer -> separate words
    function Format-Words($Text) { ("$Text" -creplace '([a-z])([A-Z])', '$1 $2' -replace '[_-]', ' ').ToLower().Trim() }
    # Windows virtual key number -> name
    function Get-KeyName([int]$Code) {
        $known = @{ 16 = 'Shift'; 17 = 'Ctrl'; 18 = 'Alt'; 32 = 'Space'; 91 = 'Win'; 92 = 'Win'; 93 = 'Menu'; 160 = 'Shift'; 161 = 'Shift'
            162 = 'Ctrl'; 163 = 'Ctrl'; 164 = 'Alt'; 165 = 'Alt'; 187 = '='; 189 = '-'; 191 = '/'; 192 = '`'; 260 = 'Win' }
        $known[$Code] ?? [string][ConsoleKey]$Code
    }

    # mpv
    foreach ($line in Get-Content "$env:APPDATA\mpv\input.conf" -ErrorAction SilentlyContinue) {
        if ($line -match '^\s*([^#\s]\S*)\s+(.+)$') { Add-Key 'mpv' $Matches[1] $Matches[2] }
    }
    Get-ChildItem "$env:APPDATA\mpv\scripts\*.lua" -ErrorAction SilentlyContinue |
        Select-String '^\s*mp\.add_(?:forced_)?key_binding\("([^"]+)",\s*"([^"]+)"' |
        ForEach-Object { Add-Key 'mpv' $_.Matches[0].Groups[1].Value (Format-Words $_.Matches[0].Groups[2].Value) }

    # opencode
    foreach ($bind in (Read-Json "$HOME\.config\opencode\cli.json").keybinds.PSObject.Properties) {
        Add-Key 'opencode' ((Format-Key $bind.Value) -replace ',', ', ') ($bind.Name -replace '\.', ' ')
    }

    # Claude Code (null means a default was switched off)
    foreach ($group in (Read-Json "$HOME\.claude\keybindings.json").bindings) {
        foreach ($bind in $group.bindings.PSObject.Properties | Where-Object Value) {
            Add-Key 'Claude Code' (Format-Key $bind.Name) ($bind.Value -replace '^command:', '/' -replace ':', ' ')
        }
    }

    # PowerShell prompt
    foreach ($bind in Get-PSReadLineKeyHandler -Bound | Where-Object Group -eq 'Custom') {
        Add-Key 'PowerShell prompt' $bind.Key $bind.Description
    }

    # Windows Terminal
    $terminal = Read-Json "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
    foreach ($bind in @($terminal.keybindings) + @($terminal.actions) | Where-Object keys) {
        $does = if ($bind.id) { Format-Words ($bind.id -replace '^\w+\.') }
                elseif ($bind.command -is [string]) { Format-Words $bind.command }
                else { "$(Format-Words $bind.command.action) $($bind.command.index)" }
        # Its tab numbers start at 0
        Add-Key 'Windows Terminal' (Format-Key ($bind.keys -join ', ')) ($does -replace 'tab ?(\d+)', { "tab $([int]$_.Groups[1].Value + 1)" })
    }

    # AutoHotkey: the scripts Windows starts at login
    $ahk = @{}
    foreach ($file in Get-ChildItem (Join-Path ([Environment]::GetFolderPath('Startup')) '*.ahk')) {
        $comment = ''; $inComment = $false
        foreach ($line in Get-Content $file) {
            if ($line -match '^\s*;\s*(.*)$') {
                if (-not $inComment) { $comment = $Matches[1] }
                $inComment = $true
                continue
            }
            $inComment = $false
            if ($line -match '^\s*([\^!+#<>*~$]*)(\w+)::\s*([^;]*?)\s*(?:;\s*(.+))?$') {
                $mods, $key, $body, $note = $Matches[1], $Matches[2], $Matches[3], $Matches[4]
                $combo = @(
                    if ($mods.Contains('^')) { 'Ctrl' }
                    if ($mods.Contains('!')) { 'Alt' }
                    if ($mods.Contains('+')) { 'Shift' }
                    if ($mods.Contains('#')) { 'Win' }
                    if ($key.Length -eq 1) { $key.ToUpper() } else { $key }
                ) -join '+'
                # Drop the comment's own "Press Win+W to" / "Win + Q ->" / "F20 for"
                $does = ($note, $comment, (Format-Words ($body -replace '\(\)')) | Where-Object { $_ } | Select-Object -First 1) -replace '^.*?->\s*' -replace '^Press \S+ (to )?' -replace '^F\d+ (for )?'
                $ahk[$combo] = $does
                Add-Key 'AutoHotkey' $combo $does
            } else { $comment = '' }
        }
    }

    # PowerToys: every hotkey of the modules that are switched on
    $powerToys = "$env:LOCALAPPDATA\Microsoft\PowerToys"
    $enabled = (Read-Json "$powerToys\settings.json").enabled.PSObject.Properties | Where-Object Value | ForEach-Object Name
    foreach ($module in $enabled) {
        $path = "$powerToys\$module\settings.json"
        $found = @()
        if ($module -eq 'CmdPal') {
            $path = "$env:LOCALAPPDATA\Packages\Microsoft.CommandPalette_8wekyb3d8bbwe\LocalState\settings.json"
        }
        if (Test-Path $path) {
            $found = [regex]::Matches((Get-Content $path -Raw), '"([\w-]+)"\s*:\s*(?:\{\s*"value"\s*:\s*)?(\{\s*"win"[^}]*\})')
        }
        foreach ($match in $found) {
            $hotkey = $match.Groups[2].Value | ConvertFrom-Json
            $name = $match.Groups[1].Value
            if (-not $hotkey.code -or $name -like 'Default*') { continue }
            $combo = @(
                if ($hotkey.ctrl) { 'Ctrl' }
                if ($hotkey.alt) { 'Alt' }
                if ($hotkey.shift) { 'Shift' }
                if ($hotkey.win) { 'Win' }
                Get-KeyName $hotkey.code
            ) -join '+'
            $action = (Format-Words $name) -replace '\b(activation|hotkey|shortcut|fancyzones)\b' -replace '\s+', ' '
            Add-Key 'PowerToys' $combo ("${module}: $($action.Trim())" -replace ': $')
        }
    }
    if ($enabled -contains 'Keyboard Manager') {
        $remaps = Read-Json "$powerToys\Keyboard Manager\default.json"
        foreach ($remap in @($remaps.remapKeys.inProcess) + @($remaps.remapShortcuts.global) | Where-Object originalKeys) {
            $from, $to = $remap.originalKeys, $remap.newRemapKeys | ForEach-Object { ($_ -split ';' | ForEach-Object { Get-KeyName $_ }) -join '+' }
            Add-Key 'PowerToys' $from ("sends $to" + $(if ($ahk[$to]) { ", AutoHotkey: $($ahk[$to])" }))
        }
    }

    $rows | Where-Object { "$($_.App) $($_.Keys) $($_.Does)".Contains($Filter, 'OrdinalIgnoreCase') } |
        Format-Table Keys, Does -GroupBy App -Wrap
    if (-not $Filter) { 'nvim lists its own: press Space s k inside it.' }
}





# function prompt {
#     $pathParts = (Get-Location).Path -split '\\'
#     $lastTwo = $pathParts[-1..-1] -join '\'
#     Write-Host "$lastTwo" -NoNewline
#     Write-Host " >" -ForegroundColor Cyan -NoNewline
#     return " "
# }








# # Initialize oh-my-posh first and let it define its prompt
# oh-my-posh init pwsh --config "$HOME\oh-my-posh-main\oh-my-posh-main\themes\spaceship.omp.json" | Invoke-Expression
#
# # Save the oh-my-posh prompt function before overwriting it
# $global:OriginalPrompt = $function:prompt
#
# # Define your custom wrapper prompt
# function Prompt {
#     $loc = $executionContext.SessionState.Path.CurrentLocation
#     $str = ""
#
#     if ($loc.Provider.Name -eq "FileSystem") {
#         # OSC 9;9 escape sequence with current folder
#         $str += "`e]9;9;`"$($loc.ProviderPath)`"`e\"
#     }
#
#     # Call oh-my-posh's prompt and append it
#     $str += & $global:OriginalPrompt
#
#     return $str
# }

# zoxide — `z <partial>` jumps to a frecent dir, `zi` for interactive picker.
if (Get-Command zoxide -ErrorAction SilentlyContinue) {
    Invoke-Expression (& { (zoxide init powershell | Out-String) })
}

# Per-machine overrides. Create local.ps1 next to this profile for work-only aliases/functions.
$LocalProfile = Join-Path (Split-Path $PROFILE -Parent) 'local.ps1'
if (Test-Path $LocalProfile) { . $LocalProfile }

function Get-TerminalFolderTitle {
    $location = $executionContext.SessionState.Path.CurrentLocation
    $path = if ($location.Provider.Name -eq "FileSystem") {
        $location.ProviderPath
    } else {
        $location.Path
    }

    $trimmedPath = $path.TrimEnd('\', '/')
    if ([string]::IsNullOrWhiteSpace($trimmedPath)) {
        return $path
    }

    $leaf = Split-Path -Leaf $trimmedPath
    if ([string]::IsNullOrWhiteSpace($leaf)) {
        return $trimmedPath
    }

    return $leaf
}

if ($function:prompt.ToString() -notmatch 'Set-TerminalFolderTitle') {
    $global:PromptBeforeTerminalFolderTitle = $function:prompt
}

function Set-TerminalFolderTitle {
    $title = (Get-TerminalFolderTitle) -replace [char]7, ''
    try {
        $Host.UI.RawUI.WindowTitle = $title
    } catch {
    }

    return "$([char]27)]0;$title$([char]7)"
}

function prompt {
    $titleSequence = Set-TerminalFolderTitle
    $promptText = & $global:PromptBeforeTerminalFolderTitle
    return "$titleSequence$promptText"
}
