#!/bin/sh
# statusline: Claude Code's status line — which computer this session is
# running on, the model and effort, and the directory it's working in:
#
#   DESKTOP-1 Opus high ~/project
#
#   DESKTOP-1   the machine name, when SHOW_HOSTNAME is truthy (1/true/yes/on),
#               the same variable the zsh prompt and opencode read
#   Opus        the model's display name
#   high        the effort level (Claude Code only sends it for models with one)
#   ~/project   the session's working directory
#
# SHOW_HOSTNAME comes from the environment Claude Code started with, so after
# `set-env SHOW_HOSTNAME 1` (zsh or pwsh) restart Claude Code.

input=$(cat)

# One string field of the JSON on stdin, by key. sed rather than jq, which
# isn't on every machine: take the quoted value, then drop each JSON escape's
# backslash (\\ -> \, \" -> "), which is all a path needs.
json_str() {
    tr -d '\n' |
        sed -n -E 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p' |
        sed 's/\\\(.\)/\1/g'
}

truthy() {
    case "$(printf %s "$1" | tr '[:upper:]' '[:lower:]')" in
        1|true|yes|on) return 0 ;;
    esac
    return 1
}

dir=$(printf '%s' "$input" | json_str current_dir)
[ -n "$dir" ] || dir=$(printf '%s' "$input" | json_str cwd)
[ -n "$dir" ] || dir=$PWD
model=$(printf '%s' "$input" | json_str display_name)
# "effort": {"level": "high"} — read level from inside that object only.
effort=$(printf '%s' "$input" | tr -d '\n' |
    sed -n -E 's/.*"effort"[[:space:]]*:[[:space:]]*\{([^}]*)\}.*/\1/p' | json_str level)

# Home as ~. On Windows the JSON has C:\Users\me\... (USERPROFILE), while Git
# Bash's HOME is /c/Users/me, so try both.
for home in "${USERPROFILE:-}" "${HOME:-}"; do
    [ -n "$home" ] && [ "$home" != / ] || continue
    case "$dir" in
        "$home") dir='~'; break ;;
        "$home"/* | "$home"\\*) dir="~${dir#"$home"}"; break ;;
    esac
done

if truthy "${SHOW_HOSTNAME:-}"; then
    host=$(uname -n)
    printf '\033[33m%s\033[0m ' "${host%%.*}"
fi
[ -n "$model" ] && printf '\033[35m%s\033[0m ' "$model"
[ -n "$effort" ] && printf '\033[1m%s\033[0m ' "$effort"
printf '\033[36m%s\033[0m\n' "$dir"
