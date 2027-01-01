local M = {}
local scratch, pending = {}, {}
local function warn(s) vim.notify(s, vim.log.levels.WARN) end

-- Runs inside the existing IPython kernel, in a separate exec namespace.
-- Only bounded previews are collected; never pickle or copy full arrays.
local inspector = [==[
import json, os, sys, itertools, types
from pathlib import Path

def short(v):
    t = type(v)
    if t is str:
        return repr(v[:120]) + ('…' if len(v) > 120 else '')
    if t is bytes:
        return repr(v[:60]) + ('…' if len(v) > 60 else '')
    if t in (int, float, complex, bool, type(None)):
        try: return str(v)[:120]
        except ValueError: return '<large integer>'
    return '<' + t.__name__ + '>'

def describe(name, v):
    t = type(v)
    n = t.__name__
    summary, preview = '', ''
    np, pd = sys.modules.get('numpy'), sys.modules.get('pandas')
    if np is not None and t is np.ndarray:
        summary = f'shape={v.shape}  dtype={v.dtype}'
        if v.dtype.hasobject:
            preview = '\n'.join(short(x) for x in v.flat[:12])
        else:
            preview = np.array2string(v.flat[:24], precision=5, threshold=24, max_line_width=85)
        if v.size > 24: preview += '\n… preview of first elements only'
    elif pd is not None and t in (pd.DataFrame, pd.Series):
        summary = f'shape={v.shape}'
        if t is pd.DataFrame:
            preview = v.iloc[:8, :8].to_string(max_colwidth=24)
        else:
            preview = v.iloc[:12].to_string()
        preview += '\n… bounded preview'
    elif t in (list, tuple, set, frozenset):
        summary = f'len={len(v)}'
        preview = '\n'.join(short(x) for x in itertools.islice(v, 20))
        if len(v)>20: preview += '\n…'
    elif t is dict:
        summary = f'len={len(v)}'
        preview = '\n'.join(short(k)+': '+short(x) for k,x in itertools.islice(v.items(),20))
        if len(v)>20: preview += '\n…'
    else:
        summary = short(v)
        preview = summary
    return dict(name=name, type=n, summary=summary[:240], preview=preview[:4000])

def main():
    namespace = get_ipython().user_ns
    rows = []
    ignored = {'In','Out','exit','quit','get_ipython','open'}
    for name in sorted(namespace):
        if name.startswith('_') or name in ignored: continue
        v = namespace[name]
        if isinstance(v, (types.ModuleType, types.FunctionType, types.BuiltinFunctionType, type)): continue
        try: rows.append(describe(name,v))
        except Exception as e:
            rows.append(dict(name=name,type=type(v).__name__,summary='Preview unavailable',preview=type(e).__name__))
        if len(rows)>=150: break
    dest=Path(result_path)
    temp=dest.with_suffix('.tmp')
    temp.write_text(json.dumps(rows,ensure_ascii=True),encoding='utf-8')
    os.replace(temp,dest)

main()
]==]

local function hex(s)
  return (s:gsub('.',function(c) return string.format('%02x',string.byte(c)) end))
end
local function payload(path)
  -- Hex encoding keeps paths and Python source out of Ex syntax.
  return "exec(bytes.fromhex('"..hex(inspector).."').decode(), {'get_ipython': get_ipython, 'result_path': bytes.fromhex('"..hex(path).."').decode()})"
end
local function kernel_list()
  return vim.fn.MoltenRunningKernels(true)
end
local function contains(list, item) return vim.tbl_contains(list,item) end

-- Keep this private, unlisted buffer loaded while the kernel exists. Molten
-- 1.9.2 deinitializes a shared kernel when ANY attached buffer is unloaded.
-- The visible explorer is a DIFFERENT, unattached buffer and can close safely.
local function submit(kernel,path)
  local buf=scratch[kernel]
  if not buf or not vim.api.nvim_buf_is_valid(buf) then
    buf=vim.api.nvim_create_buf(false,true)
    vim.bo[buf].bufhidden='hide'
    vim.bo[buf].swapfile=false
    scratch[kernel]=buf
  end
  local code=payload(path)
  vim.api.nvim_buf_call(buf,function()
    if not contains(kernel_list(),kernel) then
      vim.cmd.MoltenInit({args={'shared',kernel}})
      assert(contains(kernel_list(),kernel),'Could not attach to the existing kernel')
    end
    -- Append instead of rewriting previously evaluated spans; Molten queues
    -- requests and may still be consuming the previous request's idle event.
    local line=vim.api.nvim_buf_line_count(buf)
    if line==1 and vim.api.nvim_buf_get_lines(buf,0,1,false)[1]=='' then
      vim.api.nvim_buf_set_lines(buf,0,1,false,{code})
    else
      vim.api.nvim_buf_set_lines(buf,-1,-1,false,{code})
      line=line+1
    end
    vim.fn.MoltenEvaluateRange(kernel,line,line,1,#code+1)
  end)
end

local function request(kernel, callback)
  if pending[kernel] then warn('Variable inspection already pending.');return end
  local dir=vim.fn.tempname()
  local ok,err=vim.uv.fs_mkdir(dir,448)
  if not ok then warn('Could not create private temporary directory: '..tostring(err));return end
  local path=dir..'/variables.json'
  pending[kernel]=true
  local function cleanup()
    pending[kernel]=nil
    vim.fn.delete(dir,'rf')
  end
  local success,e=pcall(submit,kernel,path)
  if not success then cleanup();warn(tostring(e));return end
  local start=vim.uv.hrtime()
  local function poll()
    if vim.uv.fs_stat(path) then
      local success, rows=pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(path),'\n'))
      end)
      cleanup()
      if not success or type(rows)~='table' then warn('Could not read the kernel preview.');return end
      callback(rows)
    elseif (vim.uv.hrtime()-start)/1e9>30 then
      cleanup();warn('Variable inspection timed out; wait for the kernel to finish and try again.')
    else
      vim.defer_fn(poll,120)
    end
  end
  vim.defer_fn(poll,120)
end

local function preview(item)
  local lines={item.name..'  ·  '..item.type,item.summary,'', 'Preview'}
  for _,line in ipairs(vim.split(item.preview or '', '\n',{plain=true})) do
    table.insert(lines,(line:gsub('%z','?'):gsub('\r','')))
  end
  local buf=vim.api.nvim_create_buf(false,true)
  vim.bo[buf].bufhidden='wipe'
  vim.api.nvim_buf_set_lines(buf,0,-1,false,lines)
  vim.bo[buf].modifiable=false
  local width=math.max(1,math.min(100,vim.o.columns-6))
  local height=math.max(1,math.min(#lines+1,vim.o.lines-7,24))
  local win=vim.api.nvim_open_win(buf,true,{relative='editor',width=width,height=height,
    row=math.max(0,math.floor((vim.o.lines-height)/2)-1),
    col=math.max(0,math.floor((vim.o.columns-width)/2)),style='minimal',border='rounded',title=' Variable preview '})
  vim.wo[win].wrap=true
  vim.wo[win].cursorline=false
  for _,key in ipairs({'q','<Esc>'}) do
    vim.keymap.set('n',key,function() if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win,true) end end,{buffer=buf,silent=true})
  end
end

function M.open()
  if vim.bo.filetype~='python' or vim.bo.buftype~='' then warn('Focus a Python source file first.');return end
  if vim.fn.exists(':MoltenInit')~=2 then warn('Molten is not available.');return end
  local source=vim.api.nvim_get_current_buf()
  local kernels=kernel_list()
  if #kernels==0 then warn('Start a Python kernel first.');return end
  local function inspect(kernel)
    if not kernel or not vim.api.nvim_buf_is_valid(source) then return end
    if vim.api.nvim_get_current_buf()~=source or not contains(kernel_list(),kernel) then warn('Return to the Python source and try again.');return end
    request(kernel,function(rows)
      if #rows==0 then vim.notify('No user variables. Run a Python cell first.');return end
      if vim.api.nvim_get_current_buf()~=source then warn('Inspection completed. Return to the source and reopen the explorer.');return end
      vim.ui.select(rows,{prompt='Variables · '..kernel,format_item=function(item)
        return item.name..'  ['..item.type..']  '..item.summary
      end},function(item) if item then preview(item) end end)
    end)
  end
  if #kernels==1 then inspect(kernels[1])
  else vim.ui.select(kernels,{prompt='Choose running Python kernel'},inspect) end
end

-- The headless integration check exercises the actual request path.
M._request=request
return M
