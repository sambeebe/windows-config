/** @jsxImportSource @opentui/solid */
// session-name: the session's title at the right of the prompt bar, or
// "unnamed" while it still has opencode's placeholder ("New session - <date>").
// opencode swaps that for a generated title after the first reply, and renaming
// the session changes it too; the label follows either. Claude Code's status
// line shows the same (claude/statusline.sh).
//
// Listed before hostname.tsx in tui.json, so the machine name, when shown,
// stays at the far right.

import type { TuiPlugin } from "@opencode-ai/plugin/tui"

// opencode's placeholder titles, matched the way opencode itself checks them.
const PLACEHOLDER = /^(New session - |Child session - )\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/
const MAX = 40

const tui: TuiPlugin = async (api) => {
  // hostname.tsx sits right after this label only when SHOW_HOSTNAME is on.
  const gap = /^(1|true|yes|on)$/i.test(process.env.SHOW_HOSTNAME ?? "") ? 1 : 0
  api.slots.register({
    slots: {
      session_prompt_right: (_ctx, props) => {
        const title = () => {
          const t = api.state.session.get(props.session_id)?.title ?? ""
          if (!t || PLACEHOLDER.test(t)) return ""
          return t.length > MAX ? t.slice(0, MAX - 1) + "…" : t
        }
        return (
          <box paddingRight={gap}>
            <text fg={title() ? api.theme.current.text : api.theme.current.textMuted}>{title() || "unnamed"}</text>
          </box>
        )
      },
    },
  })
}

export default { id: "session-name", tui }
