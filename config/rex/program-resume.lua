-- Resume rules need a Rex build with rex.set and rex.match; skip them on older builds.
if not (rex.set and rex.match) then
  return
end

-- Agents launched through `aifx agent run <agent>`. Rex rejects the agent's own report as
-- "wrapped" (it runs under aifx), so a hook or plugin reports for aifx instead:
--   claude    bin/rex-agent-resume claude      (Claude Code SessionStart hook)
--   codex     bin/rex-agent-resume codex       (Codex SessionStart hook)
--   opencode  config/opencode/rex-resume       (OpenCode TUI plugin)
-- A report carries only the rule's command words; Rex reads aifx's launch command line and
-- carries over the flags a rule keeps. A launch with a flag a rule doesn't list is not
-- resumed, so each rule lists every flag it accepts.

-- Builds a flags table from { action, values, names } groups.
local function flag_table(groups)
  local t = {}
  for _, g in ipairs(groups) do
    for _, name in ipairs(g.names) do
      t[name] = g.values and { g.action, values = g.values } or g.action
    end
  end
  return t
end

-- aifx's own flags, accepted anywhere on the command line.
local aifx_flags = {
  { action = "keep", names = { "--eap", "--no-update" } },
  { action = "keep", values = 1, names = { "--enforced-profile", "--omit-config", "--tracing", "--client-data-url" } },
  { action = "drop", names = { "--install" } },
}

local function with_aifx(groups)
  local all = {}
  for _, g in ipairs(aifx_flags) do all[#all + 1] = g end
  for _, g in ipairs(groups) do all[#all + 1] = g end
  return flag_table(all)
end

-- `aifx agent run claude --resume <uuid>`
rex.set("resume.trust.aifx-claude", {
  command = { "aifx", "agent", "run", "claude", "--resume", rex.match.uuid },
  flags = with_aifx {
    { action = "keep", values = 1, names = {
      "--model", "--fallback-model", "--permission-mode", "--agent", "--agents",
      "--settings", "--setting-sources", "--system-prompt", "--append-system-prompt",
      "--plugin-dir",
    } },
    { action = "keep", values = "many", names = {
      "--add-dir", "--mcp-config", "--allowedTools", "--allowed-tools",
      "--disallowedTools", "--disallowed-tools", "--tools", "--betas",
    } },
    { action = "keep", names = {
      "--strict-mcp-config", "--dangerously-skip-permissions",
      "--allow-dangerously-skip-permissions", "--verbose", "--ide", "--chrome", "--no-chrome",
    } },
    -- Session selection; --resume <id> replaces it.
    { action = "drop", names = { "--continue", "-c", "--fork-session" } },
    { action = "drop", values = "optional", names = { "-r" } },
    { action = "drop", values = 1, names = { "--session-id" } },
    { action = "refuse", names = { "-p", "--print" } },
  },
  except = {
    "agents", "attach", "config", "doctor", "install", "mcp", "migrate-installer",
    "plugin", "setup-token", "ultrareview", "update",
  },
})

-- Codex's flags, shared by aifx-codex and the built-in codex rule.
local codex_flags = {
  { action = "keep", values = 1, names = {
    "-c", "--config", "--enable", "--disable", "-m", "--model", "--local-provider",
    "-p", "--profile", "-s", "--sandbox", "-C", "--cd", "--add-dir",
    "-a", "--ask-for-approval", "--remote", "--remote-auth-token-env",
  } },
  { action = "keep", names = {
    "--oss", "--approve-for-me", "--dangerously-bypass-approvals-and-sandbox",
    "--dangerously-bypass-hook-trust", "--search", "--no-alt-screen", "--no-daemon",
    "--strict-config",
  } },
  -- Session selection and one-off inputs; resume <id> replaces them.
  { action = "drop", names = { "--last", "--all", "--include-non-interactive", "--worktree" } },
  { action = "drop", values = "many", names = { "-i", "--image" } },
}
local codex_except = {
  "exec", "e", "review", "login", "logout", "mcp", "mcp-server", "app-server", "app",
  "completion", "sandbox", "debug", "apply", "a", "cloud", "features", "help",
}

-- `aifx agent run codex resume <uuid>`
rex.set("resume.trust.aifx-codex", {
  command = { "aifx", "agent", "run", "codex", "resume", rex.match.uuid },
  flags = with_aifx(codex_flags),
  except = codex_except,
})

-- Built-in `codex resume <uuid>`: it has no flags table, so Rex never reads codex's launch
-- command line and resumes without the flags it was started with. Give it the same flags,
-- keeping the built-in command and env.
rex.set("resume.trust.codex.flags", flag_table(codex_flags))
rex.set("resume.trust.codex.except", codex_except)

-- `aifx agent run opencode --session <id>`
rex.set("resume.trust.aifx-opencode", {
  command = { "aifx", "agent", "run", "opencode", "--session", rex.match.id },
  flags = with_aifx {
    { action = "keep", names = { "--auto", "--standalone", "--print-logs" } },
    { action = "keep", values = 1, names = { "--server", "--log-level" } },
    -- Session selection and one-off inputs; --session <id> replaces them.
    { action = "drop", names = { "--continue", "-c" } },
    { action = "drop", values = 1, names = { "-s", "--prompt" } },
  },
  except = {
    "upgrade", "update", "uninstall", "acp", "api", "debug", "auth", "mcp", "plugin",
    "models", "stats", "mini", "run", "session", "service",
  },
})

-- Neovim reports `nvim -S <session file>` itself (config/nvim/lua/config/rex_resume.lua).
-- Only session files it keeps in its own state directory are trusted.
rex.set("resume.trust.nvim", {
  command = { "nvim", "-S", rex.match.under("~/.local/state/nvim/rex-sessions") },
})

-- lazygit doesn't report itself, so match the running command line.
-- No `flags`: only a bare `lazygit` is resumed.
rex.set("resume.trust.lazygit", {
  command = { "lazygit" },
  detect = true,
})
