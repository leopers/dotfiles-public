local M={}
local states={}
local function warn(s) vim.notify(s,vim.log.levels.WARN) end
local function bridge(op,path,request)
  local python=vim.g.nvim_notebook_python or vim.fn.stdpath('data')..'/python-host/bin/python'
  local helper=vim.g.nvim_notebook_bridge or vim.fn.stdpath('config')..'/lua/config/notebook_bridge.py'
  local r=vim.system({python,helper,op,path},{text=true,stdin=request and vim.json.encode(request) or nil}):wait()
  if r.code~=0 then error(vim.trim(r.stderr or 'Notebook conversion failed.')) end
  return vim.json.decode(r.stdout)
end
local function marker(s)
  local kind,id=s:match('^# %%%% %[(%a+)%] @([%w_%-]+)$')
  if not kind then kind=s:match('^# %%%% %[(%a+)%]$') end
  if kind=='code' or kind=='markdown' or kind=='raw' then return kind,id end
end
local function id()
  return vim.fn.sha256(tostring(vim.uv.hrtime())..':'..tostring(math.random())):sub(1,16)
end
local function cells(buf)
  local lines=vim.api.nvim_buf_get_lines(buf,0,-1,false)
  local result={}
  for i,line in ipairs(lines) do
    local kind,key=marker(line)
    if kind then
      if #result>0 then result[#result].last=i-1 end
      table.insert(result,{kind=kind,id=key,header=i,first=i+1,last=#lines})
    end
  end
  return result,lines
end
local function current_cell()
  local all,lines=cells(vim.api.nvim_get_current_buf())
  local row=vim.api.nvim_win_get_cursor(0)[1]
  for _,c in ipairs(all) do if c.header<=row and row<=c.last then return c,lines end end
end
local function load(buf)
  local path=vim.api.nvim_buf_get_name(buf)
  local result=bridge('read',path)
  states[buf]={path=path,digest=result.digest,ids=result.ids,kernel=result.kernel,runs={}}
  vim.bo[buf].swapfile=false
  vim.bo[buf].undofile=false
  vim.bo[buf].modifiable=true
  vim.api.nvim_buf_set_lines(buf,0,-1,false,result.lines)
  vim.bo[buf].modified=false
  vim.bo[buf].filetype='python'
  local function write(e)
    local state=assert(states[buf],'Notebook state missing; reopen the file.')
    assert(vim.api.nvim_buf_get_name(buf)==state.path,'Notebook renamed; reopen before saving.')
    assert(vim.fn.fnamemodify(e.match,':p')==state.path,'Use Notebook: New Python notebook for a new file; alternate-path writes are not supported.')
    local value=bridge('write',state.path,{digest=state.digest,ids=state.ids,
      lines=vim.api.nvim_buf_get_lines(buf,0,-1,false),outputs=state.export or vim.empty_dict()})
    state.digest=value.digest;state.ids=value.ids
    for _,h in ipairs(value.headers) do
      if vim.api.nvim_buf_get_lines(buf,h.row,h.row+1,false)[1]~=h.line then
        vim.api.nvim_buf_set_lines(buf,h.row,h.row+1,false,{h.line})
      end
    end
    vim.bo[buf].modified=false
    state.saved=value.saved
    vim.notify('Notebook saved'..(value.saved>0 and (' · '..value.saved..' outputs') or ''))
  end
  vim.api.nvim_clear_autocmds({buffer=buf,group='NvimDevNotebookWrite'})
  vim.api.nvim_create_autocmd('BufWriteCmd',{buffer=buf,group='NvimDevNotebookWrite',callback=write})
  vim.api.nvim_create_autocmd({'FileWriteCmd','FileAppendCmd'},{buffer=buf,group='NvimDevNotebookWrite',callback=function() error('Partial or alternate-path notebook writes are not supported.') end})
end
function M.is_notebook(buf) return states[buf or vim.api.nvim_get_current_buf()]~=nil end
function M.setup()
  vim.api.nvim_create_augroup('NvimDevNotebookWrite',{clear=true})
  local g=vim.api.nvim_create_augroup('NvimDevNotebooks',{clear=true})
  vim.api.nvim_create_autocmd({'BufReadCmd','BufNewFile'},{group=g,pattern='*.ipynb',callback=function(e)
    local ok,err=pcall(load,e.buf)
    if not ok then
      vim.bo[e.buf].modifiable=false;vim.bo[e.buf].readonly=true
      vim.api.nvim_create_autocmd('BufWriteCmd',{buffer=e.buf,group='NvimDevNotebookWrite',callback=function() error('Notebook failed to load; refusing to overwrite it.') end})
      error(err)
    end
  end})
  vim.api.nvim_create_autocmd('BufWipeout',{group=g,callback=function(e) states[e.buf]=nil end})
end
function M.new()
  vim.ui.input({prompt='New Python notebook: ',default=vim.fn.getcwd()..'/experiment.ipynb',completion='file'},function(path)
    if not path or path=='' then return end
    if not path:match('%.ipynb$') then path=path..'.ipynb' end
    if vim.uv.fs_stat(path) then warn('File already exists; open it instead.');return end
    vim.cmd.edit(vim.fn.fnameescape(path))
  end)
end
function M.insert(kind)
  if not M.is_notebook() then warn('Open a notebook first.');return end
  local c=current_cell()
  if not c then warn('Place the cursor in a notebook cell.');return end
  vim.api.nvim_buf_set_lines(0,c.last,c.last,false,{'# %% ['..kind..'] @'..id(),kind=='code' and '' or '# '})
  vim.api.nvim_win_set_cursor(0,{c.last+2,kind=='code' and 0 or 2})
end
local function choose_kernel(callback)
  if vim.fn.exists(':MoltenInit')~=2 then warn('Molten is not available.');return end
  local kernels=vim.fn.MoltenRunningKernels(true)
  if #kernels==0 then warn('Start a Python kernel first.');return end
  if #kernels==1 then callback(kernels[1])
  else vim.ui.select(kernels,{prompt='Choose running Python kernel'},callback) end
end
local function kernel_snapshot(kernel)
  local path=vim.fn.tempname()..'.json'
  local ok,value=pcall(function()
    vim.cmd.MoltenSave({args={path,kernel}})
    return vim.json.decode(table.concat(vim.fn.readfile(path),'\n'))
  end)
  vim.fn.delete(path)
  if not ok then error(value) end
  return value.cells or {}
end
local function exact_span(entry,cell,last)
  local s=entry.span
  return s.begin.lineno==cell.first-1 and s.begin.colno==0
    and s['end'].lineno==cell.last-1 and s['end'].colno==#last
end
local function cell_text(c,lines)
  return table.concat(vim.list_slice(lines,c.first,c.last),'\n')
end
function M.run_cell()
  local buf=vim.api.nvim_get_current_buf()
  local state=states[buf];if not state then return end
  local c,lines=current_cell()
  if not c or c.kind~='code' then warn('Markdown/raw cells are not executable.');return end
  if c.first>c.last or cell_text(c,lines):match('^%s*$') then warn('This code cell is empty.');return end
  if not c.id then
    c.id=id()
    vim.api.nvim_buf_set_lines(buf,c.header-1,c.header,false,{'# %% [code] @'..c.id})
  end
  choose_kernel(function(kernel)
    if not kernel or vim.api.nvim_get_current_buf()~=buf then return end
    local fresh,ls=current_cell()
    if not fresh or fresh.id~=c.id then warn('Cell changed; run it again.');return end
    local previous
    local ok,snapshot=pcall(kernel_snapshot,kernel)
    if not ok then warn(tostring(snapshot));return end
    for _,entry in ipairs(snapshot) do
      -- Do not enqueue while another cell is running: protect output identity.
      if entry.status==0 or entry.status==1 then warn('Wait until the kernel finishes the previous cell.');return end
      if exact_span(entry,fresh,ls[fresh.last]) then previous=entry.execution_count end
    end
    state.runs[c.id]={source=cell_text(fresh,ls),kernel=kernel,previous=previous}
    if vim.api.nvim_win_get_cursor(0)[1]==fresh.header then vim.api.nvim_win_set_cursor(0,{fresh.first,0}) end
    vim.fn.MoltenEvaluateRange(kernel,fresh.first,fresh.last,1,#ls[fresh.last]+1)
  end)
end
function M.save_outputs()
  local buf=vim.api.nvim_get_current_buf()
  local state=states[buf];if not state then warn('Open a notebook first.');return end
  choose_kernel(function(kernel)
    if not kernel or vim.api.nvim_get_current_buf()~=buf then return end
    local ok,snapshot=pcall(kernel_snapshot,kernel)
    if not ok then warn(tostring(snapshot));return end
    local all,lines=cells(buf)
    local exports={}
    for _,c in ipairs(all) do
      local run=state.runs[c.id or '']
      if run and run.kernel==kernel and c.kind=='code' and c.first<=c.last and run.source==cell_text(c,lines) then
        for _,entry in ipairs(snapshot) do
          if exact_span(entry,c,lines[c.last]) and entry.status==2 and entry.success
             and type(entry.execution_count)=='number' and entry.execution_count~=run.previous then
            local outputs={}
            for _,chunk in ipairs(entry.chunks or {}) do
              table.insert(outputs,{output_type='display_data',data=chunk.data,metadata=chunk.metadata})
            end
            exports[c.id]={source=run.source,execution_count=entry.execution_count,outputs=outputs}
          end
        end
      end
    end
    if not next(exports) then warn('No completed, unchanged, successful notebook cells to export. Run a cell first.');return end
    state.export=exports
    local saved,e=pcall(vim.cmd,'write')
    state.export=nil
    if not saved then warn(tostring(e)) end
  end)
end
function M.start_kernel()
  local state=states[vim.api.nvim_get_current_buf()]
  if not state then vim.cmd('MoltenInit nvim-dev-science');return end
  if #vim.fn.MoltenRunningKernels(true)>0 then warn('A kernel is already attached.');return end
  if state.kernel~='' and vim.tbl_contains(vim.fn.MoltenAvailableKernels(),state.kernel) then
    vim.cmd.MoltenInit({args={state.kernel}})
  else vim.cmd('MoltenInit') end
end
return M
