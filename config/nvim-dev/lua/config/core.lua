-- Neovim development profile: core only, no plugins.
-- Leader must be defined before any mappings.
vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

local opt = vim.opt

-- Appearance and navigation
opt.number = true
opt.relativenumber = false
opt.cursorline = false
opt.cursorlineopt = 'line'
-- Quiet canvas; lualine already displays the current mode.
opt.showmode = false
opt.fillchars:append({ eob = ' ' })
opt.winborder = 'rounded'
opt.signcolumn = 'yes'
opt.termguicolors = true
opt.background = 'dark'
opt.scrolloff = 6
opt.sidescrolloff = 6
opt.wrap = false
opt.mouse = 'a'
opt.splitright = true
opt.splitbelow = true

-- Editing (filetype-specific indentation can override these defaults)
opt.expandtab = true
opt.tabstop = 4
opt.shiftwidth = 4
opt.softtabstop = 4
opt.ignorecase = true
opt.smartcase = true
opt.undofile = true
opt.updatetime = 300
opt.timeoutlen = 400
opt.autoread = true

-- Keep swap files and Vim registers independent of the system clipboard.
-- The clipboard is available through explicit leader mappings below.
vim.cmd.colorscheme('habamax')

local map = vim.keymap.set
map('n', '<leader>w', '<cmd>write<cr>', { desc = 'Save file' })
map('n', '<leader>q', '<cmd>quit<cr>', { desc = 'Quit window' })
map('n', '<leader>e', '<cmd>Explore<cr>', { desc = 'Open built-in file explorer' })
map('n', '<Esc>', '<cmd>nohlsearch<cr>', { desc = 'Clear search highlighting' })
map({ 'n', 'x' }, '<leader>y', '"+y', { desc = 'Yank to system clipboard' })
map('n', '<leader>p', '"+p', { desc = 'Paste from system clipboard' })
map('n', '<C-h>', '<C-w>h', { desc = 'Go to left window' })
map('n', '<C-j>', '<C-w>j', { desc = 'Go to lower window' })
map('n', '<C-k>', '<C-w>k', { desc = 'Go to upper window' })
map('n', '<C-l>', '<C-w>l', { desc = 'Go to right window' })
map('n', '<leader>r', '<cmd>checktime<cr>', { desc = 'Check for external file changes' })

-- Keep buffers in sync when an external tool (such as Codex) edits a file.
-- Neovim does not silently replace modified buffers.
vim.api.nvim_create_autocmd({ 'FocusGained', 'BufEnter' }, {
  group = vim.api.nvim_create_augroup('ExternalFileChecks', { clear = true }),
  callback = function()
    if vim.fn.mode() ~= 'c' then
      vim.cmd.checktime()
    end
  end,
})

-- BEGIN mac-style navigation
-- Shifted cursor keys enter Select mode: typing replaces the selection.
opt.keymodel = 'startsel,stopsel'
opt.selectmode = 'key'
opt.selection = 'exclusive'
vim.cmd('set whichwrap+=[,]')
-- END mac-style navigation

-- BEGIN mac-style editing
do
  local function editable()
    return vim.bo.buftype == '' and vim.bo.modifiable
  end
  local function save()
    if not editable() then
      vim.notify('Focus an editable source file.', vim.log.levels.WARN)
      return
    end
    local buf = vim.api.nvim_get_current_buf()
    local function write(path)
      if not vim.api.nvim_buf_is_valid(buf) then return end
      vim.api.nvim_buf_call(buf, function()
        local ok, err = pcall(vim.cmd, path and ('write '..vim.fn.fnameescape(path)) or 'write')
        if not ok then vim.notify(tostring(err), vim.log.levels.WARN) end
      end)
    end
    if vim.api.nvim_buf_get_name(buf) == '' then
      vim.ui.input({prompt='Save as: ',completion='file'}, function(path)
        if path and path ~= '' then write(path) end
      end)
    else write() end
  end
  -- Copy selections without leaving Select/Visual mode.
  local function copy_selection()
    local mode=vim.fn.mode()
    local kind=({s='v', S='V', ['\19']='\22'})[mode] or mode
    local lines=vim.fn.getregion(vim.fn.getpos('v'),vim.fn.getpos('.'),
      {type=kind,exclusive=vim.o.selection=='exclusive'})
    vim.fn.setreg('+',lines,kind)
  end
  local function comment_line()
    if not editable() then return end
    local row,col=unpack(vim.api.nvim_win_get_cursor(0))
    local old=vim.api.nvim_get_current_line()
    vim.cmd.normal({args={'gcc'}})
    local new=vim.api.nvim_get_current_line()
    local maxcol=vim.fn.mode()=='i' and #new or math.max(0,#new-1)
    vim.api.nvim_win_set_cursor(0,{row,math.max(0,math.min(col+#new-#old,maxcol))})
  end
  local function edit_lines(op)
    if not editable() then return end
    local mode=vim.fn.mode()
    local row,col=unpack(vim.api.nvim_win_get_cursor(0))
    local first,last=row,row
    local selected=mode:match('^[vVsS\22\19]')~=nil
    if selected then
      local anchor=vim.fn.getpos('v')
      first,last=math.min(row,anchor[2]),math.max(row,anchor[2])
      if (mode=='v' or mode=='s') and vim.o.selection=='exclusive' then
        local uppercol=row>anchor[2] and col or anchor[3]-1
        if first<last and uppercol==0 then last=last-1 end
      end
    end
    local count=vim.api.nvim_buf_line_count(0)
    local command,dest,shift
    if op=='up' then
      if first==1 then return end
      command,dest,shift='move',first-2,-1
    elseif op=='down' then
      if last==count then return end
      command,dest,shift='move',last+1,1
    elseif op=='dupup' then command,dest,shift='copy',first-1,0
    elseif op=='dupdown' then command,dest,shift='copy',last,last-first+1 end
    if selected then vim.cmd('normal! '..vim.keycode('<Esc>')) end
    vim.cmd(('silent keepjumps %d,%d%s %d'):format(first,last,command,dest))
    if selected then
      vim.api.nvim_win_set_cursor(0,{first+shift,0})
      vim.cmd('normal! V')
      vim.api.nvim_win_set_cursor(0,{last+shift,0})
      if mode=='s' or mode=='S' or mode=='\19' then
        vim.cmd('normal! '..vim.keycode('<C-g>'))
      end
    else
      local text=vim.api.nvim_buf_get_lines(0,row+shift-1,row+shift,false)[1]
      local maxcol=mode=='i' and #text or math.max(0,#text-1)
      vim.api.nvim_win_set_cursor(0,{row+shift,math.min(col,maxcol)})
    end
  end
  -- Ghostty sends shifted function keys. Some terminals/tmux expose F13-F23 instead.
  local function bind(modes,number,rhs,desc,remap)
    for _,key in ipairs({'<S-F'..number..'>','<F'..(number+12)..'>'}) do
      vim.keymap.set(modes,key,rhs,{desc=desc,silent=true,remap=remap or false})
    end
  end
  bind('n',1,'"+yy','Copy line')
  bind('i',1,'<C-o>"+yy','Copy line')
  bind({'x','s'},1,copy_selection,'Copy selection')
  bind('n',2,'"+dd','Cut line')
  bind('i',2,'<C-o>"+dd','Cut line')
  bind('x',2,'"+d','Cut selection')
  bind('s',2,'<C-g>"+d','Cut selection')
  bind('n',3,'u','Undo')
  bind('i',3,'<C-o>u','Undo')
  bind('x',3,'<Esc>u','Undo')
  bind('s',3,function() vim.cmd('normal! '..vim.keycode('<Esc>')); vim.cmd('undo') end,'Undo')
  bind('n',4,'<C-r>','Redo')
  bind('i',4,'<C-o><C-r>','Redo')
  bind('x',4,'<Esc><C-r>','Redo')
  bind('s',4,function() vim.cmd('normal! '..vim.keycode('<Esc>')); vim.cmd('redo') end,'Redo')
  bind('n',5,'ggVG<C-g>','Select all')
  bind({'i','x'},5,'<Esc>ggVG<C-g>','Select all')
  bind('s',5,function() vim.cmd('normal! '..vim.keycode('<Esc>ggVG<C-g>')) end,'Select all')
  bind({'n','i','x','s'},6,save,'Save file')
  bind({'n','i'},7,comment_line,'Toggle line comment')
  bind('x',7,'gc','Toggle selection comment',true)
  bind('s',7,'<C-g>gc','Toggle selection comment',true)
  for i,op in ipairs({'up','down','dupup','dupdown'}) do
    bind({'n','i','x','s'},7+i,function() edit_lines(op) end,
      ({up='Move line up',down='Move line down',dupup='Duplicate above',dupdown='Duplicate below'})[op])
  end
end
-- END mac-style editing
