import { expect, test } from 'claude-code/testing'

type Copy = { isCopied: true } | { isCopied: false; reason: 'no-surface' | 'no-clipboard' | 'refused' }

const ID = '01234567-89ab-cdef-0123-456789abcdef'

// Stands for the engine beneath the mod: a session with a known ID, a
// clipboard answering `copy`, and a record of what reached each.
async function setup($: any, on: any, copy: Copy) {
  const copied: string[] = []
  const toasts: string[] = []
  on('command.register', (_: unknown, e: { name: string }) => ({ value: { command: e.name } }))
  on('session.id', () => ({ value: ID }))
  on('ui.copy', (_: unknown, e: { text: string }) => {
    if (copy.isCopied) copied.push(e.text)
    return { value: copy }
  })
  on('ui.toast', (_: unknown, e: { text: string }) => {
    toasts.push(e.text)
    return { value: undefined }
  })
  on('session.start', (_: unknown, e: { cwd: string }) => ({ cwd: e.cwd }))
  await $.session.start({ cwd: '/', surface: 'terminal', isInteractive: true })
  await $.command.run({ command: 'copy-session-id' })
  return { copied, toasts }
}

test('copies the session ID and says so', async ($, on) => {
  const r = await setup($, on, { isCopied: true })
  expect(r.copied).toEqual([ID])
  expect(r.toasts).toEqual([`Copied session ID ${ID}`])
})

test('a failed copy still shows the ID', async ($, on) => {
  const r = await setup($, on, { isCopied: false, reason: 'no-clipboard' })
  expect(r.copied).toEqual([])
  expect(r.toasts).toEqual([`Copy failed (no-clipboard); session ID is ${ID}`])
})
