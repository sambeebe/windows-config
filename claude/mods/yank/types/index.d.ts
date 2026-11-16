// One thing the picker can copy: a fenced code block, or an inline `code`
// span (what the terminal draws in the theme's accent color).
export type Item = {
  id: string
  kind: 'block' | 'inline'
  lang: string
  text: string
  // 0 = Claude's latest reply, 1 = the one before, ...
  reply: number
}

declare module 'claude-code' {
  interface PluginState {
    yank: {
      items: Shaped<Item[]>
      query: string
      selected: string | null
    }
  }
}
