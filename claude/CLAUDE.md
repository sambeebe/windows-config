# Browser

- Never use my installed Chrome, its profile, or Claude in Chrome, in any way.
- The only browser allowed is Playwright's bundled Chromium, headless with a throwaway isolated profile (the Playwright MCP is configured with `--browser chromium --headless --isolated`), and only for checking pages I'm building. If that setup has changed or a task needs anything else, ask me first.

# Formatting

- In every harness (Claude Code, opencode, anything else): put any path, command or snippet I'm likely to copy in its own top-level fenced code block, never inline and never nested inside a list item. My copy shortcuts only pick up top-level code blocks, so a command written inline or inside a list can't be copied in one keystroke.
