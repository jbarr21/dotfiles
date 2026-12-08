# Rex program resume for OpenCode: load the config/opencode/rex-resume TUI plugin.
#
# aifx rewrites ~/.config/opencode/cli.json on every launch, dropping plugins added there,
# so the plugin is added through OPENCODE_CLI_CONFIG_CONTENT instead. OpenCode merges that
# variable over cli.json and replaces its plugins array, so we emit only {plugins: ...}
# (leaving theme and other cli.json settings live) while keeping any plugins already listed
# there with relative paths made absolute.
if command -v jq >/dev/null 2>&1; then
  _opencode_cfg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
  OPENCODE_CLI_CONFIG_CONTENT=$(
    jq -c --arg dir "$_opencode_cfg_dir" --arg rex "$DOTFILES/config/opencode/rex-resume" '
      {plugins: (
        [(.plugins // [])[] |
          if type == "string" and startswith("./") then $dir + "/" + .[2:]
          elif type == "object" and (.package | type == "string" and startswith("./")) then .package = $dir + "/" + .package[2:]
          else . end]
        + [$rex]
        | reduce .[] as $p ([]; if any(. == $p) then . else . + [$p] end)
      )}' "$_opencode_cfg_dir/cli.json" 2>/dev/null
  ) || OPENCODE_CLI_CONFIG_CONTENT=$(
    jq -cn --arg rex "$DOTFILES/config/opencode/rex-resume" '{plugins: [$rex]}'
  )
  export OPENCODE_CLI_CONFIG_CONTENT
  unset _opencode_cfg_dir
fi
