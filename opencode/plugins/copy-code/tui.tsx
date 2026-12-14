/** @jsxImportSource @opentui/solid */
// copy-code: copy code from assistant replies, Telescope-style.
//
//   alt+c        picker over every fenced block AND inline `code` span in the
//                session, newest reply first (blocks before inline spans within
//                a reply): filter field on top, results on the left, a live
//                preview of the highlighted one on the right (long lines wrap).
//                Each result shows its language (or "inline") and whether it
//                is one line or a block of N lines. Every filter word
//                must appear somewhere in the snippet, not just its first line.
//                Enter (or a click) copies the whole item.
//
// Rebind in cli.json, e.g. "keybinds": { "copy-code.pick": "<leader>k" }.
//
// opencode 2 plugin (folder with tui.tsx, found automatically under
// ~/.config/opencode/plugins). The picker is a custom dialog because the
// built-in select dialog has no room for a preview.

import { Plugin } from "@opencode/plugin/tui"
import { createMemo, createSignal, For, Show } from "solid-js"
import { writeClipboard } from "../../lib/clipboard.ts"

type Context = Plugin.Context
type Item = { kind: "block" | "inline"; lang: string; code: string }
type Reply = { prompt: string; items: Item[] }

// The prefix may hold blockquote markers (`> `) as well as indentation.
const FENCE_OPEN = /^((?:[ \t]*>)*[ \t]*)(`{3,}|~{3,})(.*)$/
const FENCE_CLOSE = /^(?:[ \t]*>)*[ \t]*(`{3,}|~{3,})[ \t]*$/
const QUOTE = /^(?:[ \t]*>)+ ?/
// A single-backtick span on one line, not part of a longer backtick run.
const INLINE = /(^|[^`])`([^`\n]+)`(?!`)/g

// Fenced blocks and inline spans in reading order. Fences may be indented
// (inside list items) or quoted; that prefix is stripped so a copy pastes
// flush left. Follows CommonMark where it matters: a backtick fence's info
// string can't contain a backtick (so ```x``` in prose isn't a fence), and an
// unclosed fence runs to the end of the reply instead of being dropped.
function extract(text: string): Item[] {
  const items: Item[] = []
  let open: { prefix: string; fence: string; lang: string; lines: string[] } | undefined
  const finish = () => {
    if (!open) return
    const { prefix, lang } = open
    const quoted = prefix.includes(">")
    const code = open.lines
      .map((l) => (quoted ? l.replace(QUOTE, "") : prefix && l.startsWith(prefix) ? l.slice(prefix.length) : l))
      .join("\n")
      .replace(/\s+$/, "")
    if (code) items.push({ kind: "block", lang, code })
    open = undefined
  }
  for (const line of text.replace(/\r\n?/g, "\n").split("\n")) {
    if (open) {
      const close = line.match(FENCE_CLOSE)?.[1]
      if (close && close[0] === open.fence[0] && close.length >= open.fence.length) finish()
      else open.lines.push(line)
      continue
    }
    const fence = line.match(FENCE_OPEN)
    const info = fence?.[3] ?? ""
    if (fence && !(fence[2]?.startsWith("`") && info.includes("`"))) {
      open = { prefix: fence[1] ?? "", fence: fence[2] ?? "```", lang: info.trim().split(/\s+/)[0] ?? "", lines: [] }
      continue
    }
    for (const span of line.matchAll(INLINE)) {
      const code = (span[2] ?? "").trim()
      if (code) items.push({ kind: "inline", lang: "", code })
    }
  }
  finish()
  return items
}

function currentSession(context: Context) {
  const route = context.ui.router.current()
  return route.type === "session" ? route.sessionID : undefined
}

// The session's messages, fetched from the server if this TUI hasn't yet.
async function messages(context: Context, sessionID: string) {
  const cached = context.data.session.message.list(sessionID)
  if (cached.length) return cached
  await context.data.session.message.sync(sessionID)
  return context.data.session.message.list(sessionID)
}

// Every reply in the session that holds code, newest first. A reply is all
// assistant messages after a user message, so a turn split across tool calls
// counts as one.
async function replies(context: Context): Promise<Reply[] | string> {
  const sessionID = currentSession(context)
  if (!sessionID) return "Open a session first"

  const result: Reply[] = []
  let prompt = ""
  let texts: string[] = []
  const flush = () => {
    const items = extract(texts.join("\n"))
    if (items.length) result.push({ prompt, items })
    texts = []
  }
  for (const m of await messages(context, sessionID)) {
    if (m.type === "user") {
      flush()
      prompt = m.text.replace(/\s+/g, " ").trim()
    } else if (m.type === "assistant") {
      for (const part of m.content) if (part.type === "text") texts.push(part.text)
    }
  }
  flush()
  return result.length ? result.reverse() : "No code in this session"
}

function firstLine(code: string, width = 70) {
  const first = code.split("\n")[0] ?? ""
  return first.length > width ? first.slice(0, width - 1) + "…" : first
}

function tag(it: Item) {
  return it.kind === "inline" ? "inline" : it.lang || "code"
}

// The list shows only a snippet's first line, so each row also says whether
// it pastes as one line or as a block of several.
function size(it: Item) {
  const n = it.code.split("\n").length
  return n > 1 ? `${n} lines` : "1 line"
}

function label(it: Item) {
  return `${tag(it)} · ${size(it)}`
}

// Split a line into pieces no wider than `width`, breaking after a space when
// one falls in the back half of the piece, else mid-word.
function wrap(line: string, width: number) {
  const pieces: string[] = []
  let rest = line
  while (rest.length > width) {
    const space = rest.lastIndexOf(" ", width - 1)
    const cut = space >= width / 2 ? space + 1 : width
    pieces.push(rest.slice(0, cut))
    rest = rest.slice(cut)
  }
  pieces.push(rest)
  return pieces
}

async function copyItem(context: Context, it: Item) {
  try {
    await writeClipboard(it.code)
    context.ui.toast.show({ variant: "success", message: `Copied ${tag(it)}: ${firstLine(it.code, 50)}` })
  } catch (err) {
    context.ui.toast.show({ variant: "error", message: `Copy failed: ${(err as Error).message}` })
  }
}

async function pick(context: Context) {
  const all = await replies(context)
  if (typeof all === "string") return context.ui.toast.show({ variant: "warning", message: all })

  // Newest reply first, and within a reply its code blocks before its inline
  // spans, so a reply full of inline paths can't push the blocks out of view.
  // Each snippet appears once (its newest occurrence).
  const seen = new Set<string>()
  const items = all.flatMap((reply, age) =>
    [...reply.items.filter((it) => it.kind === "block"), ...reply.items.filter((it) => it.kind === "inline")]
      .filter((it) => !seen.has(it.code) && seen.add(it.code))
      .map((item) => ({ item, age })),
  )

  context.ui.dialog.show(() => <Picker context={context} entries={items} />)
  context.ui.dialog.set({ size: "xlarge" })
}

type Entry = { item: Item; age: number }

// Every space-separated word must appear somewhere in the snippet (or its
// language tag), not just its first line. Newest-first order is kept.
function filterEntries(entries: readonly Entry[], query: string) {
  const terms = query.toLowerCase().split(/\s+/).filter(Boolean)
  if (!terms.length) return [...entries]
  return entries.filter((entry) => {
    const hay = `${tag(entry.item)} ${entry.item.code}`.toLowerCase()
    return terms.every((term) => hay.includes(term))
  })
}

function clamp(n: number, lo: number, hi: number) {
  return Math.max(lo, Math.min(hi, n))
}

// The picker: filter field on top, results on the left, a preview of the
// highlighted result on the right. Up/down (or ctrl+p/ctrl+n, pageup/pagedown)
// move, Enter or a click copies, Esc closes (the dialog host handles Esc).
// Sized for the xlarge dialog (116 columns).
function Picker(props: { context: Context; entries: readonly Entry[] }) {
  const { context } = props
  const theme = context.theme
  const [query, setQuery] = createSignal("")
  const [selected, setSelected] = createSignal(0)
  const matches = createMemo(() => filterEntries(props.entries, query()))
  const current = () => matches()[clamp(selected(), 0, matches().length - 1)]

  const rows = clamp(((context.renderer as { height?: number }).height ?? 30) - 14, 5, 24)
  const TAG = 8
  const SIZE = 9 // "999 lines"
  const RESULT = 30
  const LIST = TAG + SIZE + RESULT + 4
  // What's left of the dialog's 112 inner columns, less the preview's border
  // and padding.
  const PREVIEW = 112 - LIST - 1 - 4
  // The window of results shown keeps the highlighted one in view.
  const start = () => clamp(selected() - Math.floor(rows / 2), 0, Math.max(0, matches().length - rows))
  const shown = () => matches().slice(start(), start() + rows)

  const move = (by: number) => {
    const n = matches().length
    if (n) setSelected((s) => clamp(s + by, 0, n - 1))
  }
  const submit = () => {
    const entry = current()
    if (!entry) return
    context.ui.dialog.clear()
    void copyItem(context, entry.item)
  }

  // Dialogs run in the "modal" input mode; this layer goes away with the dialog.
  context.keymap.layer(() => ({
    mode: "modal",
    priority: 10,
    commands: [
      { bind: "up", run: () => move(-1) },
      { bind: "ctrl+p", run: () => move(-1) },
      { bind: "down", run: () => move(1) },
      { bind: "ctrl+n", run: () => move(1) },
      { bind: "pageup", run: () => move(-rows) },
      { bind: "pagedown", run: () => move(rows) },
      { bind: "return", run: submit },
    ],
  }))

  // Long lines wrap; a continuation row has no line number. Whatever doesn't
  // fit in the pane is summed up on its last row.
  const previewLines = () => {
    const entry = current()
    if (!entry) return []
    const lines = entry.item.code.split("\n")
    const room = rows - 2
    const gutter = String(Math.min(lines.length, room)).length
    const blank = "".padStart(gutter)
    const wrapped = lines.map((line, i) =>
      wrap(line.replace(/\t/g, "  "), PREVIEW - gutter - 1).map((text, j) => ({
        number: j ? blank : String(i + 1).padStart(gutter),
        text,
      })),
    )
    if (wrapped.flat().length <= room) return wrapped.flat()

    // Too tall: whole lines while they fit, leaving a row for the summary.
    // A single line taller than the pane shows as much of itself as fits.
    const out: { number: string; text: string }[] = []
    let shown = 0
    while (shown < lines.length && out.length + wrapped[shown]!.length <= room - 1) out.push(...wrapped[shown++]!)
    if (!shown) {
      out.push(...wrapped[0]!.slice(0, room - 1))
      shown = 1
    }
    const more = lines.length - shown
    out.push({ number: blank, text: more ? `… ${more} more line${more === 1 ? "" : "s"}` : "…" })
    return out
  }
  const previewTitle = () => {
    const entry = current()
    if (!entry) return " Preview "
    const back = entry.age === 0 ? "latest" : `${entry.age} back`
    return ` ${label(entry.item)} · ${back} `
  }

  return (
    <box flexDirection="column" paddingLeft={2} paddingRight={2} paddingBottom={1} gap={1}>
      <box flexDirection="row" justifyContent="space-between">
        <text fg={theme.text.base}>Copy</text>
        <text fg={theme.text.muted}>{`${matches().length}/${props.entries.length}`}</text>
      </box>
      <input
        placeholder="Filter"
        placeholderColor={theme.text.muted}
        focusedBackgroundColor={theme.background.formfield.focused}
        focusedTextColor={theme.text.formfield.focused}
        onInput={(value: string) => {
          setQuery(value)
          setSelected(0)
        }}
        ref={(r: { focus: () => void; isDestroyed?: boolean }) => {
          setTimeout(() => {
            if (!r.isDestroyed) r.focus()
          }, 1)
        }}
      />
      <box flexDirection="row" gap={1} height={rows}>
        <box flexDirection="column" width={LIST}>
          <Show when={matches().length} fallback={<text fg={theme.text.muted}>No matches</text>}>
            <For each={shown()}>
              {(entry, i) => {
                const active = () => start() + i() === selected()
                return (
                  <box
                    flexDirection="row"
                    height={1}
                    backgroundColor={active() ? theme.background.selection : undefined}
                    onMouseDown={() => {
                      setSelected(start() + i())
                      submit()
                    }}
                  >
                    <text fg={active() ? theme.text.selection : theme.text.muted}>
                      {` ${tag(entry.item).slice(0, TAG).padEnd(TAG)} ${size(entry.item).padStart(SIZE)}  `}
                    </text>
                    <text fg={active() ? theme.text.selection : theme.text.base}>
                      {clip(firstLine(entry.item.code, RESULT), RESULT)}
                    </text>
                  </box>
                )
              }}
            </For>
          </Show>
        </box>
        <box
          flexGrow={1}
          flexDirection="column"
          border
          borderStyle="rounded"
          borderColor={theme.border.base}
          title={previewTitle()}
          paddingLeft={1}
          paddingRight={1}
        >
          <For each={previewLines()}>
            {(line) => (
              <box flexDirection="row" height={1}>
                <text fg={theme.text.muted}>{`${line.number} `}</text>
                <text fg={current()?.item.kind === "inline" ? theme.markdown.code : theme.text.base}>{line.text}</text>
              </box>
            )}
          </For>
        </box>
      </box>
      <text fg={theme.text.muted}>↑↓ move · enter copy · esc close</text>
    </box>
  )
}

function clip(text: string, width: number) {
  return text.length > width ? text.slice(0, Math.max(1, width - 1)) + "…" : text
}

export default Plugin.define({
  id: "copy-code",
  setup(context) {
    context.keymap.layer(() => ({
      commands: [
        {
          id: "copy-code.pick",
          title: "Copy code…",
          group: "Session",
          bind: "alt+c",
          palette: true,
          run: () => pick(context),
        },
      ],
      bindings: ["copy-code.pick"],
    }))
  },
})
