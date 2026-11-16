// cut-prompt: cut what's typed in the prompt to the system clipboard. The
// prompt empties and the text is ready to paste into any app.
//
//   alt+x   also "Cut prompt to clipboard" in the command palette
//
// The key can be overridden via plugin options in tui.json:
//   "plugin": [["./tui-plugins/cut-prompt.ts", { "key": "alt+x" }]]
// Set "key": false to leave it palette-only.
//
// No popup when it works; a toast appears only if the copy or the clear fails.
// The prompt is only emptied once the copy took, and by opencode's own
// prompt.clear (what input_clear runs), which also files a draft of 20+
// characters in prompt history, so up brings it back. Claude Code has the
// same key (claude/mods/cut-prompt).

import type { TuiPlugin, TuiPluginApi } from "@opencode-ai/plugin/tui"
import { writeClipboard } from "./clipboard.ts"

// opencode gives plugins no handle on the prompt, so read the textarea that
// has the focus.
function focusedText(api: TuiPluginApi): string | undefined {
  const focused = api.renderer.currentFocusedRenderable as { plainText?: unknown } | null | undefined
  return typeof focused?.plainText === "string" ? focused.plainText : undefined
}

async function cut(api: TuiPluginApi) {
  // A dialog hands the focus back to the prompt on a 1 ms timer, and the
  // palette closes itself just before running a command: wait that out.
  await new Promise((resolve) => setTimeout(resolve, 10))
  // Still open: the key was pressed in a dialog, whose own field has the focus.
  if (api.ui.dialog.open) return
  const text = focusedText(api)
  if (!text?.trim()) return
  try {
    await writeClipboard(text)
  } catch (err) {
    return api.ui.toast({ variant: "error", message: `Copy failed (${(err as Error).message}); prompt left as it was` })
  }
  try {
    api.keymap.dispatchCommand("prompt.clear")
  } catch {}
  // A question's answer field isn't the prompt (which is hidden meanwhile), so
  // prompt.clear doesn't reach it.
  if (focusedText(api)) api.ui.toast({ variant: "warning", message: "Copied to clipboard, but couldn't clear this field" })
}

const tui: TuiPlugin = async (api, options) => {
  const key = ((options ?? {}) as { key?: string | false }).key ?? "alt+x"
  api.keymap.registerLayer({
    commands: [
      {
        name: "cut_prompt",
        title: "Cut prompt to clipboard",
        category: "Prompt",
        namespace: "palette",
        run: () => {
          void cut(api)
        },
      },
    ],
    bindings: key ? [{ key, cmd: "cut_prompt" }] : [],
  })
}

export default { id: "cut-prompt", tui }
