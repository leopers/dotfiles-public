local M = {}
local compiling = false
local leaving, origin_win = false, nil
local function warn(s) vim.notify(s, vim.log.levels.WARN) end
local function dap() return require('dap') end
function M.setup()
  local d = dap()
  local ui = require('dapui')
  ui.setup({
    layouts = {
      { position = 'right', size = 40, elements = {
        { id = 'scopes', size = 0.45 }, { id = 'watches', size = 0.20 },
        { id = 'breakpoints', size = 0.15 }, { id = 'stacks', size = 0.20 },
      } },
      { position = 'bottom', size = 14, elements = {
        { id = 'repl', size = 0.5 }, { id = 'console', size = 0.5 },
      } },
    },
    controls = { enabled = true },
  })
  vim.fn.sign_define('DapBreakpoint', { text = '●', texthl = 'DiagnosticError' })
  vim.fn.sign_define('DapBreakpointCondition', { text = '◆', texthl = 'DiagnosticWarn' })
  vim.fn.sign_define('DapStopped', { text = '▶', texthl = 'DiagnosticOk', linehl = 'CursorLine' })
  d.adapters.python = { type = 'executable', command = vim.fn.stdpath('data')..'/debugpy/bin/python', args = { '-m', 'debugpy.adapter' } }
  local lldb = vim.fn.exepath('lldb-dap')
  if lldb == '' then
    local found = vim.fn.system({ 'xcrun', '--find', 'lldb-dap' })
    if vim.v.shell_error == 0 then lldb = vim.trim(found) end
  end
  if lldb == '' then lldb = require('config.platform').find('lldb-dap','llvm') end
  if lldb ~= '' and vim.fn.executable(lldb) == 1 then d.adapters.lldb = { type = 'executable', command = lldb } end
  d.defaults.fallback.focus_terminal = false
  d.listeners.after.event_initialized['nvim-dev-ui'] = function()
    if not leaving then ui.open() end
  end
  vim.api.nvim_create_user_command('DebugExit', M.stop, { desc = 'Stop debugging and return to editor' })
  vim.api.nvim_create_autocmd('TermOpen', {
    group = vim.api.nvim_create_augroup('NvimDevDebugTerminal', { clear = true }),
    callback = function(e)
      local name = vim.api.nvim_buf_get_name(e.buf)
      if name:find('[dap-terminal]',1,true) or vim.bo[e.buf].filetype == 'dapui_console' then
        vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { buffer = e.buf, desc = 'Leave debug terminal input' })
      end
    end,
  })
end
local function source()
  if vim.bo.buftype ~= '' then return nil, 'Focus a source file first.' end
  local file, ft = vim.api.nvim_buf_get_name(0), vim.bo.filetype
  local c = require('config.tasks').context(file, ft)
  if not c or (ft ~= 'python' and ft ~= 'cpp' and ft ~= 'c' and ft ~= 'java') then return nil, 'Open a Python, C, C++ or Java file.' end
  if vim.bo.modified then
    local ok, err = pcall(vim.cmd, 'update'); if not ok then return nil, tostring(err) end
  end
  if not vim.uv.fs_stat(c.file) then return nil, 'Save the file first.' end
  return c
end
function M.python_config(c)
  local t, err = require('config.tasks').plan(c, 'run')
  if not t then return nil, err end
  return { type = 'python', request = 'launch', name = 'Debug Python file', program = c.file,
    pythonPath = t.argv[1], cwd = c.root, console = 'integratedTerminal', justMyCode = true }
end
local function native_run(c, program)
  if leaving then return end
  if dap().session() then warn('A debug session is already running.'); return end
  dap().run({ type = 'lldb', request = 'launch', name = 'Debug native executable',
    program = program, cwd = c.root, stopOnEntry = false, runInTerminal = false })
end
local function native(c)
  if not dap().adapters.lldb then warn('lldb-dap not found. Check the Xcode developer tools.'); return end
  if vim.uv.fs_stat(c.root..'/CMakeLists.txt') then
    require('config.tasks').pick_native_executable(c,function(path) native_run(c,path) end)
    return
  end
  local plan,err=require('config.tasks').native_compile(c,true)
  if not plan then warn(err);return end
  vim.fn.mkdir(plan.dir,'p')
  local executable=plan.program
  compiling = true
  vim.notify('Compiling with selected toolchain and debug symbols…')
  local ok, err = pcall(vim.system, plan.argv, { cwd = c.root, text = true }, function(r)
    vim.schedule(function()
      compiling = false
      if r.code ~= 0 then warn('Compilation failed:\n'..(r.stderr or '')); return end
      native_run(c, executable)
    end)
  end)
  if not ok then compiling = false; warn(tostring(err)) end
end
function M.start()
  if compiling then warn('Compilation is still running.'); return end
  if dap().session() then dap().continue(); return end
  local c, err = source(); if not c then warn(err); return end
  leaving = false
  origin_win = vim.api.nvim_get_current_win()
  if c.ft == 'python' then
    local config; config, err = M.python_config(c)
    if not config then warn(err); return end
    dap().run(config)
  elseif c.ft == 'java' then
    local clients = vim.lsp.get_clients({ bufnr = 0, name = 'jdtls' })
    if #clients == 0 then warn('Wait for JDT LS to attach to the Java file.'); return end
    local provider = clients[1].server_capabilities.executeCommandProvider or {}
    if not vim.tbl_contains(provider.commands or {}, 'vscode.java.startDebugSession') then
      warn('Java debug server is not loaded. Restart Neovim and check :LspInfo.'); return
    end
    require('jdtls.dap').setup_dap()
    -- nvim-jdtls provides this session's discovered main classes to nvim-dap.
    dap().continue({ new = true })
  else native(c) end
end
local function restore_editor()
  -- close() is idempotent, unlike toggle(), even when only some panels remain.
  vim.cmd('stopinsert')
  require('dapui').close()
  if origin_win and vim.api.nvim_win_is_valid(origin_win) then
    vim.api.nvim_set_current_win(origin_win)
    return
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].buftype == '' and vim.bo[buf].filetype ~= 'neo-tree' then
      vim.api.nvim_set_current_win(win)
      return
    end
  end
end
function M.stop()
  leaving = true
  if dap().session() then
    dap().terminate({ on_done = function()
      vim.schedule(function() if leaving then restore_editor() end end)
    end })
  end
  restore_editor()
end
function M.action(name)
  if name == 'toggle_breakpoint' or name == 'clear_breakpoints' then dap()[name](); return end
  if not dap().session() then warn('No active debug session. Start debugging first.'); return end
  dap()[name]()
end
function M.inspect() require('dapui').eval() end
function M.toggle_ui()
  if dap().session() then require('dapui').toggle() else restore_editor() end
end
return M
