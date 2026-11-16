// yank: a Telescope-style picker over everything copyable in Claude's replies:
// fenced code blocks and inline `code` spans, newest reply first.
//
//   /yank (alt+c via ~/.claude/keybindings.json)   open the picker
//   type                                            fuzzy filter; space-separated terms all match
//   up / down                                       move between the prompt and the results
//   enter                                           copy the highlighted result and close
//   esc                                             close
//
// The preview follows the highlighted result. Copying goes through $.ui.copy,
// which writes the clipboard the way /copy does (OSC 52 plus the native tool).

import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register, RenderSurface } from 'claude-code'

import type { Item } from '../types'

const PANE = 'yank'
const MAX_ITEMS = 500

// Change the tag when Item's fields change: it declines what an earlier
// version stored, which outlives a reload.
const items = atom({ plugin: 'yank', key: 'items' } as const, [], { shape: 'items-1' })
const query = atom({ plugin: 'yank', key: 'query' } as const, '')
const selected = atom({ plugin: 'yank', key: 'selected' } as const, null)

// ---- extraction -------------------------------------------------------

type Found = { kind: Item['kind']; lang: string; text: string }

const FENCE_OPEN = /^([ \t]*)(`{3,}|~{3,})[ \t]*([^\s`]*)/
const FENCE_CLOSE = /^[ \t]*(`{3,}|~{3,})[ \t]*$/
// A single-backtick span on one line, not part of a longer backtick run.
const INLINE = /(^|[^`])`([^`\n]+)`(?!`)/g

// Fences may be indented (inside list items); their indentation is stripped
// from the code so a copied block pastes flush left.
function extract(text: string): Found[] {
  const found: Found[] = []
  let open: { indent: string; fence: string; lang: string; lines: string[] } | undefined
  for (const line of text.split('\n')) {
    if (open) {
      const close = line.match(FENCE_CLOSE)?.[1]
      if (close && close[0] === open.fence[0] && close.length >= open.fence.length) {
        const indent = open.indent
        const code = open.lines
          .map(l => (indent && l.startsWith(indent) ? l.slice(indent.length) : l))
          .join('\n')
          .replace(/\s+$/, '')
        if (code) found.push({ kind: 'block', lang: open.lang, text: code })
        open = undefined
      } else {
        open.lines.push(line)
      }
      continue
    }
    const fence = line.match(FENCE_OPEN)
    if (fence) {
      open = { indent: fence[1] ?? '', fence: fence[2] ?? '```', lang: fence[3] ?? '', lines: [] }
      continue
    }
    for (const span of line.matchAll(INLINE)) {
      const code = (span[2] ?? '').trim()
      if (code) found.push({ kind: 'inline', lang: '', text: code })
    }
  }
  return found
}

// A reply is every assistant message after one of the person's prompts, so a
// turn split across tool calls counts once. A user row that only carries tool
// results is not a prompt.
async function collect($: EngineInterface): Promise<Item[]> {
  const messages = await $.session.messages()
  let reply: string[] = []
  const replies: string[][] = [reply]
  for (const m of messages) {
    const isPrompt = m.role === 'user' && m.text.trim() !== '' && !m.toolResults?.length
    if (isPrompt) replies.push((reply = []))
    else if (m.role === 'assistant' && m.text) reply.push(m.text)
  }

  const out: Item[] = []
  const seen = new Set<string>()
  for (let r = replies.length - 1, age = 0; r >= 0 && out.length < MAX_ITEMS; r--) {
    const group = replies[r]
    if (!group?.length) continue
    for (const f of extract(group.join('\n'))) {
      if (seen.has(f.text)) continue
      seen.add(f.text)
      out.push({ id: String(out.length), ...f, reply: age })
      if (out.length >= MAX_ITEMS) break
    }
    age++
  }
  return out
}

// ---- fuzzy matching ---------------------------------------------------

const BOUNDARY = /[\s/\\._\-:@=]/

// Subsequence match, case-insensitive: consecutive letters and letters at a
// word start score more, an exact substring most. null when it doesn't match.
function score(hay: string, term: string): number | null {
  const h = hay.toLowerCase()
  const t = term.toLowerCase()
  const at = h.indexOf(t)
  if (at >= 0) return 100 + t.length * 10 - at * 0.1 - h.length * 0.01
  let from = 0
  let prev = -2
  let total = 0
  for (const ch of t) {
    const i = h.indexOf(ch, from)
    if (i < 0) return null
    total += 1
    if (i === prev + 1) total += 5
    if (i === 0 || BOUNDARY.test(h[i - 1] ?? '')) total += 3
    prev = i
    from = i + 1
  }
  return total - from * 0.05 - h.length * 0.01
}

function filter(all: readonly Item[], q: string): Item[] {
  const terms = q.trim().split(/\s+/).filter(Boolean)
  if (terms.length === 0) return [...all]
  const scored: [number, Item][] = []
  for (const it of all) {
    const hay = `${it.lang} ${it.text}`
    let total = 0
    let ok = true
    for (const term of terms) {
      const s = score(hay, term)
      if (s === null) {
        ok = false
        break
      }
      total += s
    }
    if (ok) scored.push([total, it])
  }
  return scored.sort((a, b) => b[0] - a[0]).map(([, it]) => it)
}

// ---- drawing helpers --------------------------------------------------

function firstLine(text: string, width: number): string {
  const line = (text.split('\n')[0] ?? '').replace(/\t/g, '  ')
  return line.length > width ? line.slice(0, Math.max(1, width - 1)) + '…' : line
}

function tag(it: Item): string {
  return it.kind === 'inline' ? 'inline' : it.lang || 'code'
}

function clamp(n: number, lo: number, hi: number) {
  return Math.max(lo, Math.min(hi, n))
}

async function copyItem($: EngineInterface, it: Item, surface: RenderSurface) {
  const result = await $.ui.copy({ text: it.text, surface })
  if (result.isCopied) $.ui.toast(`Copied ${tag(it)}: ${firstLine(it.text, 50)}`)
  else $.ui.toast(`Copy failed: ${result.reason}`)
  await $.ui.close({ id: PANE })
}

// ---- hooks ------------------------------------------------------------

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    await $.command.register({
      name: 'yank',
      description: "Fuzzy-pick a code block or inline code from Claude's replies and copy it",
      immediate: true,
    })
    return next(e)
  })

  on('command.run', { command: 'yank' }, async $ => {
    const list = await collect($)
    await update($, items, () => list)
    await update($, query, () => '')
    await update($, selected, () => null)
    await $.ui.open({ id: PANE, title: 'Yank', focus: true, closeOnEscape: true, rows: 22, columns: 90 })
    return {}
  })

  // The preview follows the result the arrows land on. The ring moves first
  // and only then does the preview redraw, so a redraw never races the move.
  // If tracking fails, the focus still moves (next(e) replays, never runs twice).
  on('ui.focus', { requestId: PANE }, async ($, e, next) => {
    const moved = await next(e)
    const el = e.element
    if (el?.startsWith('r:')) await update($, selected, () => el.slice(2))
    else if (el === 'query') await update($, selected, () => null)
    return moved
  }).catch(($, e, next) => next(e))

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const { Box, Text, Input, Button, Code } = $.ui.resolve(e)
    const all = await read($, items)
    const q = await read($, query)
    const sel = await read($, selected)
    const matches = filter(all, q)
    const current = matches.find(m => m.id === sel) ?? matches[0]

    const cols = e.props.bodyColumns
    const rows = e.props.scroll.bodyRows
    // Side by side when there's room for both, else results over preview.
    const wide = cols >= 100
    // Rows left after the prompt box (3), the footer (1) and two framed boxes' chrome.
    const room = Math.max(6, rows - 4 - (wide ? 3 : 6))
    const nResults = wide ? clamp(room, 3, 30) : clamp(Math.floor(room * 0.45), 3, 12)
    const nPreview = wide ? clamp(room, 3, 60) : clamp(room - nResults, 3, 40)
    // The results depend on the query alone, never on which one has the focus:
    // a list that changed under the arrows would lose the focus ring. Type to
    // narrow past the top ones, as in Telescope.
    const window = matches.slice(0, nResults)
    // The tag column fits the longest tag in view, so `powershell` isn't cut.
    const tagWidth = clamp(Math.max(0, ...window.map(it => tag(it).length)), 4, 10)
    const resultWidth = (wide ? Math.floor(cols * 0.45) : cols) - 4 - 3 - tagWidth

    const onInput = async (value: string) => {
      await update($, query, () => value)
      await update($, selected, () => null)
    }
    const onSubmit = async (value: string) => {
      const found = filter(all, value)
      const pick = found.find(m => m.id === sel) ?? found[0]
      if (pick) await copyItem($, pick, e.surface)
    }

    const prompt = (
      <Box borderStyle="round" borderColor="permission" paddingX={1} flexDirection="row">
        <Input
          key="query"
          label="> "
          placeholder="fuzzy filter"
          value={q}
          autoFocus
          submitLabel="copy"
          onInput={onInput}
          onSubmit={onSubmit}
        />
        <Text dimColor>
          {' '}
          {matches.length}/{all.length}
        </Text>
      </Box>
    )

    if (all.length === 0) {
      return (
        <Box flexDirection="column">
          {prompt}
          <Text dimColor>No code blocks or inline code in this session yet.</Text>
        </Box>
      )
    }

    const results = (
      <Box
        borderStyle="round"
        borderDimColor
        flexDirection="column"
        paddingX={1}
        width={wide ? '45%' : undefined}
      >
        <Text bold dimColor>
          Results
        </Text>
        {window.length === 0 && <Text dimColor>No matches.</Text>}
        {/* The focus ring's own highlight marks the selection: nothing here
            depends on it, so moving never redraws a row. */}
        {window.map(it => (
          <Button key={`r:${it.id}`} plain onPress={() => copyItem($, it, e.surface)}>
            <Text color={it.kind === 'inline' ? 'permission' : 'suggestion'}>
              {tag(it).slice(0, tagWidth).padEnd(tagWidth)}
            </Text>{' '}
            <Text>{firstLine(it.text, resultWidth)}</Text>
          </Button>
        ))}
        {matches.length > window.length && (
          <Text dimColor>{`… ${matches.length - window.length} more, type to narrow`}</Text>
        )}
      </Box>
    )

    const lines = current ? current.text.split('\n') : []
    const shown = lines.slice(0, nPreview).join('\n')
    const preview = (
      <Box borderStyle="round" borderDimColor flexDirection="column" paddingX={1} flexGrow={1}>
        <Text bold dimColor>
          Preview{current ? ` · ${tag(current)} · ${lines.length} line${lines.length === 1 ? '' : 's'}` : ''}
          {current && current.reply > 0 ? ` · ${current.reply} repl${current.reply === 1 ? 'y' : 'ies'} back` : ''}
        </Text>
        {current &&
          (current.kind === 'block' ? (
            <Code source={shown} language={current.lang || undefined} startLine={1} wrap="truncate-end" />
          ) : (
            <Text color="permission">{current.text}</Text>
          ))}
        {lines.length > nPreview && <Text dimColor>{`… ${lines.length - nPreview} more lines`}</Text>}
      </Box>
    )

    return (
      <Box flexDirection="column">
        {prompt}
        <Box flexDirection={wide ? 'row' : 'column'}>
          {results}
          {preview}
        </Box>
        <Text dimColor>{'↑↓ move · enter copy · esc close'}</Text>
      </Box>
    )
  })
}
