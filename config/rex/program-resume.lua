-- Resume `aifx agent run claude` (OSC 7577, uber-code/go-code PR 420684).
-- Rex drops or refuses any flag not listed, so every flag aifx replays is listed.
do
  local flags = {
    -- aifx's own flags
    ["--eap"]              = "keep",
    ["--no-update"]        = "keep",
    ["--enforced-profile"] = { "keep", values = 1 },
    ["--omit-config"]      = { "keep", values = 1 },
    ["--tracing"]          = { "keep", values = 1 },
  }
  for _, f in ipairs {
    "--model", "--fallback-model", "--permission-mode", "--agent", "--agents",
    "--settings", "--setting-sources", "--system-prompt", "--append-system-prompt",
    "--plugin-dir",
  } do
    flags[f] = { "keep", values = 1 }
  end
  for _, f in ipairs {
    "--add-dir", "--mcp-config", "--allowedTools", "--allowed-tools",
    "--disallowedTools", "--disallowed-tools", "--tools", "--betas",
  } do
    flags[f] = { "keep", values = "many" }
  end
  for _, f in ipairs {
    "--strict-mcp-config", "--dangerously-skip-permissions",
    "--allow-dangerously-skip-permissions", "--verbose", "--ide", "--chrome", "--no-chrome",
  } do
    flags[f] = "keep"
  end

  rex.set("resume.trust.aifx", {
    command = { "aifx", "agent", "run", "claude", "--resume", rex.match.uuid },
    flags = flags,
  })
end

-- lazygit doesn't report itself, so match the running command line.
-- No `flags`: only a bare `lazygit` is resumed.
rex.set("resume.trust.lazygit", {
  command = { "lazygit" },
  detect = true,
})
