-- Rex program resume for Neovim (OSC 7577): keeps a session file for this instance and
-- tells the terminal to resume with `nvim -S <file>`, so Rex reopens the same buffers,
-- windows and tabs after a restart. Rex trusts it through resume.trust.nvim in
-- config/rex/program-resume.lua, which only accepts files under the directory below.
-- Spec: https://www.superlogical.com/rex/docs/build/program-resume
--
-- - One file per instance under stdpath("state")/rex-sessions; a resumed instance keeps
--   the file it was started with. Files untouched for 30 days are removed.
-- - Saved shortly after layout or buffer changes, and reported again when the working
--   directory changes or nvim gets the terminal back.
-- - Quitting sends `clear` and removes the file. Dying from a signal or losing the
--   terminal doesn't, so the session comes back.

local M = {}

local uv = vim.uv
local DIR = vim.fn.stdpath("state") .. "/rex-sessions"
local MAX_AGE = 30 * 24 * 60 * 60
local SAVE_DELAY_MS = 2000

local token, session_file, reporter, save_timer

local function send(body)
  local mac = vim.fn.sha256(body .. ":" .. token)
  pcall(vim.api.nvim_ui_send, "\27]7577;" .. body .. ":mac=" .. mac .. "\27\\")
end

local function head()
  return ("pid=%d:time=%d"):format(reporter.pid, os.time())
end

local function report()
  local argv = vim.tbl_map(vim.base64.encode, { reporter.name, "-S", session_file })
  local body = head() .. ":argv=" .. table.concat(argv, ",")
  local cwd = uv.cwd()
  if cwd and cwd:sub(1, 1) == "/" then body = body .. ":cwd=" .. vim.base64.encode(cwd) end
  send(body)
end

-- :mksession without touching v:this_session, which other session plugins use.
local function save()
  local this_session = vim.v.this_session
  pcall(vim.cmd, "silent mksession! " .. vim.fn.fnameescape(session_file))
  vim.v.this_session = this_session
end

local function schedule_save()
  save_timer:stop()
  save_timer:start(SAVE_DELAY_MS, 0, vim.schedule_wrap(save))
end

-- The process Rex sees: the TUI, which runs this server as `nvim --embed`, else this one.
local function find_reporter()
  local pid, ppid = vim.fn.getpid(), uv.os_getppid()
  local parent = vim.api.nvim_get_proc(ppid)
  if parent and parent.name and vim.fs.basename(parent.name) == "nvim" then pid = ppid end
  -- The bare name when PATH finds this binary, as the resume rule expects.
  local name = vim.v.progpath
  local found = vim.fn.exepath("nvim")
  if found ~= "" and uv.fs_realpath(found) == uv.fs_realpath(name) then name = "nvim" end
  return { pid = pid, name = name }
end

local function remove_old_files()
  for file, kind in vim.fs.dir(DIR) do
    local path = DIR .. "/" .. file
    local stat = kind == "file" and file:match("%.vim$") and uv.fs_stat(path)
    if stat and os.time() - stat.mtime.sec > MAX_AGE then os.remove(path) end
  end
end

local function has_tty_ui()
  for _, ui in ipairs(vim.api.nvim_list_uis()) do
    if ui.stdout_tty then return true end
  end
  return false
end

local function start()
  if session_file or not has_tty_ui() then return end
  vim.fn.mkdir(DIR, "p", tonumber("700", 8))
  remove_old_files()
  -- Keep the file this instance was resumed from, so files don't pile up.
  local loaded = vim.v.this_session
  if loaded ~= "" and vim.fs.dirname(loaded) == DIR then
    session_file = loaded
  else
    session_file = ("%s/%d-%d.vim"):format(DIR, os.time(), vim.fn.getpid())
  end
  reporter = find_reporter()
  save_timer = uv.new_timer()
  save()
  report()

  local group = vim.api.nvim_create_augroup("rex_resume", { clear = true })
  vim.api.nvim_create_autocmd({
    "BufAdd", "BufDelete", "BufEnter", "BufWritePost", "CursorHold", "FocusLost",
    "TabClosed", "TabNewEntered", "VimResized", "WinClosed", "WinNew",
  }, { group = group, callback = schedule_save })
  vim.api.nvim_create_autocmd("DirChanged", {
    group = group,
    callback = function()
      schedule_save()
      report()
    end,
  })
  vim.api.nvim_create_autocmd({ "VimResume", "UIEnter" }, { group = group, callback = report })
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      save_timer:stop()
      -- Keep the session when nvim dies from a signal or loses its terminal.
      if vim.v.dying ~= 0 or vim.v.exiting ~= 0 or not has_tty_ui() then
        save()
        return
      end
      send(head() .. ":clear=1")
      os.remove(session_file)
    end,
  })
end

function M.setup()
  token = vim.env.OSC7577_TOKEN
  if not token or not token:match("^[%w_-]+$") or #token < 22 or #token > 64 then return end
  -- A program that reports keeps the token from the programs it starts.
  vim.env.OSC7577_TOKEN = nil
  if vim.v.vim_did_enter == 1 and #vim.api.nvim_list_uis() > 0 then
    start()
  else
    vim.api.nvim_create_autocmd("UIEnter", { once = true, callback = vim.schedule_wrap(start) })
  end
end

return M
