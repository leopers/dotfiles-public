-- One registry powers both the command palette and discoverable leader menus.
local M = {}
local function ex(command)
  return function() vim.cmd(command) end
end
local function fzf(name)
  return function() require('fzf-lua')[name]() end
end
local function save()
  if vim.bo.buftype ~= '' then
    vim.notify('This buffer is not an editable file', vim.log.levels.WARN)
    return
  end
  local function write(command)
    local ok, err = pcall(vim.cmd, command)
    if not ok then vim.notify(tostring(err), vim.log.levels.WARN) end
  end
  if vim.api.nvim_buf_get_name(0) == '' then
    local buf = vim.api.nvim_get_current_buf()
    vim.ui.input({ prompt = 'Save as: ', completion = 'file' }, function(path)
      if path and path ~= '' and vim.api.nvim_buf_is_valid(buf) then
        vim.api.nvim_buf_call(buf, function()
          write('write ' .. vim.fn.fnameescape(path))
        end)
      end
    end)
  else
    write('write')
  end
end

-- Editing operations use native :move / :copy, keeping Vim's undo history.
function M.edit_lines(operation, selected)
  if vim.bo.buftype ~= '' or not vim.bo.modifiable then
    vim.notify('Focus an editable source file.', vim.log.levels.WARN); return
  end
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local first, last = row, row
  if selected then
    first, last = vim.fn.line("'<"), vim.fn.line("'>")
    if first < 1 or last < first or last > vim.api.nvim_buf_line_count(0) then return end
  end
  local destination, new_first, new_last, command
  if operation == 'up' then
    if first == 1 then return end
    destination, new_first, new_last, command = first-2, first-1, last-1, 'move'
  elseif operation == 'down' then
    if last == vim.api.nvim_buf_line_count(0) then return end
    destination, new_first, new_last, command = last+1, first+1, last+1, 'move'
  elseif operation == 'duplicate' then
    destination, new_first, new_last, command = last, last+1, last+(last-first+1), 'copy'
  else return end
  vim.cmd(('silent keepjumps %d,%d%s %d'):format(first,last,command,destination))
  if selected then
    vim.api.nvim_win_set_cursor(0,{new_first,0})
    vim.cmd('normal! V')
    vim.api.nvim_win_set_cursor(0,{new_last,0})
  else
    local text=vim.api.nvim_buf_get_lines(0,new_first-1,new_first,false)[1] or ''
    vim.api.nvim_win_set_cursor(0,{new_first,math.min(col,math.max(0,#text-1))})
  end
end
local function syntax_select(operation)
  local ok, err=pcall(function()
    require('nvim-treesitter.incremental_selection')[operation]()
  end)
  if not ok then vim.notify('Syntax selection is unavailable for this buffer.',vim.log.levels.WARN) end
end
local function normal_keys(keys)
  return function() vim.cmd.normal({args={keys}}) end
end

local actions = {
  { key = '<leader>nc', label = 'C/C++: Select compiler toolchain', run = function() require('config.tasks').select_native_compiler() end },
  { key = '<leader>ns', label = 'C/C++: Select language standard', run = function() require('config.tasks').select_native_option('standard') end },
  { key = '<leader>np', label = 'C/C++: Select build profile', run = function() require('config.tasks').select_native_option('profile') end },
  { key = '<leader>nz', label = 'C/C++: Select sanitizers', run = function() require('config.tasks').select_native_option('sanitizer') end },
  { key = '<leader>ni', label = 'C/C++: Show active toolchain', run = function() require('config.tasks').native_info() end },
  { key = '<leader>nr', label = 'C/C++: Reset toolchain settings', run = function() require('config.tasks').reset_native() end },
  { key = '<leader>nf', label = 'C/C++: Configure selected CMake build', run = function() require('config.tasks').run('configure') end },
  { key = '<leader>nb', label = 'C/C++: Build selected CMake target', run = function() require('config.tasks').build_native_target() end },
  { key = '<leader>ng', label = 'C/C++: Build & Run', run = function() require('config.tasks').build_and_run() end },
  { key = '<leader>nt', label = 'C/C++: Select run target', run = function() require('config.tasks').select_run_target() end },
  { key = '<leader>ne', label = 'C/C++: Run built executable', run = function() require('config.tasks').run_executable() end },
  { key = '<leader>vp', label = 'Python: Select interpreter', run = function() require('config.tasks').select_python() end },
  { key = '<leader>vi', label = 'Python: Show interpreter and environment', run = function() require('config.tasks').python_info() end },
  { key = '<leader>vc', label = 'Python: Create project virtual environment', run = function() require('config.tasks').create_python_env() end },
  { key = '<leader>vs', label = 'Python: Sync locked dependencies (uv)', run = function() require('config.tasks').sync_python() end },
  { key = '<leader>va', label = 'Python: Add project dependency (uv add)', run = function() require('config.tasks').python_package('add') end },
  { key = '<leader>vn', label = 'Python: Install package in selected environment', run = function() require('config.tasks').python_package('install') end },
  { key = '<leader>vl', label = 'Python: List installed packages', run = function() require('config.tasks').python_package('list') end },
  { key = '<leader>vk', label = 'Python: Register selected interpreter as kernel', run = function() require('config.tasks').register_python_kernel() end },
  { key = '<leader>vr', label = 'Python: Start selected kernel', run = function() require('config.tasks').start_python_kernel() end },
  { key = '<leader>oc', label = 'Editing: Toggle line comment', run = normal_keys('gcc') },
  { key = '<leader>ok', label = 'Editing: Move line up', run = function() M.edit_lines('up',false) end },
  { key = '<leader>oj', label = 'Editing: Move line down', run = function() M.edit_lines('down',false) end },
  { key = '<leader>od', label = 'Editing: Duplicate line', run = function() M.edit_lines('duplicate',false) end },
  { key = '<leader>oi', label = 'Editing: Indent line', run = normal_keys('>>') },
  { key = '<leader>ou', label = 'Editing: Unindent line', run = normal_keys('<<') },
  { key = '<leader>ol', label = 'Editing: Select current line', run = function() vim.cmd('normal! V') end },
  { key = '<leader>ov', label = 'Editing: Select syntax node', run = function() syntax_select('init_selection') end },
  { key = '<leader>oz', label = 'Editing: Undo', run = ex('undo') },
  { key = '<leader>or', label = 'Editing: Redo', run = ex('redo') },
  { key = '<leader>db', label = 'Debug: Toggle breakpoint', run = function() require('config.debug').action('toggle_breakpoint') end },
  { key = '<leader>dc', label = 'Debug: Start or continue', run = function() require('config.debug').start() end },
  { key = '<leader>dn', label = 'Debug: Step over', run = function() require('config.debug').action('step_over') end },
  { key = '<leader>di', label = 'Debug: Step into', run = function() require('config.debug').action('step_into') end },
  { key = '<leader>do', label = 'Debug: Step out', run = function() require('config.debug').action('step_out') end },
  { key = '<leader>dp', label = 'Debug: Pause', run = function() require('config.debug').action('pause') end },
  { key = '<leader>ds', label = 'Debug: Stop and return to editor', run = function() require('config.debug').stop() end },
  { key = '<leader>dx', label = 'Debug: Clear all breakpoints', run = function() require('config.debug').action('clear_breakpoints') end },
  { key = '<leader>du', label = 'Debug: Toggle inspector', run = function() require('config.debug').toggle_ui() end },
  { key = '<leader>de', label = 'Debug: Inspect expression under cursor', run = function() require('config.debug').inspect() end },
  { key = '<leader>tr', label = 'Tasks: Run current file', run = function() require('config.tasks').run('run') end },
  { key = '<leader>tc', label = 'Tasks: Configure CMake', run = function() require('config.tasks').run('configure') end },
  { key = '<leader>tb', label = 'Tasks: Build project', run = function() require('config.tasks').run('build') end },
  { key = '<leader>tt', label = 'Tasks: Test project', run = function() require('config.tasks').run('test') end },
  { key = '<leader>tf', label = 'Tasks: Test current Python file', run = function() require('config.tasks').run('test_file') end },
  { key = '<leader>te', label = 'Tasks: Run executable', run = function() require('config.tasks').run_executable() end },
  { key = '<leader>tl', label = 'Tasks: Repeat last task', run = function() require('config.tasks').repeat_last() end },
  { key = '<leader>to', label = 'Tasks: Show output', run = function() require('config.tasks').show() end },
  { key = '<leader>th', label = 'Tasks: Hide output', run = function() require('config.tasks').hide() end },
  { key = '<leader>ts', label = 'Tasks: Stop running task', run = function() require('config.tasks').stop() end },
  { key = '<leader>in', label = 'Notebook: New Python notebook', run = function() require('config.notebooks').new() end },
  { key = '<leader>ic', label = 'Notebook: Insert code cell below', run = function() require('config.notebooks').insert('code') end },
  { key = '<leader>im', label = 'Notebook: Insert Markdown cell below', run = function() require('config.notebooks').insert('markdown') end },
  { key = '<leader>ie', label = 'Notebook: Save executed outputs', run = function() require('config.notebooks').save_outputs() end },
  { key = '<leader>ib', label = 'Notebook: Start notebook kernel', run = function() require('config.notebooks').start_kernel() end },
  { key = '<leader>iv', label = 'Interactive: Variable explorer', run = function() require('config.variables').open() end },
  { key = '<leader>ii', label = 'Interactive: Start science kernel', run = ex('MoltenInit nvim-dev-science') },
  { key = '<leader>ik', label = 'Interactive: Choose a kernel', run = ex('MoltenInit') },
  { key = '<leader>ir', label = 'Interactive: Run current cell', run = function() require('config.science').run_cell() end },
  { key = '<leader>il', label = 'Interactive: Run current line', run = ex('MoltenEvaluateLine') },
  { key = '<leader>io', label = 'Interactive: Show output', run = ex('MoltenShowOutput') },
  { key = '<leader>ih', label = 'Interactive: Hide output', run = ex('MoltenHideOutput') },
  { key = '<leader>ip', label = 'Interactive: Open plot externally', run = ex('MoltenImagePopup') },
  { key = '<leader>is', label = 'Interactive: Interrupt execution', run = ex('MoltenInterrupt') },
  { key = '<leader>ix', label = 'Interactive: Restart kernel', run = ex('MoltenRestart') },
  { key = '<leader>id', label = 'Interactive: Stop kernel', run = ex('MoltenDeinit') },
  { key = '<leader>lp', label = 'LaTeX: Open PDF preview', run = function() require('config.latex_live').open_pdf() end },
  { key = '<leader>la', label = 'LaTeX: Toggle automatic saving', run = function() require('config.latex_live').toggle_autosave() end },
  { key = '<leader>ll', label = 'LaTeX: Toggle continuous compilation', run = function() require('config.languages.latex').run('VimtexCompile') end },
  { key = '<leader>ls', label = 'LaTeX: Stop compilation', run = function() require('config.languages.latex').run('VimtexStop') end },
  { key = '<leader>lv', label = 'LaTeX: View PDF at current location', run = function() require('config.languages.latex').run('VimtexView') end },
  { key = '<leader>le', label = 'LaTeX: Show compilation errors', run = function() require('config.languages.latex').run('VimtexErrors') end },
  { key = '<leader>lt', label = 'LaTeX: Toggle document outline', run = function() require('config.languages.latex').run('VimtexTocToggle') end },
  { key = '<leader>li', label = 'LaTeX: Show project and compiler info', run = function() require('config.languages.latex').run('VimtexInfo') end },
  { key = '<leader>ci', label = 'Code: Organize Java imports', run = function() require('config.languages.java').organize_imports() end },
  { key = '<leader>ch', label = 'Code: Show documentation', run = vim.lsp.buf.hover },
  { key = '<leader>cd', label = 'Code: Go to definition', run = vim.lsp.buf.definition },
  { key = '<leader>cr', label = 'Code: Find references', run = vim.lsp.buf.references },
  { key = '<leader>cn', label = 'Code: Rename symbol', run = vim.lsp.buf.rename },
  { key = '<leader>ca', label = 'Code: Quick fixes and actions', run = vim.lsp.buf.code_action },
  { key = '<leader>cf', label = 'Code: Format current file', run = function() require('config.lsp').format() end },
  { key = '<leader>df', label = 'Diagnostics: Show current problem', run = function() vim.diagnostic.open_float() end },
  { key = '<leader>ac', label = 'AI: Open or focus Codex', run = function() require('config.ai').open() end },
  { key = '<leader>al', label = 'AI: Copy current file and line', run = function() require('config.ai').copy_location() end },
  { key = '<leader>e', label = 'Files: Toggle explorer', run = ex('Neotree toggle') },
  { key = '<leader>ff', label = 'Files: Find project file', run = fzf('files') },
  { key = '<leader>fr', label = 'Files: Recent files', run = fzf('oldfiles') },
  { key = '<leader>sg', label = 'Search: Text in project', run = fzf('live_grep') },
  { key = '<leader>sb', label = 'Search: Current buffer', run = fzf('blines') },
  { key = '<leader>bb', label = 'Buffers: Switch open file', run = fzf('buffers') },
  { key = '<leader>bd', label = 'Buffers: Close current file', run = ex('bdelete') },
  { key = '<leader>gs', label = 'Git: View changed files', run = fzf('git_status') },
  { key = '<leader>gl', label = 'Git: Browse commits', run = fzf('git_commits') },
  { key = '<leader>gr', label = 'Git: Review all uncommitted changes', run = ex('DiffviewOpen HEAD') },
  { key = '<leader>gc', label = 'Git: Close diff review', run = ex('DiffviewClose') },
  { key = '<leader>gu', label = 'Git: Refresh diff review', run = ex('DiffviewRefresh') },
  { key = '<leader>gp', label = 'Git: Preview current change', run = ex('Gitsigns preview_hunk') },
  { key = '<leader>gj', label = 'Git: Next changed block', run = ex('Gitsigns nav_hunk next') },
  { key = '<leader>gk', label = 'Git: Previous changed block', run = ex('Gitsigns nav_hunk prev') },
  { key = '<leader>dd', label = 'Diagnostics: List workspace problems', run = function() vim.diagnostic.setqflist() end },
  { key = '<leader>w', label = 'File: Save', run = save },
  { key = '<leader>r', label = 'File: Check external changes', run = ex('checktime') },
  { key = '<leader>sc', label = 'Editor: Search all Ex commands', run = fzf('commands') },
  { key = '<leader>sk', label = 'Editor: Search all keymaps', run = fzf('keymaps') },
  { key = '<leader>m', label = 'Plugins: Manage plugins', run = ex('Lazy') },
}
local registered = false
function M.open()
  -- Unlike a raw keymap picker, this contains only curated IDE actions.
  if not registered then
    require('fzf-lua').register_ui_select()
    registered = true
  end
  vim.ui.select(actions, { prompt = 'Actions', format_item = function(item) return item.label end },
    function(item) if item then item.run() end end)
end
function M.setup()
  -- Visual-mode actions work on whole selected lines for move/duplicate.
  vim.keymap.set('x', '<leader>oc', 'gc', { remap = true, desc = 'Editing: Toggle selection comment' })
  for key, op in pairs({k='up',j='down',d='duplicate'}) do
    vim.keymap.set('x', '<leader>o'..key,
      '<Esc><Cmd>lua require("config.actions").edit_lines("'..op..'",true)<CR>',
      { silent = true, desc = 'Editing: '..op..' selected lines' })
  end
  vim.keymap.set('x', '<leader>oi', '>gv', { desc = 'Editing: Indent selection' })
  vim.keymap.set('x', '<leader>ou', '<gv', { desc = 'Editing: Unindent selection' })
  vim.keymap.set('x', '<leader>ov', function() syntax_select('node_incremental') end, { desc = 'Editing: Expand syntax selection' })
  vim.keymap.set('x', '<leader>oV', function() syntax_select('node_decremental') end, { desc = 'Editing: Shrink syntax selection' })
  for _, action in ipairs(actions) do
    vim.keymap.set('n', action.key, action.run, { desc = action.label })
  end
  vim.api.nvim_create_user_command('Actions', M.open, { desc = 'Search IDE actions' })
  vim.keymap.set('n', '<leader><leader>', M.open, { desc = 'Command palette' })
  require('which-key').add({
    { '<leader>o', group = 'Editing' },
    { '<leader>v', group = 'Python environment' },
    { '<leader>n', group = 'C/C++ toolchain' },
    { '<leader>t', group = 'Tasks' },
    { '<leader>i', group = 'Interactive' },
    { '<leader>l', group = 'LaTeX' },
    { '<leader>c', group = 'Code' },
    { '<leader>a', group = 'AI' },
    { '<leader>f', group = 'Files' }, { '<leader>s', group = 'Search' },
    { '<leader>b', group = 'Buffers' }, { '<leader>g', group = 'Git' },
    { '<leader>d', group = 'Debug / Diagnostics' },
  })
end
return M
