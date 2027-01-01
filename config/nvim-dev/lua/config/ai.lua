local M = {}

local function root()
  -- Prefer the Git worktree root; otherwise use a nearby language project root.
  local file = vim.api.nvim_buf_get_name(0)
  local info = file ~= '' and vim.uv.fs_stat(file) or nil
  local start = info and file or vim.uv.cwd()
  return vim.fs.root(start, '.git')
    or vim.fs.root(start, { 'pyproject.toml', 'CMakeLists.txt', 'pom.xml', 'build.gradle',
      'build.gradle.kts', 'Cargo.toml', 'go.mod', 'latexmkrc', '.latexmkrc' })
    or vim.uv.cwd()
end
M.project_root = root

local function tmux(args)
  local cmd = { 'tmux' }
  vim.list_extend(cmd, args)
  local ok, result = pcall(function() return vim.system(cmd, { text = true }):wait() end)
  if not ok then return nil, tostring(result) end
  if result.code ~= 0 then return nil, vim.trim(result.stderr or '') end
  return vim.trim(result.stdout or '')
end
local function failure(message)
  vim.notify(message, vim.log.levels.WARN)
end

function M.open()
  local pane = vim.env.TMUX_PANE
  if not vim.env.TMUX or not pane then
    failure('Open Neovim inside tmux to launch a side-by-side Codex pane.')
    return
  end
  local cli = vim.fn.exepath('codex')
  if cli == '' then failure('Codex CLI is not on PATH.'); return end
  local cwd = root()
  local window, err = tmux({ 'display-message', '-p', '-t', pane, '#{window_id}' })
  if not window then failure('Could not locate tmux window: ' .. err); return end
  local existing
  existing, err = tmux({ 'list-panes', '-t', window, '-F', '#{pane_id}\t#{@nvim_dev_codex_root}' })
  if not existing then failure('Could not list tmux panes: ' .. err); return end
  for line in existing:gmatch('[^\n]+') do
    local id, other = line:match('^(%%%d+)\t(.*)$')
    if id and other == cwd then
      local selected, why = tmux({ 'select-pane', '-t', id })
      if not selected then failure('Could not select Codex pane: ' .. why) end
      return
    end
  end
  -- Direct argv: no shell interpolation of project paths or user input.
  local id
  id, err = tmux({ 'split-window', '-h', '-l', '40%', '-P', '-F', '#{pane_id}',
    '-c', cwd, '-t', pane, cli })
  if not id then failure('Could not open Codex pane: ' .. err); return end
  local marked, why = tmux({ 'set-option', '-p', '-t', id, '@nvim_dev_codex_root', cwd })
  if not marked then failure('Codex opened, but its pane could not be tagged: ' .. why) end
end

function M.copy_location()
  local file = vim.api.nvim_buf_get_name(0)
  local info = file ~= '' and vim.uv.fs_stat(file) or nil
  if not info or info.type ~= 'file' then
    failure('Open a saved file first.'); return
  end
  local relative = vim.fs.relpath(root(), file) or file
  local location = relative .. ':' .. vim.api.nvim_win_get_cursor(0)[1]
  vim.fn.setreg('+', location)
  vim.notify('Copied file location: ' .. location)
end

return M
