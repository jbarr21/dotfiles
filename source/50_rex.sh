# Rex program resume for OpenCode: load the config/opencode/rex-resume TUI plugin.
#
# aifx rewrites ~/.config/opencode/cli.json on every launch, dropping plugins added there,
# so the plugin is added through OPENCODE_CLI_CONFIG_CONTENT instead. That variable replaces
# cli.json's plugin list, so it repeats the plugins aifx lists there, with relative paths
# made absolute.
if command -v jq >/dev/null 2>&1; then
  OPENCODE_CLI_CONFIG_CONTENT=$(
    jq -c --arg dir "$HOME/.config/opencode" --arg rex "$DOTFILES/config/opencode/rex-resume" '
      . + {plugins: (
        [(.plugins // [])[] | if type == "string" and startswith("./") then $dir + "/" + .[2:] else . end]
        + [$rex] | unique)}' "$HOME/.config/opencode/cli.json" 2>/dev/null
  ) || OPENCODE_CLI_CONFIG_CONTENT="{\"plugins\":[\"$DOTFILES/config/opencode/rex-resume\"]}"
  export OPENCODE_CLI_CONFIG_CONTENT
fi
