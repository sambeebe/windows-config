// clipboard: write the system clipboard from a TUI plugin. Shared by
// plugins/copy-code and plugins/cut-prompt. It lives outside plugins/ because
// opencode treats every folder in there as a plugin.

import { spawn, spawnSync } from "node:child_process"

function has(bin: string) {
  return spawnSync("sh", ["-c", `command -v ${bin}`], { stdio: "ignore" }).status === 0
}

let nativeCopy: string[] | null | undefined
function copyCommand() {
  if (nativeCopy !== undefined) return nativeCopy
  if (process.platform === "darwin") nativeCopy = ["pbcopy"]
  else if (process.platform === "win32")
    nativeCopy = [
      "powershell.exe",
      "-NonInteractive",
      "-NoProfile",
      "-Command",
      "[Console]::InputEncoding = [System.Text.Encoding]::UTF8; Set-Clipboard -Value ([Console]::In.ReadToEnd())",
    ]
  else if (process.env.WAYLAND_DISPLAY && has("wl-copy")) nativeCopy = ["wl-copy"]
  else if (has("xclip")) nativeCopy = ["xclip", "-selection", "clipboard"]
  else if (has("xsel")) nativeCopy = ["xsel", "--clipboard", "--input"]
  else nativeCopy = null
  return nativeCopy
}

// Same strategy as opencode's own clipboard: OSC 52 (works over SSH) plus the
// native tool when one exists. A native failure only counts if OSC 52 wasn't sent.
export function writeClipboard(text: string): Promise<void> {
  const osc52 = process.stdout.isTTY
  if (osc52) {
    const seq = `\x1b]52;c;${Buffer.from(text).toString("base64")}\x07`
    const passthrough = `\x1bPtmux;\x1b${seq}\x1b\\`
    process.stdout.write(process.env.TMUX ? seq + passthrough : process.env.STY ? passthrough : seq)
  }
  // On Windows, ASCII-only text goes through clip.exe as UTF-16 (~20 ms)
  // instead of PowerShell (~250 ms), which is what a caller waits on. clip.exe
  // guesses the encoding of input without a byte-order mark and garbles short
  // non-ASCII text (a lone "é"), and keeps a byte-order mark as a character, so
  // anything non-ASCII still goes through PowerShell.
  const fast = process.platform === "win32" && /^[\x00-\x7f]*$/.test(text)
  const cmd = fast ? ["clip.exe"] : copyCommand()
  if (!cmd) return osc52 ? Promise.resolve() : Promise.reject(new Error("no clipboard tool found"))
  const native = new Promise<void>((resolve, reject) => {
    const child = spawn(cmd[0], cmd.slice(1), { stdio: ["pipe", "ignore", "ignore"] })
    child.on("error", reject)
    child.on("close", (code) => (code === 0 ? resolve() : reject(new Error(`${cmd[0]} exited ${code}`))))
    child.stdin.end(fast ? Buffer.from(text, "utf16le") : text)
  })
  return osc52 ? native.catch(() => {}) : native
}
