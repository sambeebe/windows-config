// cut-prompt: cut what's typed in the prompt box to the system clipboard. The
// box empties and the text is ready to paste into any app, unlike ctrl+u /
// ctrl+k, which only kill into Claude Code's own ring for ctrl+y.
//
//   alt+x   via ~/.claude/keybindings.json ("alt+x": "command:cut-prompt")
//
// Copying goes through $.ui.copy, which writes the clipboard the way /copy
// does (OSC 52 plus the native tool), so it reaches the local clipboard over
// SSH too. The box is only cleared once the copy took. No popup when it
// works; a toast appears only if the copy or the clear fails. Typing /cut-prompt
// itself finds an empty box (the command was the draft), so it's for the key.
// opencode has the same key (opencode/tui-plugins/cut-prompt.ts).

import type { Register } from 'claude-code'

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    // immediate: the key works while Claude is mid-turn, when drafting the
    // next prompt is most likely.
    await $.command.register({
      name: 'cut-prompt',
      description: 'Cut the prompt draft to the system clipboard',
      immediate: true,
    })
    return next(e)
  })

  on('command.run', { command: 'cut-prompt' }, async $ => {
    const { text } = await $.prompt.read()
    if (!text.trim()) return {}
    const copied = await $.ui.copy({ text })
    if (!copied.isCopied) {
      $.ui.toast(`Copy failed (${copied.reason}); prompt left as it was`)
      return {}
    }
    const cleared = await $.prompt.fill({ text: '', mode: 'replace' })
    if (!cleared.isFilled)
      $.ui.toast(`Copied to clipboard, but couldn't clear the prompt${cleared.refusal ? ` (${cleared.refusal})` : ''}`)
    return {}
  })
}
