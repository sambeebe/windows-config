import { expect, test } from 'claude-code/testing'

const PANE = {
  plugin: 'yank',
  component: 'Pane',
  requestId: 'yank',
  props: {
    title: 'Yank',
    isFocused: true,
    bodyColumns: 80,
    placement: 'dock',
    scroll: { offset: 0, bodyRows: 30 },
    view: {},
  },
} as const

const FENCE = '```'

// Oldest first, as the transcript keeps them.
const MESSAGES = [
  { role: 'user', text: 'first question', toolUses: [] },
  {
    role: 'assistant',
    text: `Old reply with \`C:\\old\\path.txt\` and:\n\n${FENCE}json\n{ "a": 1 }\n${FENCE}`,
    toolUses: [],
  },
  { role: 'user', text: 'second question', toolUses: [] },
  { role: 'assistant', text: 'Let me look.', toolUses: [] },
  // A tool result row is not a prompt: the reply goes on.
  { role: 'user', text: '', toolUses: [], toolResults: [] },
  {
    role: 'assistant',
    text: [
      'Run this:',
      '',
      `${FENCE}powershell`,
      'Get-Date',
      FENCE,
      '',
      '- nested in a list:',
      `  ${FENCE}sh`,
      '  echo hi',
      '  echo there',
      `  ${FENCE}`,
      '',
      'Edit `claude/settings.json` and `C:\\old\\path.txt` again.',
    ].join('\n'),
    toolUses: [],
  },
]

async function setup($: any, on: any) {
  const copied: string[] = []
  const closed: string[] = []
  on('command.register', () => ({ value: { command: 'yank' } }))
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('ui.close', (_: unknown, e: { id: string }) => {
    closed.push(e.id)
    return { value: undefined }
  })
  on('ui.toast', () => ({ value: undefined }))
  // Stands for the engine landing the ring.
  on('ui.focus', () => ({}))
  on('ui.copy', (_: unknown, e: { text: string }) => {
    copied.push(e.text)
    return { value: { isCopied: true } }
  })
  on('session.messages', () => ({ value: MESSAGES }))
  on('session.start', (_: unknown, e: { cwd: string }) => ({ cwd: e.cwd }))
  await $.session.start({ cwd: '/', surface: 'terminal', isInteractive: true })
  await $.command.run({ command: 'yank' })
  return { copied, closed }
}

test('lists blocks and inline code, newest reply first, deduped', async ($, on) => {
  await setup($, on)
  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })

  // 3 blocks + 2 distinct inline spans in the newest reply's group, 1 block in the old one;
  // the old path repeats and is listed once.
  expect((await ui.find({ type: 'Text', text: /\d+\/5$|^ ?5\/5/ }))).toBeDefined()
  const first = await ui.find({ key: 'r:0' })
  expect(first?.text).toMatch(/powershell\s+Get-Date/)
  // The block nested in a list item lost its indentation.
  const nested = await ui.find({ key: 'r:1' })
  expect(nested?.text).toMatch(/sh\s+echo hi/)
  expect(await ui.find({ type: 'Text', text: /json/ })).toBeDefined()
  await ui.unmount()
})

test('typing filters fuzzily and enter copies the top match', async ($, on) => {
  const { copied, closed } = await setup($, on)
  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })

  await ui.input({ key: 'query', text: 'stngs', kind: 'change' })
  expect(await ui.find({ type: 'Text', text: /1\/5/ })).toBeDefined()
  await ui.input({ key: 'query', text: 'stngs' })

  expect(copied).toEqual(['claude/settings.json'])
  expect(closed).toEqual(['yank'])
  await ui.unmount()
})

test('moving the focus changes the preview, never the results', async ($, on) => {
  await setup($, on)
  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })
  const rows = async () =>
    Promise.all(['r:0', 'r:1', 'r:2', 'r:3'].map(async key => (await ui.find({ key }))?.text))
  // What the person's arrow key raises.
  const arrowTo = (element: string) =>
    $.ui.focus({ component: 'Pane', requestId: 'yank', element, origin: { kind: 'person' } })

  const before = await rows()
  expect(await ui.find({ type: 'Text', text: /Preview · powershell · 1 line/ })).toBeDefined()

  await arrowTo('r:1')

  expect(await rows()).toEqual(before)
  expect(await ui.find({ type: 'Text', text: /Preview · sh · 2 lines/ })).toBeDefined()

  // Back on the prompt, the preview shows the top match again.
  await arrowTo('query')
  expect(await ui.find({ type: 'Text', text: /Preview · powershell/ })).toBeDefined()
  await ui.unmount()
})

test('pressing a result copies that block, indentation stripped', async ($, on) => {
  const { copied } = await setup($, on)
  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })

  await ui.press({ key: 'r:1' })

  expect(copied).toEqual(['echo hi\necho there'])
  await ui.unmount()
})
