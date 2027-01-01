local M = {}
local function marker(line)
  return line:match('^%s*#%s*%%%%%s*$') or line:match('^%s*#%s*%%%%%s+')
end
function M.cell_range(lines, row)
  local first, last = 1, #lines
  for i = 1, row do if marker(lines[i]) then first = i + 1 end end
  for i = row + 1, #lines do
    if marker(lines[i]) then last = i - 1; break end
  end
  while first <= last and lines[first]:match('^%s*$') do first = first + 1 end
  while last >= first and lines[last]:match('^%s*$') do last = last - 1 end
  return first, last
end
function M.run_cell()
  if require('config.notebooks').is_notebook() then return require('config.notebooks').run_cell() end
  if vim.bo.filetype ~= 'python' then
    vim.notify('Open a Python file to run a cell.', vim.log.levels.WARN); return
  end
  if vim.fn.exists(':MoltenInit') ~= 2 then
    vim.notify('Molten is not registered. Run :UpdateRemotePlugins and restart.', vim.log.levels.WARN); return
  end
  if #vim.fn.MoltenRunningKernels(true) == 0 then
    vim.notify('Start a kernel first using Interactive: Start science kernel.', vim.log.levels.WARN); return
  end
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local first, last = M.cell_range(lines, row)
  if first > last then vim.notify('This cell is empty.'); return end
  if row < first or row > last then vim.api.nvim_win_set_cursor(0, {first, 0}) end
  vim.fn.MoltenEvaluateRange(first, last)
end
return M
