local M = {}
local revision, snapshots, warned, opened = {}, {}, {}, {}
local enabled = true
local delay = 1500

local function fingerprint(file)
  local stat = vim.uv.fs_stat(file)
  if not stat or stat.type ~= 'file' then return nil end
  return table.concat({ stat.ino, stat.size, stat.mtime.sec, stat.mtime.nsec }, ':')
end
local function remember(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  snapshots[buf] = fingerprint(name)
  warned[buf] = nil
end
local function compiler_running(buf)
  local ok, running = pcall(vim.api.nvim_buf_call, buf, function()
    return vim.fn.eval("exists('b:vimtex.compiler') && b:vimtex.compiler.is_running()")
  end)
  return ok and running == 1
end
local function schedule_save(buf)
  revision[buf] = (revision[buf] or 0) + 1
  local gen = revision[buf]
  vim.defer_fn(function()
    if not enabled or revision[buf] ~= gen or not vim.api.nvim_buf_is_valid(buf)
      or not vim.api.nvim_buf_is_loaded(buf) then return end
    local bo = vim.bo[buf]
    if bo.filetype ~= 'tex' or bo.buftype ~= '' or not bo.modified or bo.readonly
      or not bo.modifiable or not compiler_running(buf) then return end
    local name = vim.api.nvim_buf_get_name(buf)
    if name == '' or not snapshots[buf] then return end
    if snapshots[buf] ~= fingerprint(name) then
      if not warned[buf] then
        warned[buf] = true
        vim.notify('LaTeX autosave paused: file changed on disk. Review before saving.', vim.log.levels.WARN)
      end
      return
    end
    local ok, err = pcall(vim.api.nvim_buf_call, buf, function() vim.cmd('silent update') end)
    if not ok then vim.notify('LaTeX autosave: ' .. tostring(err), vim.log.levels.WARN) end
  end, delay)
end
local function current_pdf()
  local ok, path = pcall(vim.fn.eval, "b:vimtex.compiler.get_file('pdf')")
  if ok and type(path) == 'string' and path ~= '' and vim.fn.filereadable(path) == 1 then return path end
end
local function show(path)
  if not path then
    vim.notify('Compile the document first; no PDF found.', vim.log.levels.WARN)
    return
  end
  opened[path] = true
  -- Native launch works independently of AppleScript automation authorization.
  vim.system({ '/usr/bin/open', '-a', 'Skim', path }, { text = true }, function(result)
    if result.code ~= 0 then
      vim.schedule(function()
        opened[path] = nil
        vim.notify('Could not open Skim: ' .. (result.stderr or ''), vim.log.levels.WARN)
      end)
    end
  end)
end
function M.open_pdf() show(current_pdf()) end
function M.toggle_autosave()
  enabled = not enabled
  vim.notify('LaTeX live autosave ' .. (enabled and 'enabled' or 'disabled'))
end
function M.setup()
  local group = vim.api.nvim_create_augroup('NvimDevLatexLive', { clear = true })
  vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufWritePost' }, {
    group = group, pattern = '*.tex', callback = function(e) remember(e.buf) end,
  })
  vim.api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI', 'TextChangedP' }, {
    group = group, pattern = '*.tex', callback = function(e) schedule_save(e.buf) end,
  })
  vim.api.nvim_create_autocmd('BufWipeout', {
    group = group, pattern = '*.tex', callback = function(e)
      revision[e.buf], snapshots[e.buf], warned[e.buf] = nil, nil, nil
    end,
  })
  vim.api.nvim_create_autocmd('User', {
    group = group, pattern = 'VimtexEventCompileSuccess', callback = function()
      local pdf = current_pdf()
      if pdf and not opened[pdf] then show(pdf) end
    end,
  })
end
return M
