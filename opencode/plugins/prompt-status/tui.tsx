/** @jsxImportSource @opentui/solid */
// prompt-status: labels in the prompt's footer status area.
//
//   session title   the session's title, or "unnamed" until opencode generates
//                   one after the first reply; follows renames. Sessions only.
//                   Claude Code's status line shows the same (claude/statusline.sh).
//   machine name    which computer this opencode runs on. Off unless
//                   SHOW_HOSTNAME is truthy (1/true/yes/on), the same variable
//                   the zsh prompt reads. Set it with `set-env SHOW_HOSTNAME 1`
//                   (zsh or pwsh) and restart opencode; it's read once at startup.
//
// One plugin rather than two (1.x had session-name and hostname) so the title
// always sits left of the machine name: opencode loads plugin folders
// alphabetically, which would have put the machine name first.
//
// opencode 2 plugin (folder with tui.tsx, found automatically under
// ~/.config/opencode/plugins).

import { Plugin } from "@opencode/plugin/tui"
import { hostname } from "node:os"

// opencode 1.x placeholder titles; 2.x leaves the title unset until it has one.
const PLACEHOLDER = /^(New session - |Child session - )\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/
const MAX = 40

export default Plugin.define({
  id: "prompt-status",
  setup(context) {
    const host = /^(1|true|yes|on)$/i.test(process.env.SHOW_HOSTNAME ?? "") ? hostname().split(".")[0] : ""
    const theme = context.theme

    const title = (sessionID: string) => {
      const t = context.data.session.get(sessionID)?.title ?? ""
      if (!t || PLACEHOLDER.test(t)) return ""
      return t.length > MAX ? t.slice(0, MAX - 1) + "…" : t
    }

    return context.ui.slot({
      append: "prompt.footer.status",
      render: (input) => (
        <box flexDirection="row" gap={1}>
          {input.sessionID ? (
            <text fg={title(input.sessionID) ? theme.text.base : theme.text.muted}>
              {title(input.sessionID) || "unnamed"}
            </text>
          ) : null}
          {host ? <text fg={theme.text.feedback.warning.base}>{host}</text> : null}
        </box>
      ),
    })
  },
})
