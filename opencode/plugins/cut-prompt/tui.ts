// cut-prompt: cut what's typed in the prompt to the system clipboard. The
// prompt empties and the text is ready to paste into any app.
//
//   alt+x   also "Cut prompt to clipboard" in the command palette
//
// Rebind in cli.json: "keybinds": { "cut-prompt.cut": "..." } ("none" leaves it
// palette-only).
//
// No popup when it works; a toast appears only if the copy or the clear fails.
// The prompt is only emptied once the copy took, and by opencode's own
// prompt.clear command. Claude Code has the same key (claude/mods/cut-prompt).
//
// opencode 2 plugin (folder with tui.ts, found automatically under
// ~/.config/opencode/plugins).

import { Plugin } from "@opencode/plugin/tui"
import { writeClipboard } from "../../lib/clipboard.ts"

type Context = Plugin.Context

// opencode gives plugins no handle on the prompt, so read the textarea that
// has the focus.
function focusedText(context: Context): string | undefined {
  const focused = (context.renderer as { currentFocusedRenderable?: { plainText?: unknown } | null })
    .currentFocusedRenderable
  return typeof focused?.plainText === "string" ? focused.plainText : undefined
}

async function cut(context: Context) {
  // The palette closes itself just before running a command, and the focus
  // goes back to the prompt a moment later: wait that out.
  await new Promise((resolve) => setTimeout(resolve, 10))
  const text = focusedText(context)
  if (!text?.trim()) return
  try {
    await writeClipboard(text)
  } catch (err) {
    return context.ui.toast.show({
      variant: "error",
      message: `Copy failed (${(err as Error).message}); prompt left as it was`,
    })
  }
  try {
    context.keymap.dispatch("prompt.clear")
  } catch {}
  // A question's answer field isn't the prompt, so prompt.clear doesn't reach it.
  if (focusedText(context))
    context.ui.toast.show({ variant: "warning", message: "Copied to clipboard, but couldn't clear this field" })
}

export default Plugin.define({
  id: "cut-prompt",
  setup(context) {
    context.keymap.layer(() => ({
      commands: [
        {
          id: "cut-prompt.cut",
          title: "Cut prompt to clipboard",
          group: "Prompt",
          bind: "alt+x",
          palette: true,
          run: () => cut(context),
        },
      ],
      bindings: ["cut-prompt.cut"],
    }))
  },
})
