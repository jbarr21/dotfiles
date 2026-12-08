// OpenCode TUI plugin: tells Rex which session this client shows, with an OSC 7577
// program-resume report, so Rex can reopen it after a restart.
//
// OpenCode v2 runs ordinary plugins in a shared background server that serves every
// client, so only a TUI plugin, which runs in the client process on the terminal, knows
// which session a terminal shows.
//
// - Under `aifx agent run opencode ...` it reports for aifx (aifx's pid), so the resumed
//   session goes through aifx: `aifx agent run opencode --session <id>`.
//   Rex trusts it through resume.trust.aifx-opencode in config/rex/program-resume.lua.
// - Otherwise it reports `opencode --session <id>` for this process, which Rex's built-in
//   opencode rule trusts.
//
// Reports only the rule's command words; Rex reads the launch command line itself and
// carries over the flags the rule keeps.
// Spec: https://www.superlogical.com/rex/docs/build/program-resume
//
// Loaded through OPENCODE_CLI_CONFIG_CONTENT (see source/50_rex.sh), because aifx
// rewrites ~/.config/opencode/cli.json on every launch.

import { execFileSync } from "child_process"
import { createHash } from "crypto"
import { closeSync, openSync, readFileSync, realpathSync, statSync, writeSync } from "fs"
import { delimiter, join } from "path"

const SESSION_ID_PATTERN = /^ses[\w-]*$/
const TOKEN_PATTERN = /^[A-Za-z0-9_-]{22,64}$/
const POLL_MS = 500

// Only the routed session is this client's own; tabs are shared by every client.
function routedSessionID(ui) {
  try {
    const route = ui.router?.current?.()
    if (route?.type === "session" && SESSION_ID_PATTERN.test(route.sessionID || "")) return route.sessionID
  } catch {}
  return ""
}

function realpath(path) {
  try {
    return realpathSync(path)
  } catch {
    return path
  }
}

// argv of a process: exact from /proc on Linux, whitespace-split from ps elsewhere.
function processArgv(pid) {
  try {
    return readFileSync(`/proc/${pid}/cmdline`, "utf8").split("\0").filter((a, i, all) => a || i < all.length - 1)
  } catch {}
  try {
    return execFileSync("ps", ["-o", "args=", "-p", String(pid)], { encoding: "utf8" }).trim().split(/\s+/)
  } catch {
    return []
  }
}

function onPath(name) {
  for (const dir of (process.env.PATH || "").split(delimiter)) {
    if (!dir) continue
    const path = join(dir, name)
    try {
      if (statSync(path).isFile()) return path
    } catch {}
  }
  return ""
}

// The bare name when it resolves to the same binary, as the resume rules expect, else the
// absolute path.
function commandName(name, path) {
  if (path === name) return name
  const found = onPath(name)
  return found && realpath(found) === realpath(path) ? name : path
}

// Who to report for: aifx when it launched this client, else this process.
function reporter() {
  const parent = processArgv(process.ppid)
  const base = (parent[0] || "").split("/").pop()
  if (base === "aifx" && parent[1] === "agent" && parent[2] === "run" && parent[3] === "opencode") {
    const name = commandName("aifx", parent[0])
    if (name === "aifx" || name.startsWith("/")) return { pid: process.ppid, argv: [name, "agent", "run", "opencode"] }
  }
  return { pid: process.pid, argv: [commandName("opencode", process.execPath)] }
}

function send(token, body) {
  const mac = createHash("sha256").update(`${body}:${token}`).digest("hex")
  let fd
  try {
    fd = openSync("/dev/tty", "w")
    writeSync(fd, `\x1b]7577;${body}:mac=${mac}\x1b\\`)
  } catch {
  } finally {
    if (fd !== undefined) try { closeSync(fd) } catch {}
  }
}

const b64 = (s) => Buffer.from(s, "utf8").toString("base64")

function startReporting(ui, location) {
  const token = process.env.OSC7577_TOKEN || ""
  if (!TOKEN_PATTERN.test(token)) return () => {}
  const who = reporter()
  let shown = ""
  const sync = () => {
    const routed = routedSessionID(ui)
    if (routed === shown) return
    shown = routed
    const head = `pid=${who.pid}:time=${Math.floor(Date.now() / 1000)}`
    if (!routed) {
      send(token, `${head}:clear=1`)
      return
    }
    let cwd = process.cwd()
    try {
      cwd = location()?.directory || cwd
    } catch {}
    cwd = realpath(cwd)
    const argv = [...who.argv, "--session", routed].map(b64).join(",")
    send(token, `${head}:argv=${argv}${cwd.startsWith("/") ? `:cwd=${b64(cwd)}` : ""}`)
  }
  sync()
  const timer = setInterval(sync, POLL_MS)
  timer.unref?.()
  return () => clearInterval(timer)
}

export default {
  id: "rex-resume",
  setup: async (ctx) => {
    // TUI-only; ignore server plugin contexts.
    if (typeof ctx?.ui?.slot !== "function") return
    return startReporting(ctx.ui, () => ctx.location)
  },
}
