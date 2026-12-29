# =====================================================================
#  ~/.zshrc — see ~/.config/zsh/README.md
# =====================================================================

# ---- PATH -----------------------------------------------------------
typeset -U path PATH                           # auto-dedupe
path=(
    $HOME/.local/bin
    $HOME/.cargo/bin
    $HOME/.opencode/bin
    $path
)
export PATH

# ---- Editor / pager defaults ---------------------------------------
export EDITOR=nvim
export VISUAL=nvim
export PAGER=less
export LESS='-R --mouse --wheel-lines=3'

# ---- Persistent env vars (get-env / set-env / list-env) -------------
# Equivalent of the PowerShell profile's User-scope env vars. Values live
# in a machine-local file (deliberately outside what sync-config.sh copies)
# and are exported into every shell, so programs launched from it see them.
#   set-env NAME value    persist + export now ('' removes it)
#   get-env NAME          print the persisted value
#   list-env [-r] [text]  every exported var, secret-looking values masked
#                         unless -r; optional text filters names
ZSH_ENV_FILE=${XDG_CONFIG_HOME:-$HOME/.config}/zsh/env.zsh
[[ -r $ZSH_ENV_FILE ]] && source $ZSH_ENV_FILE

_env_name_ok() {
    [[ $1 == [A-Za-z_][A-Za-z0-9_]# ]] && return
    print -u2 "invalid variable name: $1"
    return 2
}

get-env() {
    (( $# == 1 )) || { print -u2 "usage: get-env NAME"; return 2 }
    _env_name_ok $1 || return
    # Subshell: read only what the file sets, not the current session's value.
    ( unset $1; [[ -r $ZSH_ENV_FILE ]] && source $ZSH_ENV_FILE; print -r -- ${(P)1-} )
}

set-env() {
    (( $# == 2 )) || { print -u2 "usage: set-env NAME value"; return 2 }
    _env_name_ok $1 || return
    local name=$1 value=$2
    local -a lines
    [[ -r $ZSH_ENV_FILE ]] && lines=("${(@f)$(<$ZSH_ENV_FILE)}")
    lines=(${lines:#export $name=*})
    if [[ -n $value ]]; then
        lines+=("export $name=${(qq)value}")
        export $name=$value
    else
        unset $name
    fi
    mkdir -p ${ZSH_ENV_FILE:h}
    print -rl -- $lines > $ZSH_ENV_FILE
    chmod 600 $ZSH_ENV_FILE
    get-env $name
}

list-env() {
    local reveal=0 filter name
    [[ $1 == (-r|--reveal) ]] && { reveal=1; shift }
    filter=$1
    for name in ${(ko)parameters[(R)*export*]}; do
        [[ -n $filter && ${name:l} != *${filter:l}* ]] && continue
        if (( ! reveal )) && [[ ${name:u} == *(KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIAL|AUTH)* ]]; then
            print -r -- "$name=********"
        else
            print -r -- "$name=${(P)name}"
        fi
    done
}

# ---- History --------------------------------------------------------
HISTFILE=~/.zsh_history
HISTSIZE=50000
SAVEHIST=50000
setopt SHARE_HISTORY            # all shells see new entries immediately
setopt HIST_IGNORE_ALL_DUPS     # remove older dupes when a newer copy arrives
setopt HIST_IGNORE_SPACE        # entries starting with space aren't recorded
setopt HIST_REDUCE_BLANKS
setopt HIST_VERIFY              # !! expansion: confirm before running
setopt EXTENDED_HISTORY         # save timestamps

# ---- Directory navigation ------------------------------------------
setopt AUTO_CD                  # `foo/` instead of `cd foo/`
setopt AUTO_PUSHD               # `cd` pushes onto dir stack
setopt PUSHD_IGNORE_DUPS
setopt PUSHD_SILENT
setopt EXTENDED_GLOB            # **, ~, ^, etc. — see `man zshexpn`

# Match the PowerShell profile's smart cd behavior for a single path:
# files open their parent, and missing paths fall back to an existing parent.
cd() {
    if (( $# != 1 )) || [[ $1 == -* || $1 == +<-> ]]; then
        builtin cd "$@"
        return
    fi

    local target=$1 parent
    if [[ -d $target ]]; then
        builtin cd -- "$target"
    elif [[ -e $target ]]; then
        builtin cd -- "${target:A:h}"
    elif [[ $target == */* ]]; then
        parent=${target:h}
        if [[ -d $parent ]]; then
            builtin cd -- "$parent"
        else
            print -u2 "cd: cannot find path '$target' or its parent directory"
            return 1
        fi
    else
        print -u2 "cd: cannot find path '$target' or its parent directory"
        return 1
    fi
}

# ---- Completion -----------------------------------------------------
autoload -Uz compinit && compinit
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'   # case-insensitive
zstyle ':completion:*' menu select                          # arrow-key picker
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*:descriptions' format '[%d]'
setopt COMPLETE_IN_WORD         # complete from cursor, not end of word
setopt ALWAYS_TO_END            # but move cursor to end after completing

# ---- Keymap (emacs-style — the standard) ---------------------------
bindkey -e

# Treat each path component as a word while preserving filenames containing
# dots, hyphens, and underscores.
WORDCHARS=${WORDCHARS//\//}

# Up/Down: prefix-search history (type "git " then ↑ → cycle git commands)
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search

# Word-wise movement / deletion via Ctrl+arrows and Ctrl+Backspace/Delete
bindkey '^[[1;5D' backward-word        # Ctrl+Left
bindkey '^[[1;5C' forward-word         # Ctrl+Right
bindkey '^[[3;5~' kill-word            # Ctrl+Delete
bindkey '^H'      backward-kill-word   # Ctrl+Backspace
bindkey '^[[3~'   delete-char          # Delete

# Home/End across terminals
bindkey '^[[H'    beginning-of-line
bindkey '^[[F'    end-of-line
bindkey '^[[1~'   beginning-of-line
bindkey '^[[4~'   end-of-line

# Edit current command in $EDITOR — the killer feature for long commands
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey '^X^E' edit-command-line

# =====================================================================
#  Plugins (install commands in README)
# =====================================================================
ZSH_PLUGINS=$HOME/.local/share/zsh/plugins

# Ghost-text suggestions from history. → or End accepts.
if [[ -r $ZSH_PLUGINS/zsh-autosuggestions/zsh-autosuggestions.zsh ]]; then
    source $ZSH_PLUGINS/zsh-autosuggestions/zsh-autosuggestions.zsh
    ZSH_AUTOSUGGEST_STRATEGY=(history completion)
fi

# --- Shift-selection: select command-line text like a GUI editor -----
# Engine: jirutka/zsh-shift-select — pure zsh, no binaries.
if [[ -r $ZSH_PLUGINS/zsh-shift-select/zsh-shift-select.plugin.zsh ]]; then
    # Shift+Arrows / Shift+Home / Shift+End / Shift+Ctrl+Arrows = extend the
    # selection. Delete or Backspace (while selecting) = cut. None of these
    # overwrite defaults — zsh leaves the shifted keys unbound.
    source $ZSH_PLUGINS/zsh-shift-select/zsh-shift-select.plugin.zsh

    # Select-all on Ctrl+X Ctrl+A. zsh-shift-select's wrapper invokes the
    # unprefixed widget name, so both widgets must exist.
    select-all() {
        MARK=0
        REGION_ACTIVE=1
        zle end-of-buffer -w
        zle -K shift-select
    }
    zle -N select-all
    zle -N shift-select::select-all shift-select::select-and-invoke
    bindkey -M emacs '^X^A' shift-select::select-all

    # Cut on Ctrl+X while a selection is active (same as Delete/Backspace).
    # Bound only inside the transient shift-select keymap, so the global ^X
    # prefix (your ^X^E = edit-command-line) is left untouched.
    bindkey -M shift-select '^X' shift-select::kill-region

    # Paste from zsh's kill-ring. Ctrl+Y is the stock zsh/Emacs binding; Ctrl+V
    # intentionally overrides zsh's quoted-insert to match Windows paste muscle
    # memory in the command line.
    bindkey -M emacs '^V' yank

    # Undo on Ctrl+Z via zsh's built-in `undo` widget. ZLE leaves ^Z unbound,
    # and job-suspend is unaffected (it only fires while a command is running).
    bindkey -M emacs '^Z' undo
    # Built-in redo is available too — uncomment to put it on Alt+Z:
    # bindkey -M emacs '^[z' redo
fi

# --- System clipboard ------------------------------------------------
# Set $reply to the copy command for the display this shell can reach. An
# installed wl-copy/xclip isn't enough: over SSH there is no display and they
# just error out, so fall back to OSC 52, where the local terminal does the copy.
_clip_cmd() {
    if [[ -n $WAYLAND_DISPLAY ]] && (( $+commands[wl-copy] )); then
        reply=(wl-copy)
    elif [[ -n $DISPLAY ]] && (( $+commands[xclip] )); then
        reply=(xclip -selection clipboard)
    elif [[ -n $DISPLAY ]] && (( $+commands[xsel] )); then
        reply=(xsel --clipboard --input)
    else
        reply=(_clip_osc52)
    fi
}

# Copy stdin with OSC 52. Goes to /dev/tty so it works when stdout is captured.
_clip_osc52() {
    local data
    data=$(base64 | tr -d '\r\n')
    if ! { print -rn -- $'\e]52;c;'$data$'\a' > /dev/tty } 2>/dev/null; then
        print -u2 'no clipboard: no display, and no terminal for OSC 52'
        return 1
    fi
}

# Synchronous copy, used by the `c` alias and the fzf pickers. Unlike the ZLE
# path below it waits for the copy to land, which is what a command that then
# prints "Copied: ..." needs.
_clip_text() {
    local -a reply
    _clip_cmd
    print -rn -- "$1" | $reply
}

# ZLE's kill-ring lives inside the shell — Ctrl+U/Ctrl+X cuts are invisible
# to the desktop. Mirror every kill into the real clipboard so the text can
# be pasted into any other app. wl-copy forks a daemon and returns at once.
# Fired with &! (background + disown): wl-copy takes ~170ms to hand the
# selection to the compositor, which is a visible stall if the widget waits
# for it. Backgrounded it costs ~4ms. Trade-off: holding a kill key on
# autorepeat can let the copies land out of order, so the clipboard ends up
# with one of the last few kills rather than strictly the last. Harmless at
# human speed; not worth a lock. OSC 52 is written in the foreground instead,
# so it can't land in the middle of ZLE's own output.
_clip_put() {
    local -a reply
    _clip_cmd
    if [[ $reply[1] == _clip_osc52 ]]; then
        print -rn -- "$1" | _clip_osc52 2>/dev/null
    else
        print -rn -- "$1" | $reply 2>/dev/null &!
    fi
}

# Wrap the kill widgets: run the builtin (.name), then export $CUTBUFFER.
for _w in kill-whole-line kill-line backward-kill-word kill-word kill-region; do
    eval "clip-$_w() { zle .$_w; _clip_put \"\$CUTBUFFER\" }"
    zle -N clip-$_w
done
unset _w
bindkey -M emacs '^U'      clip-kill-whole-line     # cut whole line
bindkey -M emacs '^K'      clip-kill-line           # cut to end of line
bindkey -M emacs '^W'      clip-backward-kill-word
bindkey -M emacs '^[[3;5~' clip-kill-word           # Ctrl+Delete
bindkey -M emacs '^H'      clip-backward-kill-word  # Ctrl+Backspace

# Cutting a shift-select region (Ctrl+X, Delete, Backspace) — redefining
# the plugin's function is enough, the widget already points at it.
if (( $+widgets[shift-select::kill-region] )); then
    function shift-select::kill-region() {
        zle kill-region -w
        _clip_put "$CUTBUFFER"
        zle -K main
    }
fi

# Copy without cutting: whole line, or the selection if one is active.
# On ^X^W / ^W, not ^C — ^C is the tty's intr char and raises SIGINT
# before ZLE ever sees it, so it can't be bound.
clip-copy-line() {
    if (( REGION_ACTIVE )); then
        zle .copy-region-as-kill
        _clip_put "$CUTBUFFER"
        zle -K main
    else
        _clip_put "$BUFFER"
    fi
}
zle -N clip-copy-line
bindkey -M emacs        '^X^W' clip-copy-line
(( $+widgets[shift-select::kill-region] )) && bindkey -M shift-select '^W' clip-copy-line

# Syntax highlighting — must be sourced LAST among plugins.
if [[ -r $ZSH_PLUGINS/fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh ]]; then
    source $ZSH_PLUGINS/fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh
fi

# =====================================================================
#  Tool integrations
# =====================================================================

# fzf: Ctrl+R = fuzzy history, Ctrl+T = fuzzy file insert, Alt+C = fuzzy cd
if command -v fzf >/dev/null 2>&1; then
    if [[ -r /usr/share/fzf/shell/key-bindings.zsh ]]; then
        source /usr/share/fzf/shell/key-bindings.zsh
        [[ -r /usr/share/fzf/shell/completion.zsh ]] && source /usr/share/fzf/shell/completion.zsh
    else
        eval "$(fzf --zsh)" 2>/dev/null
    fi
    export FZF_DEFAULT_OPTS='--height 40% --layout=reverse --border'
    command -v fd >/dev/null 2>&1 && export FZF_DEFAULT_COMMAND='fd --type f --hidden --exclude .git'
fi

# --- fzf pickers -----------------------------------------------------
# Ports of the PowerShell profile's fc/fn/fe/fcd/fgf/fh helpers. Each one
# fuzzy-picks under $PWD and then does something with the choice. `fd` is used
# when present (respects .gitignore, much faster); `find` is the fallback.
_fzf_candidates() {
    local kind=$1
    if command -v fd >/dev/null 2>&1; then
        local -a args=(--hidden --follow --exclude .git)
        case $kind in
            file) args+=(--type f) ;;
            dir)  args+=(--type d) ;;
            *)    args+=(--type f --type d) ;;
        esac
        fd "${args[@]}"
    else
        case $kind in
            file) find . -name .git -prune -o -type f -print ;;
            dir)  find . -name .git -prune -o -type d -print ;;
            *)    find . -name .git -prune -o -print ;;
        esac 2>/dev/null
    fi
}

# $1 = any|file|dir, $2 = prompt. Prints the absolute path, or fails if the
# picker was cancelled.
_fzf_pick_path() {
    if ! command -v fzf >/dev/null 2>&1; then
        print -u2 'fzf is not installed or not on PATH.'
        return 1
    fi
    local sel
    sel=$(_fzf_candidates "$1" | fzf --height 40% --layout=reverse --prompt "$2") || return 1
    [[ -n $sel ]] || return 1
    print -r -- "${sel:A}"   # :A absolutizes and drops fd's trailing slash
}

# Reveal a path in the desktop file manager. Only nautilus/nemo/dolphin take a
# "select this file" flag; anything else falls back to opening the parent dir.
_fzf_reveal() {
    local target=$1
    if [[ -d $target ]]; then
        xdg-open "$target" >/dev/null 2>&1 &!
    elif command -v nautilus >/dev/null 2>&1; then
        nautilus --select "$target" >/dev/null 2>&1 &!
    elif command -v nemo >/dev/null 2>&1; then
        nemo "$target" >/dev/null 2>&1 &!
    elif command -v dolphin >/dev/null 2>&1; then
        dolphin --select "$target" >/dev/null 2>&1 &!
    else
        xdg-open "${target:h}" >/dev/null 2>&1 &!
    fi
}

# fc shadows zsh's history-editing builtin — same trade the Windows profile
# makes with `Set-Alias fc -Force`. `builtin fc -l` still works (and `fh` below
# is the fuzzy replacement for browsing history).
fc() {
    local p
    p=$(_fzf_pick_path any 'copy path> ') || return
    _clip_text "$p" && print -r -- "Copied: $p"
}

fn()  { local p; p=$(_fzf_pick_path file 'nvim file> ') || return; nvim -- "$p" }
fcd() { local p; p=$(_fzf_pick_path dir  'cd> ')        || return; builtin cd -- "$p" }
fe()  { local p; p=$(_fzf_pick_path any  'open> ')      || return; _fzf_reveal "$p" }

# Pick a dirty file out of `git status` and edit it. Paths from `git status
# --short` are relative to the repo root, not $PWD, so resolve against it.
fgf() {
    if ! command -v fzf >/dev/null 2>&1; then
        print -u2 'fzf is not installed or not on PATH.'
        return 1
    fi
    local root sel file
    root=$(git rev-parse --show-toplevel 2>/dev/null) || {
        print -u2 'not inside a git repository.'
        return 1
    }
    sel=$(git -C "$root" status --short | fzf --height 40% --layout=reverse --prompt 'git file> ') || return
    [[ -n $sel ]] || return
    file=${sel:3}                          # strip the two status columns + space
    [[ $file == *' -> '* ]] && file=${file##* -> }   # renames: take the new name
    file=${${file#\"}%\"}                  # git quotes paths with odd characters
    nvim -- "$root/$file"
}

# Fuzzy-pick a past command and put it on the clipboard (rather than running
# it, which is what Ctrl+R already does).
fh() {
    if ! command -v fzf >/dev/null 2>&1; then
        print -u2 'fzf is not installed or not on PATH.'
        return 1
    fi
    local sel
    sel=$(builtin fc -rln 1 | awk '!seen[$0]++' |
        fzf --height 40% --layout=reverse --prompt 'history> ') || return
    [[ -n $sel ]] || return
    _clip_text "$sel" && print 'Copied command to clipboard.'
}

# nvm: Node version manager (skipped if not installed)
export NVM_DIR="$HOME/.nvm"
[[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"
[[ -s "$NVM_DIR/bash_completion" ]] && source "$NVM_DIR/bash_completion"

# zoxide: smart cd. `z foo` jumps to a recently/frequently-used dir.
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init zsh)"

# yazi: `yy` changes this shell to Yazi's directory when it exits.
yy() {
    local cwd_file cwd yazi_status
    cwd_file=$(mktemp -t yazi-cwd.XXXXXX) || return 1

    command yazi "$@" --cwd-file="$cwd_file"
    yazi_status=$?

    if cwd=$(<"$cwd_file") && [[ -n $cwd && $cwd != $PWD ]]; then
        builtin cd -- "$cwd"
    fi
    command rm -f -- "$cwd_file"

    return $yazi_status
}

# Hostname in the prompt when SHOW_HOSTNAME is truthy (set-env SHOW_HOSTNAME 1).
# Checked before every prompt so toggling it takes effect immediately;
# starship.toml shows $PROMPT_HOST via its env_var module. opencode and
# Claude Code read the same variable (opencode/plugins/prompt-status/tui.tsx,
# claude/statusline.sh).
_prompt_host() {
    if [[ ${SHOW_HOSTNAME:l} == (1|true|yes|on) ]]; then
        export PROMPT_HOST=${HOST%%.*}
    else
        unset PROMPT_HOST
    fi
}
autoload -Uz add-zsh-hook
add-zsh-hook precmd _prompt_host

# starship prompt
command -v starship >/dev/null 2>&1 && eval "$(starship init zsh)"

# =====================================================================
#  Aliases
# =====================================================================
if command -v eza >/dev/null 2>&1; then
    alias ls='eza --group-directories-first'
    alias ll='eza -lh --group-directories-first --git'
    alias la='eza -lah --group-directories-first --git'
    alias lt='eza --tree --level=2 --group-directories-first'
else
    alias ls='ls --color=auto --group-directories-first'
    alias ll='ls -lh'
    alias la='ls -lah'
fi

command -v bat >/dev/null 2>&1 && alias cat='bat --paging=never --style=plain'

alias grep='grep --color=auto'
alias d='dir -a'
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'

alias g='git'
alias gs='git status'
alias gd='git diff'
alias gl='git log --oneline --graph --decorate -20'
alias gsf=fgf                  # matches the PowerShell `gsf`
# git add + commit + push in one go: `gap fix the thing` (matches the PowerShell `gap`)
gap() { git add . && git commit -m "$*" && git push; }

alias nvcon='nvim ~/.config/nvim/init.lua'
alias nvzsh='nvim ~/.zshrc'
alias nvwez='nvim ~/.config/wezterm/wezterm.lua'
alias nvstar='nvim ~/.config/starship.toml'
alias sz='source ~/.zshrc'

alias yolo='claude --dangerously-skip-permissions'
alias oc='opencode'
# Shadows the GNU assembler at the prompt only; builds still find it.
alias as='agent-session'
alias kolo='opencode run --dangerously-skip-permissions'
alias codexyolo='codex --dangerously-bypass-approvals-and-sandbox'

serve() { python3 -m http.server 8000; }

# Sound of Sorting project helpers
# Usage: sosb <worktree>  (e.g. sosb kimi, sosb claude)
#        sosr <worktree>  (e.g. sosr kimi, sosr claude)
unfunction sosb 2>/dev/null
sosb() {
  local name="${1:-kimi}"
  local build="$HOME/dev/sort-projects/sos-${name}/sos-mod/build"
  if [[ ! -d "$build" ]]; then
    echo "Build dir not found: $build" >&2
    return 1
  fi
  cd "$build" && make -j$(nproc)
}
unfunction sosr 2>/dev/null
sosr() {
  local name="${1:-kimi}"
  local bin="$HOME/dev/sort-projects/sos-${name}/sos-mod/build/src/sound-of-sorting_artefacts/Sound of Sorting"
  echo "[sosr] running: $bin"
  if [[ ! -x "$bin" ]]; then
    echo "Binary not found: $bin" >&2
    echo "Run: sosb $name" >&2
    return 1
  fi
  "$bin"
}

finder() {
  local dir="${1:-.}"
  dir="$(cd "$dir" && pwd)"

  if pgrep -x nautilus > /dev/null && command -v xdotool > /dev/null; then
    xdotool search --class nautilus windowactivate
    xdotool key ctrl+t
    sleep 0.1
    xdotool type --delay 1 "$dir"
    xdotool key Return
  else
    nautilus "$dir" &> /dev/null &|
  fi
}

nemo-tab() {
  nemo -t . &> /dev/null &|
}

dolphin-tab() {
  dolphin . &> /dev/null &|
}

mspeed() { gsettings set org.gnome.desktop.peripherals.mouse speed "$1"; }
restoggle() { gdisplay res toggle; }
zoom() { gdisplay scale "$1"; }

ggx() { git log --oneline -n "${1:-10}"; }

# ---- push / pull: copy to the same place on another machine --------
# A path under your home folder maps to the same path under the other
# machine's home: ~/dev/x here is C:\Users\you\dev\x on Windows. Hosts are
# the aliases in ~/.ssh/hosts.conf (machine-local, never in the repo). With no
# host: argument the default is $MIRROR_HOST (set-env MIRROR_HOST <host>).
#   push <path>... [host:]          here -> same path on host
#   pull <path>... [host:]          host -> same path here (pull renders/*.exr
#                                   works: pull never globs locally)
#   push <path>... host:<remote>    explicit destination (ending in / = folder)
#   pull host:<remote> [<folder>]   explicit source, into . by default
#   -n                              show the sftp commands, copy nothing
#   -h                              examples
# Paths outside home have no mirror: they go to (and come from) ~/inbox there.
# Uses sftp rather than scp: one connection, creates missing folders, and
# works the same whatever OS or shell the other machine runs.
_mirror_help() {
    local h=${MIRROR_HOST:-myhost} default
    if [[ -n $MIRROR_HOST ]]; then default="$h (MIRROR_HOST)"
    else default="none set; examples use $h (set-env MIRROR_HOST $h)"; fi
    command cat <<EOF
push / pull: copy to the same place on another machine
Default host: $default. Hosts are the aliases in ~/.ssh/hosts.conf.
The part of the path after your home folder stays the same: ~/X here is ~/X there.
Existing files are overwritten. Examples, run from ~/dev/proj:

Send
  push out.mp4                   -> $h ~/dev/proj/out.mp4
  push renders                   whole folder -> $h ~/dev/proj/renders/
  push a.txt b.txt renders       several at once, same rule for each
  push *.exr                     wildcard, expanded here
  push ~/notes.md                full paths work too -> $h ~/notes.md
  push /mnt/data/clip.mov        outside home -> $h ~/inbox/clip.mov

Get back
  pull out.mp4                   $h ~/dev/proj/out.mp4 -> ./out.mp4
  pull renders                   whole folder back
  pull renders/*.exr             wildcard, matched on $h (no quotes needed)
  pull /mnt/data/clip.mov        $h ~/inbox/clip.mov -> /mnt/data

Exact location on the other side
  push out.mp4 ${h}:~/Desktop/          into Desktop (trailing / = folder)
  push out.mp4 ${h}:~/Videos/final.mp4  different folder and name
  pull ${h}:~/Downloads/clip.mp4        anything there -> current folder
  pull ${h}:~/Downloads/clip.mp4 /tmp   -> a folder you choose

Other
  push -n renders                dry run: show what would happen, copy nothing
  push out.mp4 otherhost:        another host from hosts.conf
  ssh $h / sftp $h / scp out.mp4 ${h}:   plain ssh tools use the same aliases
EOF
}
_mirror_q() {   # sftp batch quoting into REPLY; with $2, * and ? stay wildcards
    local q='"' s=$1
    s=${s//$q/\\$q}
    [[ -n $2 ]] && { s=${s//\*/$q*$q}; s=${s//\?/$q?$q} }
    REPLY=$q$s$q
}
_mirror_parent() {   # parent of remote path $1 into REPLY
    if [[ $1 != */* ]]; then REPLY=.
    else REPLY=${1%/*}; REPLY=${REPLY:-/}; fi
}
_mirror_mkdirs() {   # sftp's mkdir makes one level: add one per level of $1 to the caller's $batch
    [[ -z $1 || $1 == . || $1 == / ]] && return
    local -a parts=(${(s:/:)1})
    local i lead=
    [[ $1 == /* ]] && lead=/
    for (( i = 1; i <= $#parts; i++ )); do
        _mirror_q $lead${(j:/:)parts[1,i]}
        batch+=("-@mkdir $REPLY")
    done
}
_mirror() {
    # Without this, `1>&3 | grep` below tees stdout into the pipe too (doubled
    # output) and $pipestatus reports the tee instead of sftp.
    setopt local_options no_multios
    local mode=$1; shift
    local dry= host= remote= explicit= a dir dest shown from to qa code REPLY
    local -a paths pairs
    local -aU batch=(@progress)
    for a in "$@"; do
        # A newline in a name would start a new sftp command, and "!cmd" runs a
        # local shell command, so refuse control characters in any argument.
        if [[ $a == *[[:cntrl:]]* ]]; then
            print -u2 "$mode: names with control characters (like newlines) aren't supported"; return 1
        elif [[ $a == -n ]]; then dry=1
        elif [[ $a == (-h|--help) ]]; then _mirror_help; return 0
        # host: or host:path; 2+ characters before the colon, like scp
        elif [[ $a =~ '^([A-Za-z][A-Za-z0-9_.@-]+):(.*)$' ]]; then
            [[ -n $host ]] && { print -u2 "$mode: give one host: at most"; return 2 }
            host=$match[1] remote=$match[2]
        else paths+=("$a")
        fi
    done
    [[ -n $remote ]] && explicit=1
    [[ $remote == \~ || $remote == \~/* ]] && remote=${${remote#\~}#/}   # sftp starts in home
    [[ -n $explicit && -z $remote ]] && remote=.
    if [[ $mode == pull && -n $explicit ]]; then
        (( $#paths <= 1 )) || { print -u2 "pull host:path takes at most one local folder"; return 2 }
    elif (( ! $#paths )); then
        print -u2 "usage: $mode <path>... [host:]   ($mode -h for examples)"; return 2
    fi
    host=${host:-$MIRROR_HOST}
    [[ -z $host ]] && { print -u2 "$mode: no host. Name one ($mode file <host>:) or set a default: set-env MIRROR_HOST <host>"; return 2 }
    # Must look like a host: one starting with - would be read as an sftp option.
    [[ $host =~ '^[A-Za-z][A-Za-z0-9_.@-]*$' ]] || { print -ru2 -- "$mode: MIRROR_HOST isn't a host name: $host"; return 2 }
    for a in $paths; do
        [[ $a == *\\* ]] && { print -ru2 -- "$mode: names with a backslash aren't supported: $a"; return 1 }
        [[ $mode == pull || -e $a || -L $a ]] || { print -ru2 -- "push: not found: $a"; return 1 }
    done

    if [[ $mode == push ]]; then
        for a in $paths; do
            a=${${a:a}%/}
            if [[ -n $explicit ]]; then
                if [[ $remote == . || $remote == */ ]] || (( $#paths > 1 )); then
                    dir=${remote%/}; dir=${dir:-/}; dest=$dir
                else _mirror_parent $remote; dir=$REPLY; dest=$remote; fi
            elif [[ $a == $HOME ]]; then print -u2 "push: won't copy your whole home folder"; return 1
            elif [[ $a == $HOME/* ]]; then _mirror_parent ${a#$HOME/}; dir=$REPLY; dest=$dir
            else dir=inbox; dest=inbox
            fi
            if [[ $dest == /* ]]; then shown=$dest; elif [[ $dest == . ]]; then shown='~'; else shown="~/$dest"; fi
            print -r -- "push ${a/#$HOME/~} -> $host:$shown"
            _mirror_mkdirs $dir
            _mirror_q $a; qa=$REPLY; _mirror_q $dest
            batch+=("@put -R $qa $REPLY")
        done
    else
        if [[ -n $explicit ]]; then
            pairs=($remote ${${paths[1]:-.}:a})
        else
            for a in $paths; do
                a=${${a:a}%/}
                if [[ $a == $HOME ]]; then print -u2 "pull: won't copy your whole home folder"; return 1
                elif [[ $a == $HOME/* ]]; then pairs+=(${a#$HOME/} ${a:h})
                else pairs+=(inbox/${a:t} ${a:h})
                fi
            done
        fi
        for from to in $pairs; do
            print -r -- "pull $host:$from -> ${to/#$HOME/~}"
            [[ -z $dry ]] && mkdir -p -- $to
            _mirror_q $from 1; qa=$REPLY; _mirror_q $to
            batch+=("@get -R $qa $REPLY")
        done
    fi

    if [[ -n $dry ]]; then print -rl -- "  sftp $host> "$^batch; return 0; fi
    # BatchMode=no before -b keeps password/passphrase prompts working; grep
    # drops the harmless errors from mkdir on folders that already exist.
    { sftp -o BatchMode=no -b =(print -rl -- $batch) $host 2>&1 1>&3 3>&- |
        command grep -v '^remote mkdir "' >&2; code=$pipestatus[1] } 3>&1
    (( code )) && print -u2 "$mode failed (sftp exit $code)"
    return $code
}
# `function name` form: a plain `pull()` would trip over the alias on re-source.
function push { _mirror push "$@" }
function pull { _mirror pull "$@" }
alias pull='noglob pull'   # leave * and ? in pull paths for the remote side

# c: copy the absolute path of a file/dir (or cwd if no arg) to the clipboard.
# Mirrors the Windows `c` alias (cpath). Uses wl-copy (Wayland), xclip/xsel (X11), else OSC 52 (SSH).
c() {
  local target="${1:-.}" full
  if ! full="$(realpath -e -- "$target" 2>/dev/null)"; then
    echo "c: no such path: $target" >&2
    return 1
  fi
  _clip_text "$full" || return 1
  echo "Copied: $full"
}

# mkcd: make a folder (and any missing parents) and cd into it.
# Matches the PowerShell `mkcd`.
mkcd() {
  (( $# == 1 )) || { echo "usage: mkcd <dir>" >&2; return 2; }
  mkdir -p -- "$1" && cd -- "$1"
}

# ---- cpu / gpu: what's using the machine right now, busiest first ----
#   cpu   gpu          top 12, measured over about a second
#   cpu 25   gpu -mem  more rows; sort by RAM / VRAM instead
# Same as in the PowerShell profile: 100% is the whole machine (top and htop
# call one core 100%), and processes with the same name are added together.
_usage_args() {   # <command> [args]: sets the caller's $top and $mem
    local name=$1 arg
    shift
    for arg; do
        case $arg in
            <->)           top=$arg ;;
            -mem|--mem|-m) mem=1 ;;
            *)             print -u2 "usage: $name [rows] [-mem]"; return 2 ;;
        esac
    done
}

# <usage label> <memory label>; rows on stdin: name, usage, MB, count (tab-separated)
_usage_table() {
    local -a order=(-k2,2nr -k3,3nr)
    (( mem )) && order=(-k3,3nr -k2,2nr)
    LC_ALL=C sort -t $'\t' $order | head -n $top | LC_ALL=C awk -F '\t' -v usage="$1" -v memory="$2" '
        BEGIN { printf "\n%-18s %6s %8s %6s\n", "Name", usage, memory, "Count" }
        { printf "%-18s %6.1f %8d %6d\n", $1, $2, $3, $4 }'
}

cpu() {
    local top=12 mem=0 header
    _usage_args cpu "$@" || return
    # The kernel only keeps running totals, so usage is the change between two reads.
    {
        command cat /proc/stat /proc/[0-9]*/stat
        sleep 1
        echo second
        command cat /proc/stat /proc/[0-9]*/stat
        command grep RssAnon /proc/[0-9]*/status   # memory not shared with others
        command cat /proc/meminfo
    } 2>/dev/null | LC_ALL=C awk '
        $0 == "second" { second = 1 }
        $1 == "cpu" {   # user nice system idle iowait irq softirq steal
            sum = 0
            for (i = 2; i <= 9; i++) sum += $i
            ticks = sum - ticks
            idle = $5 + $6 - idle
        }
        /^[0-9]+ \(/ {   # pid (name) state ...; the name can contain spaces and brackets
            name = substr($0, length($1) + 3)
            sub(/\) [^)]*$/, "", name)
            rest = $0
            sub(/^.*\) /, "", rest)
            split(rest, field, " ")
            used = field[12] + field[13]   # user + system time
            if (!second) { before[$1] = used; next }
            names[$1] = name
            count[name]++
            if ($1 in before && used > before[$1]) usage[name] += used - before[$1]
        }
        /^\/proc\// { split($1, path, "/"); if (path[3] in names) ram[names[path[3]]] += $2 }
        $1 == "MemTotal:" { size = $2 }
        $1 == "MemAvailable:" { free = $2 }
        END {
            printf "CPU %.0f%% busy, RAM %.1f of %.1f GB used\n", 100 * (1 - idle / ticks), (size - free) / 1048576, size / 1048576
            for (name in count) printf "%s\t%.2f\t%d\t%d\n", name, 100 * usage[name] / ticks, ram[name] / 1024, count[name]
        }' | { IFS= read -r header; print -r -- $header; _usage_table 'CPU %' 'RAM MB' }
}

gpu() {
    local top=12 mem=0
    _usage_args gpu "$@" || return
    if ! command -v nvidia-smi >/dev/null 2>&1; then
        print -u2 'gpu: needs nvidia-smi (comes with the NVIDIA driver). For AMD or Intel, try nvtop.'
        return 1
    fi
    nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu --format=csv,noheader,nounits |
        LC_ALL=C awk -F ', ' '{ printf "%s: %s%% busy, VRAM %.1f of %.1f GB used, %s°C\n", $1, $2, $3 / 1024, $4 / 1024, $5 }'
    nvidia-smi pmon -c 1 -s um | LC_ALL=C awk '
        # Which columns there are depends on the driver version, so go by the header.
        $1 == "#" { if ($2 == "gpu") for (i = 2; i <= NF; i++) col[$i] = i - 1; next }
        !("pid" in col) { print > "/dev/stderr"; next }
        $col["pid"] == "-" { next }
        {
            pid = $col["pid"]
            name = $col["command"]
            for (i = col["command"] + 1; i <= NF; i++) name = name " " $i
            names[pid] = name
            # Like Task Manager, count the busiest part of the card (compute/3D, video...)
            n = split("sm enc dec jpg ofa", part, " ")
            for (i = 1; i <= n; i++) if (part[i] in col && $col[part[i]] + 0 > busy[pid]) busy[pid] = $col[part[i]] + 0
            vram[pid] += $col["fb"]
        }
        END {
            for (pid in names) { name = names[pid]; count[name]++; usage[name] += busy[pid]; total[name] += vram[pid] }
            for (name in count) printf "%s\t%.2f\t%d\t%d\n", name, usage[name], total[name], count[name]
        }' | _usage_table 'GPU %' 'VRAM MB'
}

# ---- keys: the shortcuts we've set up, read live from each app's config --
#   keys            all of them, system-wide ones last (nearest the prompt)
#   keys ctrl+t     only rows containing that text (key, app or description)
keys() {
    command -v python3 >/dev/null 2>&1 || { print -u2 'keys: needs python3'; return 1 }
    # fzf's keys come from its own script rather than ~/.zshrc, so ask zsh for them.
    python3 - "$*" "$(bindkey -M emacs | command grep '" fzf-')" <<'PY'
import glob, json, os, re, subprocess, sys

home = os.path.expanduser("~")
conf = os.environ.get("XDG_CONFIG_HOME") or home + "/.config"
rows = []

def add(app, keys, does):
    rows.append((app, keys, does.strip()))

def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""   # app not set up on this machine

def load(path):
    try:
        return json.loads(read(path) or "{}")
    except ValueError as error:
        print("keys: can't read %s: %s" % (path, error), file=sys.stderr)
        return {}

def words(name):    # SplitHorizontal, next-file, open_in_explorer -> separate words
    return re.sub(r"[_-]", " ", re.sub(r"([a-z])([A-Z])", r"\1 \2", name)).lower()

def nice(keys):     # ctrl+shift+d -> Ctrl+Shift+D
    return re.sub(r"(^|[+ ])(\w+)", lambda m: m[1] + (m[2] if re.search("[a-z][A-Z]", m[2]) else m[2].capitalize()), keys)

# mpv
for line in read(conf + "/mpv/input.conf").splitlines():
    m = re.match(r"\s*([^#\s]\S*)\s+(.+)", line)
    if m:
        add("mpv", m[1], m[2])
for path in sorted(glob.glob(conf + "/mpv/scripts/*.lua")):
    for key, name in re.findall(r'(?m)^\s*mp\.add_(?:forced_)?key_binding\("([^"]+)",\s*"([^"]+)"', read(path)):
        add("mpv", key, words(name))

# opencode
for name, keys in load(conf + "/opencode/cli.json").get("keybinds", {}).items():
    add("opencode", nice(str(keys).replace(",", ", ")), name.replace(".", " "))

# Claude Code (null means a default was switched off)
claude = os.environ.get("CLAUDE_CONFIG_DIR") or home + "/.claude"
for group in load(claude + "/keybindings.json").get("bindings", []):
    for keys, does in group["bindings"].items():
        if does:
            add("Claude Code", nice(keys), re.sub("^command:", "/", does).replace(":", " "))

# zsh prompt: the bindkey lines in ~/.zshrc; a later one for the same key wins
special = {"[A": "Up", "[B": "Down", "[H": "Home", "[1~": "Home", "[F": "End", "[4~": "End", "[3~": "Delete",
           "[1;5D": "Ctrl+Left", "[1;5C": "Ctrl+Right", "[3;5~": "Ctrl+Delete"}
def sequence(seq):
    if seq == "^H":
        return "Ctrl+Backspace"
    if seq.startswith("^["):
        return special.get(seq[2:]) or "Alt+" + seq[2:].upper()
    return re.sub(r"\^(.)", r" Ctrl+\1", seq).strip()

prompt = {}
for keymap, seq, widget in re.findall(r"(?m)^(?:[^#\n]*&&)?\s*bindkey\s+(?:-M\s+(\S+)\s+)?'([^']+)'\s+(\S+)",
                                      read(home + "/.zshrc") + "\n" + read(home + "/.zshrc.local")):
    does = words(re.sub(r"^(clip-|shift-select::)", "", widget))
    if widget.startswith("clip-"):
        does += ", to the clipboard"
    if keymap == "shift-select":
        does += " (with text selected)"
    prompt[keymap == "shift-select", sequence(seq)] = does
for seq, widget in re.findall(r'"([^"]+)" (fzf-\S+)', sys.argv[2]):
    if seq != "^I":
        prompt[False, sequence(seq)] = words(widget.replace("-widget", ""))
for (_, keys), does in prompt.items():
    add("zsh prompt", keys, does)

# WezTerm: config.keys. Bindings that run a function are described by the comment above them.
block = re.search(r"(?ms)^config\.keys = \{\n(.*?)^\}", read(conf + "/wezterm/wezterm.lua"))
block = re.sub(r"(?m)^\s*--\s*\{.*\n", "", block[1]) if block else ""
for comment, key, mods, action, arg in re.findall(
        r'(?:--\s*([^\n]*)\n\s*)?\{\s*key = "([^"]+)",\s*mods = "([^"]+)",\s*'
        r'action = wezterm\.action(?:\.(\w+)|_callback)(?:\(\s*\{?\s*"(\w+)")?', block):
    does = words(action + " " + arg) if action else re.sub(r"^[^:]*:\s*", "", comment)
    add("WezTerm", nice(mods.replace("|", "+") + "+" + key), does.replace("send string", "passed on to the shell"))

# GNOME: custom shortcuts, plus built-in ones changed from their default
try:
    dump = subprocess.run(["dconf", "dump", "/org/gnome/"], stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL, universal_newlines=True).stdout
except OSError:
    dump = ""
def accelerator(text):   # <Super><Shift>e -> Super+Shift+E
    text = re.sub(r"<(\w+)>", r"\1+", text).replace("Primary+", "Ctrl+").replace("Control+", "Ctrl+")
    return re.sub(r"(^|\+)(\w)$", lambda m: m[1] + m[2].upper(), text)
for section in re.split(r"(?m)^\[", dump):
    path, _, body = section.partition("]")
    if not re.search("keybindings|media-keys", path):
        continue
    items = dict(line.split("=", 1) for line in body.splitlines() if "=" in line)
    if "binding" in items:
        if items["binding"][1:-1]:
            add("GNOME", accelerator(items["binding"][1:-1]),
                "%s: runs %s" % (items.get("name", "''")[1:-1], items.get("command", "''")[1:-1]))
        continue
    for name, value in items.items():
        for text in re.findall(r"'([^']+)'", value):
            if text != "disabled" and not text.startswith("/"):
                add("GNOME", accelerator(text), words(name))

want = sys.argv[1].lower()
rows = [row for row in rows if want in " ".join(row).lower()]
for app in dict.fromkeys(row[0] for row in rows):
    mine = [row for row in rows if row[0] == app]
    width = max(len(row[1]) for row in mine)
    print("\n  %s" % app)
    for _, keys, does in mine:
        print("%s  %s" % (keys.ljust(width), does))
if not want:
    print("\nnvim lists its own: press Space s k inside it.")
PY
}

# alttab: turn GNOME's Alt+Tab switcher off so the keystroke reaches a remote
# session instead. RustDesk never sees Alt+Tab because mutter grabs it first,
# and a compositor grab can't be overridden by the client. Only the <Alt>
# bindings are stripped; the <Super> equivalents stay bound, so Super+Tab
# still switches windows locally while Alt+Tab is off.
#
#   alttab off | on | toggle | status   (no arg = toggle)
#
# The pre-off values are saved to $_ALTTAB_STATE and restored verbatim by
# `alttab on`, so a customised binding survives a round trip.
_ALTTAB_SCHEMA=org.gnome.desktop.wm.keybindings
_ALTTAB_KEYS=(
  switch-applications switch-applications-backward
  switch-group        switch-group-backward
  switch-panels       switch-panels-backward
)
_ALTTAB_STATE=${XDG_STATE_HOME:-$HOME/.local/state}/alttab-bindings

# Split a GVariant string array ("['<Super>Tab', '<Alt>Tab']" or "@as []") into
# its elements. Bindings never contain a quote, so scanning for quoted runs is
# enough — no need for a real GVariant parser.
_alttab_items() {
  local rest="$1"
  reply=()
  while [[ $rest == *\'*\'* ]]; do
    rest=${rest#*\'}
    reply+=("${rest%%\'*}")
    rest=${rest#*\'}
  done
}

alttab() {
  local -a reply kept
  local k v item file="$_ALTTAB_STATE"

  if ! gsettings list-keys "$_ALTTAB_SCHEMA" &> /dev/null; then
    echo "alttab: $_ALTTAB_SCHEMA not available (GNOME only)" >&2
    return 1
  fi

  case "${1:-toggle}" in
    off|disable)
      mkdir -p "${file:h}" || return 1
      : > "$file" || return 1
      for k in $_ALTTAB_KEYS; do
        v=$(gsettings get "$_ALTTAB_SCHEMA" "$k")
        printf '%s\t%s\n' "$k" "$v" >> "$file"
        _alttab_items "$v"
        kept=()
        for item in $reply; do
          [[ $item == *'<Alt>'* ]] || kept+=("$item")
        done
        # An empty zsh array must still print as [] — "${(qq)kept}" on an
        # empty array yields [''], which is a bogus empty keybinding.
        if (( ${#kept} )); then
          gsettings set "$_ALTTAB_SCHEMA" "$k" "[${(j:, :)${(qq)kept}}]"
        else
          gsettings set "$_ALTTAB_SCHEMA" "$k" "[]"
        fi
      done
      echo "Alt+Tab disabled (Super+Tab still switches locally)"
      ;;

    on|enable)
      if [[ ! -s $file ]]; then
        echo "alttab: no saved bindings at $file; restoring GNOME defaults" >&2
        for k in $_ALTTAB_KEYS; do
          gsettings reset "$_ALTTAB_SCHEMA" "$k"
        done
      else
        while IFS=$'\t' read -r k v; do
          [[ -n $k && -n $v ]] && gsettings set "$_ALTTAB_SCHEMA" "$k" "$v"
        done < "$file"
      fi
      echo "Alt+Tab enabled"
      ;;

    toggle)
      if alttab status &> /dev/null; then alttab off; else alttab on; fi
      ;;

    status)
      # Exit 0 = currently enabled, so `toggle` can branch on it.
      for k in $_ALTTAB_KEYS; do
        if [[ $(gsettings get "$_ALTTAB_SCHEMA" "$k") == *'<Alt>'* ]]; then
          echo "Alt+Tab: enabled"
          return 0
        fi
      done
      echo "Alt+Tab: disabled"
      return 1
      ;;

    *)
      echo "usage: alttab [off|on|toggle|status]" >&2
      return 2
      ;;
  esac
}

# Local overrides (optional, machine-specific)
[[ -r ~/.zshrc.local ]] && source ~/.zshrc.local
