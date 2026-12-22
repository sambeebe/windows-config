// copy-session-id: copy the current session's ID to the system clipboard, for
// `claude --resume <id>` and the like.
//
//   alt+i   via ~/.claude/keybindings.json ("alt+i": "command:copy-session-id")
//
// Also works typed, as /copy-session-id. Copying goes through $.ui.copy, as in
// the cut-prompt mod, so it reaches the local clipboard over SSH too. A toast
// says what was copied, or why it wasn't. opencode has the same key
// ("session.copy.id" in opencode/cli.json).

import type { Register } from 'claude-code'

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    // immediate: the key works while Claude is mid-turn.
    await $.command.register({
      name: 'copy-session-id',
      description: "Copy this session's ID to the system clipboard",
      immediate: true,
    })
    return next(e)
  })

  on('command.run', { command: 'copy-session-id' }, async $ => {
    const id = await $.session.id()
    const copied = await $.ui.copy({ text: id })
    $.ui.toast(copied.isCopied ? `Copied session ID ${id}` : `Copy failed (${copied.reason}); session ID is ${id}`)
    return {}
  })
}
