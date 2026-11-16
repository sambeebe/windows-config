/** @jsxImportSource @opentui/solid */
// copy-code: copy code from assistant replies, Telescope-style.
//
//   alt+c        picker over every fenced block AND inline `code` span in the
//                session, newest reply first: fuzzy filter on the left, a live
//                preview of the highlighted item on the right (Enter copies it)
//   alt+1..9     copy fenced block N of the latest reply directly
//
// Keys can be overridden via plugin options in tui.json:
//   "plugin": [["./tui-plugins/copy-code.tsx", { "pick": "alt+c", "direct": "alt" }]]
// Set "direct": false to disable the numbered shortcuts. Claude Code has the
// same picker as the `yank` mod (claude/mods/yank).
//
// Lives outside ~/.config/opencode/plugins/ on purpose: that directory is
// auto-loaded as *server* plugins, and this is a TUI-only plugin.

import type { TuiPlugin, TuiPluginApi } from "@opencode-ai/plugin/tui"
import { createSignal, For, Show } from "solid-js"
import { writeClipboard } from "./clipboard.ts"

type Item = { kind: "block" | "inline"; lang: string; code: string }
type Reply = { prompt: string; items: Item[] }

const FENCE_OPEN = /^([ \t]*)(`{3,}|~{3,})[ \t]*([^\s`]*)/
const FENCE_CLOSE = /^[ \t]*(`{3,}|~{3,})[ \t]*$/
// A single-backtick span on one line, not part of a longer backtick run.
const INLINE = /(^|[^`])`([^`\n]+)`(?!`)/g

// Fenced blocks and inline spans in reading order. Fences may be indented
// (inside list items); that indentation is stripped so a copy pastes flush left.
function extract(text: string): Item[] {
  const items: Item[] = []
  let open: { indent: string; fence: string; lang: string; lines: string[] } | undefined
  for (const line of text.split("\n")) {
    if (open) {
      const close = line.match(FENCE_CLOSE)?.[1]
      if (close && close[0] === open.fence[0] && close.length >= open.fence.length) {
        const indent = open.indent
        const code = open.lines
          .map((l) => (indent && l.startsWith(indent) ? l.slice(indent.length) : l))
          .join("\n")
          .replace(/\s+$/, "")
        if (code) items.push({ kind: "block", lang: open.lang, code })
        open = undefined
      } else open.lines.push(line)
      continue
    }
    const fence = line.match(FENCE_OPEN)
    if (fence) {
      open = { indent: fence[1] ?? "", fence: fence[2] ?? "```", lang: fence[3] ?? "", lines: [] }
      continue
    }
    for (const span of line.matchAll(INLINE)) {
      const code = (span[2] ?? "").trim()
      if (code) items.push({ kind: "inline", lang: "", code })
    }
  }
  return items
}

function textOf(api: TuiPluginApi, messageIDs: string[]) {
  return messageIDs
    .flatMap((id) => api.state.part(id))
    .filter((p) => p.type === "text" && !(p as { synthetic?: boolean }).synthetic)
    .map((p) => (p as { text: string }).text)
    .join("\n")
}

function currentSession(api: TuiPluginApi) {
  const route = api.route.current
  return route.name === "session" ? (route.params?.sessionID as string | undefined) : undefined
}

// Every reply in the session that holds code, newest first. A reply is all
// assistant messages after a user message, so a turn split across tool calls
// counts as one.
function replies(api: TuiPluginApi): Reply[] | string {
  const sessionID = currentSession(api)
  if (!sessionID) return "Open a session first"

  const result: Reply[] = []
  let prompt = ""
  let assistant: string[] = []
  const flush = () => {
    const items = extract(textOf(api, assistant))
    if (items.length) result.push({ prompt, items })
    assistant = []
  }
  for (const m of api.state.session.messages(sessionID)) {
    if (m.role === "user") {
      flush()
      prompt = textOf(api, [m.id]).replace(/\s+/g, " ").trim()
    } else assistant.push(m.id)
  }
  flush()
  return result.length ? result.reverse() : "No code in this session"
}

// Fenced blocks from the latest reply only (what alt+N indexes into).
function latestBlocks(api: TuiPluginApi): Item[] | string {
  const sessionID = currentSession(api)
  if (!sessionID) return "Open a session first"
  const messages = api.state.session.messages(sessionID)
  const lastUser = messages.findLastIndex((m) => m.role === "user")
  const turn = messages.slice(lastUser + 1).map((m) => m.id)
  const blocks = extract(textOf(api, turn)).filter((it) => it.kind === "block")
  return blocks.length ? blocks : "No code blocks in the last reply"
}

function firstLine(code: string, width = 70) {
  const first = code.split("\n")[0] ?? ""
  return first.length > width ? first.slice(0, width - 1) + "…" : first
}

function tag(it: Item) {
  return it.kind === "inline" ? "inline" : it.lang || "code"
}

async function copyItem(api: TuiPluginApi, it: Item) {
  try {
    await writeClipboard(it.code)
    api.ui.toast({ variant: "success", message: `Copied ${tag(it)}: ${firstLine(it.code, 50)}` })
  } catch (err) {
    api.ui.toast({ variant: "error", message: `Copy failed: ${(err as Error).message}` })
  }
}

const PREVIEW_LINES = 40

function Preview(props: { api: TuiPluginApi; item: Item }) {
  const theme = props.api.theme.current
  const lines = () => props.item.code.split("\n")
  const width = () => String(Math.min(lines().length, PREVIEW_LINES)).length
  const color = () => (props.item.kind === "inline" ? theme.markdownCode : theme.text)
  return (
    <box flexDirection="column">
      <For each={lines().slice(0, PREVIEW_LINES)}>
        {(line, i) => (
          <text>
            <span fg={theme.textMuted}>{String(i() + 1).padStart(width())} </span>
            <span fg={color()}>{line.replace(/\t/g, "  ")}</span>
          </text>
        )}
      </For>
      <Show when={lines().length > PREVIEW_LINES}>
        <text fg={theme.textMuted}>{`… ${lines().length - PREVIEW_LINES} more lines`}</text>
      </Show>
    </box>
  )
}

function pick(api: TuiPluginApi) {
  const all = replies(api)
  if (typeof all === "string") return api.ui.toast({ variant: "warning", message: all })

  // Newest reply first, each snippet once (its newest occurrence).
  const seen = new Set<string>()
  const items = all.flatMap((reply, age) =>
    reply.items
      .filter((it) => !seen.has(it.code) && seen.add(it.code))
      .map((item) => ({ item, age, prompt: reply.prompt })),
  )
  const theme = api.theme.current
  const [current, setCurrent] = createSignal(items[0])
  const previewTitle = () => {
    const c = current()
    if (!c) return " Preview "
    const n = c.item.code.split("\n").length
    return ` ${tag(c.item)} · ${n} line${n === 1 ? "" : "s"}${c.age ? ` · ${c.age} back` : ""} `
  }

  api.ui.dialog.replace(() => (
    <box flexDirection="row" gap={1}>
      <box width="50%">
        {api.ui.DialogSelect({
          title: "Copy",
          placeholder: "Fuzzy filter",
          flat: true,
          options: items.map((entry, idx) => ({
            title: firstLine(entry.item.code),
            value: idx,
            description: tag(entry.item),
            footer: entry.age === 0 ? "latest" : `${entry.age} back`,
          })),
          onMove: (option) => setCurrent(items[option.value as number]),
          onSelect: (option) => {
            api.ui.dialog.clear()
            const entry = items[option.value as number]
            if (entry) copyItem(api, entry.item)
          },
        })}
      </box>
      <box
        flexGrow={1}
        border
        borderStyle="rounded"
        borderColor={theme.border}
        title={previewTitle()}
        paddingLeft={1}
        paddingRight={1}
      >
        <Show when={current()} fallback={<text fg={theme.textMuted}>No match</text>}>
          {(c) => <Preview api={api} item={c().item} />}
        </Show>
      </box>
    </box>
  ))
  api.ui.dialog.setSize("xlarge")
}

function copyNth(api: TuiPluginApi, n: number) {
  const blocks = latestBlocks(api)
  if (typeof blocks === "string") return api.ui.toast({ variant: "warning", message: blocks })
  const block = blocks[n - 1]
  if (!block) return api.ui.toast({ variant: "warning", message: `Only ${blocks.length} block(s) in the last reply` })
  copyItem(api, block)
}

const tui: TuiPlugin = async (api, options) => {
  const opts = (options ?? {}) as { pick?: string | false; direct?: string | false }
  const pickKey = opts.pick ?? "<leader>k"
  const directMod = opts.direct ?? "alt"

  const nums = [1, 2, 3, 4, 5, 6, 7, 8, 9]
  api.keymap.registerLayer({
    commands: [
      {
        name: "copy_code.pick",
        title: "Copy code…",
        category: "Session",
        namespace: "palette",
        run: () => {
          pick(api)
        },
      },
      ...nums.map((n) => ({
        name: `copy_code.${n}`,
        title: `Copy code block ${n}`,
        hidden: true,
        run: () => {
          copyNth(api, n)
        },
      })),
    ],
    bindings: [
      ...(pickKey ? [{ key: pickKey, cmd: "copy_code.pick" }] : []),
      ...(directMod ? nums.map((n) => ({ key: `${directMod}+${n}`, cmd: `copy_code.${n}` })) : []),
    ],
  })
}

export default { id: "copy-code", tui }
