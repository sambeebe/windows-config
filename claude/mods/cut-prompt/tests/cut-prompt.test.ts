import { expect, test } from 'claude-code/testing'

type Copy = { isCopied: true } | { isCopied: false; reason: 'no-surface' | 'no-clipboard' | 'refused' }

// Stands for the engine beneath the mod: a prompt box holding `draft`, a
// clipboard answering `copy`, and a record of what reached each.
async function setup($: any, on: any, draft: string, copy: Copy = { isCopied: true }) {
  const box = { text: draft }
  const copied: string[] = []
  const fills: { text: string; mode: string }[] = []
  const toasts: string[] = []
  on('command.register', (_: unknown, e: { name: string }) => ({ value: { command: e.name } }))
  on('prompt.read', () => ({ value: { text: box.text, cursor: box.text.length } }))
  on('ui.copy', (_: unknown, e: { text: string }) => {
    if (copy.isCopied) copied.push(e.text)
    return { value: copy }
  })
  on('prompt.fill', (_: unknown, e: { text: string; mode: string }) => {
    fills.push({ text: e.text, mode: e.mode })
    box.text = e.text
    return { isFilled: true, text: box.text, cursor: box.text.length }
  })
  on('ui.toast', (_: unknown, e: { text: string }) => {
    toasts.push(e.text)
    return { value: undefined }
  })
  on('session.start', (_: unknown, e: { cwd: string }) => ({ cwd: e.cwd }))
  await $.session.start({ cwd: '/', surface: 'terminal', isInteractive: true })
  await $.command.run({ command: 'cut-prompt' })
  return { box, copied, fills, toasts }
}

test('copies the whole draft, then empties the box', async ($, on) => {
  const draft = 'refactor the parser\n\nkeep the public API'
  const r = await setup($, on, draft)
  expect(r.copied).toEqual([draft])
  expect(r.fills).toEqual([{ text: '', mode: 'replace' }])
  expect(r.box.text).toBe('')
  expect(r.toasts).toEqual([])
})

test('a failed copy leaves the draft alone', async ($, on) => {
  const r = await setup($, on, 'keep me', { isCopied: false, reason: 'no-clipboard' })
  expect(r.fills).toEqual([])
  expect(r.box.text).toBe('keep me')
  expect(r.toasts).toEqual(['Copy failed (no-clipboard); prompt left as it was'])
})

test('an empty or blank box copies nothing', async ($, on) => {
  const r = await setup($, on, '  \n ')
  expect(r.copied).toEqual([])
  expect(r.fills).toEqual([])
  expect(r.toasts).toEqual([])
})
