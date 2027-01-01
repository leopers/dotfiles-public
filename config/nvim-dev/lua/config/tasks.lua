local M = {}
local active, last, output
local function warn(s) vim.notify(s, vim.log.levels.WARN) end
local function exists(p) return vim.uv.fs_stat(p) ~= nil end
local function executable(p) return vim.fn.executable(p) == 1 end
local markers = {
  python = { 'pyrightconfig.json', 'pyproject.toml', 'uv.lock', 'setup.py', 'setup.cfg', 'pytest.ini', 'requirements.txt' },
  c = { 'CMakeLists.txt' }, cpp = { 'CMakeLists.txt' },
  java = { 'pom.xml', 'mvnw', 'settings.gradle', 'settings.gradle.kts', 'build.gradle', 'build.gradle.kts', 'gradlew' },
}
function M.context(file, ft)
  if file == '' or not markers[ft] then return nil end
  local root = vim.fs.root(file, markers[ft]) or vim.fs.root(file, '.git') or vim.fs.dirname(file)
  if ft == 'c' or ft == 'cpp' then
    local git = vim.fs.root(file, '.git')
    if git and exists(git..'/CMakeLists.txt') then root=git end
  end
  if ft == 'python' or ft == 'c' or ft == 'cpp' then root = vim.uv.fs_realpath(root) or root end
  return { file = file, ft = ft, root = root }
end
-- A bare .venv is not a project-root marker: a Desktop/home environment
-- must not capture every independent project beneath it.
local function readable(path)
  local fd = vim.uv.fs_open(path, 'r', 0)
  if not fd then return false end
  vim.uv.fs_close(fd)
  return true
end
local function valid_venv(root)
  return executable(root..'/bin/python') and readable(root..'/pyvenv.cfg')
end
local function auto_python(c)
  local localenv = c.root..'/.venv'
  if exists(localenv) then
    if valid_venv(localenv) then return localenv..'/bin/python' end
    return nil, 'Project .venv is broken or unreadable: '..localenv
  end
  if exists(c.root..'/uv.lock') then return nil, 'Run uv sync first: project .venv is missing.' end
  if vim.env.VIRTUAL_ENV and vim.env.VIRTUAL_ENV ~= '' then
    if valid_venv(vim.env.VIRTUAL_ENV) then return vim.env.VIRTUAL_ENV..'/bin/python' end
    return nil, 'Activated virtual environment is unreadable: '..vim.env.VIRTUAL_ENV..'. Deactivate it and restart Neovim.'
  end
  -- A PATH entry can point to a venv even without VIRTUAL_ENV. Don't use
  -- such an interpreter if Python cannot read its pyvenv.cfg at startup.
  for _, dir in ipairs(vim.split(vim.env.PATH or '', ':', { plain = true, trimempty = true })) do
    local p = dir..'/python3'
    if executable(p) then
      local cfg = vim.fs.dirname(vim.fs.dirname(p))..'/pyvenv.cfg'
      local stat, _, code = vim.uv.fs_stat(cfg)
      if (not stat and code == 'ENOENT') or readable(cfg) then return p end
    end
  end
  return nil, 'No usable Python 3 interpreter found on PATH.'
end
-- BEGIN project Python interpreter selection
local function selection_file(root)
  return vim.fn.stdpath('state')..'/python-interpreters/'..vim.fn.sha256(root)
end
function M.python_selected(root)
  local file = selection_file(root)
  if not exists(file) then return nil end
  local ok, lines = pcall(vim.fn.readfile, file)
  if not ok or #lines ~= 1 or lines[1] == '' then return nil, 'Cannot read saved interpreter choice.' end
  return lines[1]
end
local function valid_python(path)
  if type(path) ~= 'string' or path:sub(1,1) ~= '/' or not executable(path) then return false end
  -- Keep the venv symlink path; realpath would bypass its pyvenv.cfg.
  local cfg = vim.fs.dirname(vim.fs.dirname(path))..'/pyvenv.cfg'
  local stat, _, code = vim.uv.fs_stat(cfg)
  return (not stat and code == 'ENOENT') or readable(cfg)
end
function M.python(c)
  local selected, err = M.python_selected(c.root)
  if err then return nil, err end
  if selected then
    if valid_python(selected) then return selected end
    return nil, 'Selected interpreter is unavailable: '..selected..'. Choose another interpreter or Automatic.'
  end
  return auto_python(c)
end
function M.refresh_python(root)
  local exe, err = M.python({root=root,ft='python'})
  for _, client in ipairs(vim.lsp.get_clients({name='pyright'})) do
    if client.config.root_dir == root then
      local settings = vim.deepcopy(client.settings or client.config.settings or {})
      settings.python = settings.python or {}
      settings.python.pythonPath = exe
      client.settings = settings
      client.config.settings = settings
      client:notify('workspace/didChangeConfiguration', {settings=settings})
    end
  end
  if not exe then warn(err) end
end
function M.set_python(root, path)
  if path and not valid_python(path) then return nil, 'Interpreter is not executable or its environment is unreadable.' end
  local file = selection_file(root)
  if path then
    local ok, err = pcall(function()
      vim.fn.mkdir(vim.fs.dirname(file),'p',448)
      assert(vim.fn.writefile({path},file,'s') == 0,'Cannot save interpreter choice')
    end)
    if not ok then return nil, tostring(err) end
  elseif exists(file) and vim.fn.delete(file) ~= 0 then return nil,'Cannot reset saved choice.' end
  M.refresh_python(root)
  return true
end
-- END project Python interpreter selection

-- BEGIN native toolchain management
local profiles={Debug=true,Release=true,RelWithDebInfo=true}
local c_stds={project=true,c17=true,c23=true}
local cpp_stds={project=true,['c++17']=true,['c++20']=true,['c++23']=true}
local sanitizers={off=true,address=true,undefined=true,both=true}
local function native_state(root)
  return vim.fn.stdpath('state')..'/native-toolchains/'..vim.fn.sha256(root)..'.json'
end
local function read_json(path)
  local ok,lines=pcall(vim.fn.readfile,path)
  if not ok then return nil end
  local parsed,value=pcall(vim.json.decode,table.concat(lines,'\n'))
  return parsed and type(value)=='table' and value or nil
end
local function write_json(path,value)
  vim.fn.mkdir(vim.fs.dirname(path),'p',448)
  assert(vim.fn.writefile({vim.json.encode(value)},path,'s')==0,'Cannot save '..path)
end
local function default_native()
  local cc=vim.fn.exepath('clang');local cxx=vim.fn.exepath('clang++')
  return {cc=cc~='' and cc or '/usr/bin/clang',cxx=cxx~='' and cxx or '/usr/bin/clang++',
    profile='Debug',cstd='project',cppstd='project',sanitizer='off'}
end
local function valid_native(s)
  return type(s)=='table' and type(s.cc)=='string' and s.cc:sub(1,1)=='/'
    and type(s.cxx)=='string' and s.cxx:sub(1,1)=='/'
    and profiles[s.profile] and c_stds[s.cstd] and cpp_stds[s.cppstd] and sanitizers[s.sanitizer]
end
function M.native_settings(root)
  local path=native_state(root)
  if not exists(path) then return default_native() end
  local s=read_json(path)
  if not valid_native(s) then return nil,'Invalid saved toolchain; use C/C++: Reset toolchain.' end
  return s
end
function M.native_build_dir(c,s)
  s=s or M.native_settings(c.root)
  if not s then return nil end
  local key=vim.fn.sha256(vim.json.encode({s.cc,s.cxx,s.profile,s.cstd,s.cppstd,s.sanitizer})):sub(1,12)
  return c.root..'/build/nvim-dev/'..s.profile..'-'..key
end
local function sanitizer_flags(s)
  if s.sanitizer=='off' then return {} end
  local name=s.sanitizer=='both' and 'address,undefined' or s.sanitizer
  return {'-fsanitize='..name,'-fno-omit-frame-pointer'}
end
local function native_standard(c,s)
  if c.ft=='c' then return s.cstd=='project' and 'c17' or s.cstd end
  return s.cppstd=='project' and 'c++20' or s.cppstd
end
function M.native_compile(c,debug)
  local s,err=M.native_settings(c.root);if not s then return nil,err end
  local compiler=c.ft=='c' and s.cc or s.cxx
  if not executable(compiler) then return nil,'Selected compiler not executable: '..compiler end
  local profile=debug and 'Debug' or s.profile
  local flags=profile=='Debug' and {'-g','-O0'} or
    (profile=='Release' and {'-O3','-DNDEBUG'} or {'-g','-O2','-DNDEBUG'})
  local dir=M.native_build_dir(c,s)..'/standalone/'..vim.fn.sha256(c.file):sub(1,16)..(debug and '-debug' or '')
  local program=dir..'/program'
  local argv={compiler,'-std='..native_standard(c,s),'-Wall','-Wextra'}
  vim.list_extend(argv,flags);vim.list_extend(argv,sanitizer_flags(s))
  vim.list_extend(argv,{c.file,'-o',program})
  return {argv=argv,dir=dir,program=program}
end
function M.native_sync_db(c)
  if exists(c.root..'/CMakeLists.txt') then return end
  -- Respect an existing externally managed compilation database or flags file.
  if exists(c.root..'/compile_commands.json') then return c.root end
  if exists(c.root..'/compile_flags.txt') then return nil end
  local s=M.native_settings(c.root);if not s then return end
  local dir=vim.fn.stdpath('state')..'/native-compilation-db/'..vim.fn.sha256(M.native_build_dir(c,s))
  local path=dir..'/compile_commands.json'
  local entries=read_json(path) or {}
  local byfile={}
  for _,item in ipairs(entries) do if type(item)=='table' and item.file then byfile[item.file]=item end end
  local function add(item)
    local p=M.native_compile(item,false);if not p then return end
    byfile[item.file]={directory=item.root,file=item.file,arguments=p.argv}
  end
  if c.file and c.file~='' and (c.ft=='c' or c.ft=='cpp') then add(c) end
  for _,buf in ipairs(vim.api.nvim_list_bufs()) do
    local ft=vim.bo[buf].filetype
    if ft=='c' or ft=='cpp' then
      local item=M.context(vim.api.nvim_buf_get_name(buf),ft)
      if item and item.root==c.root then add(item) end
    end
  end
  local out={}
  for _,item in pairs(byfile) do table.insert(out,item) end
  table.sort(out,function(a,b)return a.file<b.file end)
  local ok,err=pcall(write_json,path,out)
  if not ok then warn(tostring(err));return end
  return dir
end
function M.native_clangd_dir(root)
  local c={root=root}
  if exists(root..'/CMakeLists.txt') then
    local dir=M.native_build_dir(c)
    if dir and exists(dir..'/compile_commands.json') then return dir end
    return nil
  end
  return M.native_sync_db(c)
end
function M.refresh_clangd(root)
  for _,client in ipairs(vim.lsp.get_clients({name='clangd'})) do
    if client.config.root_dir==root then
      local old_id=client.id
      local config=vim.deepcopy(client.config)
      local buffers=vim.lsp.get_buffers_by_client_id(old_id)
      client:stop()
      for _,buf in ipairs(buffers) do
        if vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_is_loaded(buf) then
          vim.lsp.start(config,{bufnr=buf,reuse_client=function(other,cfg)
            return other.id~=old_id and other.name==cfg.name and other.config.root_dir==cfg.root_dir
          end})
        end
      end
    end
  end
end
function M.set_native(root,s)
  if not valid_native(s) then return nil,'Invalid toolchain settings.' end
  local ok,err=pcall(write_json,native_state(root),s)
  if not ok then return nil,tostring(err) end
  if last and last.native_root==root then last=nil end
  M.refresh_clangd(root)
  return true
end
function M.native_plan(c,what,target)
  local s,err=M.native_settings(c.root);if not s then return nil,err end
  local r=c.root
  local build=M.native_build_dir(c,s)
  local cmake=exists(r..'/CMakeLists.txt')
  local function job(label,argv)
    return {cwd=r,label=label,argv=argv,native_root=r}
  end
  if not cmake then
    if what~='run' and what~='build' then return nil,'No CMakeLists.txt found. Use Run current file.' end
    local p;p,err=M.native_compile(c,false);if not p then return nil,err end
    local code=what=='run' and 'program="$1"; dir="$2"; shift 2; mkdir -p "$dir" && "$@" && exec "$program"'
      or 'shift; dir="$1"; shift; mkdir -p "$dir" && "$@"'
    local args={'/bin/sh','-c',code,'nvim-native',p.program,p.dir}
    vim.list_extend(args,p.argv)
    return job(what=='run' and 'Compile and run '..c.ft or 'Compile '..c.ft,args)
  end
  if what=='run' then return nil,'CMake project: build a target, then run an executable.' end
  if what=='configure' then
    if not executable(s.cc) or not executable(s.cxx) then return nil,'Selected C/C++ compiler pair is unavailable.' end
    local args={'cmake','-S',r,'-B',build,'-DCMAKE_BUILD_TYPE='..s.profile,
      '-DCMAKE_EXPORT_COMPILE_COMMANDS=ON','-DCMAKE_C_COMPILER='..s.cc,'-DCMAKE_CXX_COMPILER='..s.cxx}
    if s.cstd~='project' then table.insert(args,'-DCMAKE_C_STANDARD='..s.cstd:sub(2)) end
    if s.cppstd~='project' then table.insert(args,'-DCMAKE_CXX_STANDARD='..s.cppstd:sub(4)) end
    local san=table.concat(sanitizer_flags(s),' ')
    if san~='' then
      for _,key in ipairs({'C_FLAGS_INIT','CXX_FLAGS_INIT','EXE_LINKER_FLAGS_INIT','SHARED_LINKER_FLAGS_INIT'}) do
        table.insert(args,'-DCMAKE_'..key..'='..san)
      end
    end
    local t=job('Configure CMake ('..s.profile..')',args)
    t.prepare=function()
      local query=build..'/.cmake/api/v1/query'
      vim.fn.mkdir(query,'p')
      local file=query..'/codemodel-v2'
      if not exists(file) then assert(vim.fn.writefile({},file)==0,'Cannot create CMake File API query') end
    end
    t.on_success=function() M.refresh_clangd(r) end
    return t
  end
  if not exists(build..'/CMakeCache.txt') then return nil,'Configure selected toolchain/profile first: '..build end
  if what=='build' then
    local args={'cmake','--build',build,'--config',s.profile,'--parallel'}
    if target then
      if target:sub(1,1)=='-' then return nil,'Invalid CMake target.' end
      vim.list_extend(args,{'--target',target})
    end
    return job(target and 'Build '..target or 'Build CMake project',args)
  end
  if what=='test' then return job('CTest',{'ctest','--test-dir',build,'-C',s.profile,'--output-on-failure'}) end
  return nil,'Use Test project for CTest.'
end
function M.native_targets(c)
  local s=M.native_settings(c.root);if not s then return {} end
  local build=M.native_build_dir(c,s)
  local reply=build..'/.cmake/api/v1/reply'
  local indexes=vim.fn.glob(reply..'/index-*.json',false,true)
  table.sort(indexes)
  local index=indexes[#indexes] and read_json(indexes[#indexes])
  local function reply_json(name)
    if type(name)~='string' or vim.fs.basename(name)~=name then return nil end
    return read_json(reply..'/'..name)
  end
  local ref=index and index.reply and index.reply['codemodel-v2']
  local model=ref and reply_json(ref.jsonFile)
  if not model then return {} end
  local configs=model.configurations or {}
  local config
  for _,item in ipairs(configs) do if item.name==s.profile or item.name=='' then config=item;break end end
  config=config or configs[1]
  local result={}
  for _,target in ipairs(config and config.targets or {}) do
    local details=reply_json(target.jsonFile)
    if details and type(target.name)=='string' and target.name:sub(1,1)~='-' then
      local artifacts={}
      for _,artifact in ipairs(details.artifacts or {}) do
        if type(artifact.path)=='string' then
          table.insert(artifacts,artifact.path:sub(1,1)=='/' and artifact.path or build..'/'..artifact.path)
        end
      end
      table.insert(result,{name=target.name,kind=details.type,artifacts=artifacts})
    end
  end
  table.sort(result,function(a,b)return a.name<b.name end)
  return result
end
function M.pick_native_executable(c,callback)
  local build=M.native_build_dir(c)
  if not build then warn('Reset or select a toolchain first.');return end
  local choices={}
  for _,target in ipairs(M.native_targets(c)) do
    if target.kind=='EXECUTABLE' then
      for _,path in ipairs(target.artifacts) do
        local stat=vim.uv.fs_stat(path)
        if stat and stat.type=='file' and executable(path) then table.insert(choices,{name=target.name,path=path}) end
      end
    end
  end
  local function manual()
    vim.ui.input({prompt='Executable: ',default=build..'/',completion='file'},function(path)
      if not path or path=='' then return end
      path=vim.fn.fnamemodify(path,':p')
      local stat=vim.uv.fs_stat(path)
      if not stat or stat.type~='file' or not executable(path) then warn('Select an executable binary.');return end
      callback(path)
    end)
  end
  if #choices==0 then manual();return end
  table.insert(choices,{name='Enter executable path…'})
  vim.ui.select(choices,{prompt='Choose built executable',format_item=function(x)return x.path and x.name..' — '..x.path or x.name end},function(item)
    if item then if item.path then callback(item.path) else manual() end end
  end)
end
-- END native toolchain management

local function java_kind(r)
  if exists(r..'/mvnw') or exists(r..'/pom.xml') then return 'maven' end
  for _, name in ipairs({ 'gradlew', 'settings.gradle', 'settings.gradle.kts', 'build.gradle', 'build.gradle.kts' }) do
    if exists(r..'/'..name) then return 'gradle' end
  end
end
local function task(c, label, argv) return { cwd = c.root, label = label, argv = argv } end
function M.plan(c, what)
  local r, ft = c.root, c.ft
  if ft == 'python' then
    if what ~= 'run' and what ~= 'test' and what ~= 'test_file' then return nil, 'Python does not need a compilation step.' end
    local exe, err = M.python(c); if not exe then return nil, err end
    if what == 'run' then return task(c, 'Run Python file', { exe, '-u', c.file }) end
    local args = { exe, '-m', 'pytest' }
    if what == 'test_file' then table.insert(args, c.file) end
    return task(c, 'pytest', args)
  elseif ft == 'c' or ft == 'cpp' then
    return M.native_plan(c,what)
  elseif ft == 'java' then
    local kind = java_kind(r)
    if what == 'run' then
      if kind then return nil, 'Maven/Gradle projects: build or test; main-class launch is project-specific.' end
      return task(c, 'Run Java source file', { 'java', c.file })
    end
    if what ~= 'build' and what ~= 'test' then return nil, 'Use Build project or Test project for Java.' end
    if not kind then return nil, 'No Maven or Gradle project found.' end
    local tool = kind == 'maven' and 'mvn' or 'gradle'
    local wrapper = r..'/'..(kind == 'maven' and 'mvnw' or 'gradlew')
    local args
    if exists(wrapper) then args = { '/bin/sh', wrapper }
    elseif executable(tool) then args = { tool }
    else return nil, tool..' is not installed and there is no project wrapper.' end
    table.insert(args, what == 'test' and 'test' or (kind == 'maven' and 'package' or 'build'))
    return task(c, kind..' '..what, args)
  end
  return nil, 'No task available for this file type.'
end
local function current()
  if vim.bo.buftype ~= '' then return nil, 'Focus a source file first.' end
  local file, ft = vim.api.nvim_buf_get_name(0), vim.bo.filetype
  local c = M.context(file, ft)
  if not c then return nil, 'Open a Python, C, C++ or Java source file first.' end
  if vim.bo.modified then
    local ok, err = pcall(vim.cmd, 'update')
    if not ok then return nil, 'Save failed: '..tostring(err) end
  end
  if not exists(file) then return nil, 'Save the source file first.' end
  return c
end
local function output_window()
  if output and vim.api.nvim_buf_is_valid(output) then
    for _, win in ipairs(vim.fn.win_findbuf(output)) do
      if vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage() then return win end
    end
  end
end
local function style()
  vim.wo.number = false; vim.wo.relativenumber = false; vim.wo.signcolumn = 'no'; vim.wo.winfixheight = true
end
function M.show()
  if not output or not vim.api.nvim_buf_is_valid(output) then warn('No task output yet.'); return end
  local win = output_window()
  if win then vim.api.nvim_set_current_win(win)
  else vim.cmd('botright 14split'); vim.api.nvim_win_set_buf(0, output) end
  style()
end
function M.hide()
  local win = output_window()
  if win and #vim.api.nvim_tabpage_list_wins(0) > 1 then vim.api.nvim_win_hide(win) end
end
function M.stop()
  if active then vim.fn.jobstop(active) else warn('No task is running.') end
end
function M.launch(t)
  if active then warn('A task is running. Stop it or wait for completion.'); return end
  if not executable(t.argv[1]) then warn(t.argv[1]..' is not available on PATH.'); return end
  if t.prepare then
    local ok,err=pcall(t.prepare)
    if not ok then warn(tostring(err));return end
  end
  if not t.no_repeat then last = t end
  local origin=vim.api.nvim_get_current_win()
  local source=vim.bo.buftype==''
  local previous, win = output, output_window()
  if win then
    vim.api.nvim_set_current_win(win)
    vim.api.nvim_win_set_buf(win, vim.api.nvim_create_buf(false, false))
  else vim.cmd('botright 14new') end
  output = vim.api.nvim_get_current_buf()
  if previous and vim.api.nvim_buf_is_valid(previous) and previous ~= output then
    pcall(vim.api.nvim_buf_delete, previous, { force = true })
  end
  vim.bo.buflisted = false; vim.bo.bufhidden = 'hide'; style()
  local id = vim.fn.jobstart(t.argv, { term = true, cwd = t.cwd, on_exit = function(job, code)
    vim.schedule(function()
      if active == job then active = nil end
      vim.notify(t.label..': exit '..code, code == 0 and vim.log.levels.INFO or vim.log.levels.WARN)
      if code == 0 and t.on_success then
        local ok, err = pcall(t.on_success)
        if not ok then warn(tostring(err)) end
      end
    end)
  end })
  if id <= 0 then warn('Could not launch '..t.label); return end
  active = id
  vim.keymap.set('n', 'q', M.hide, { buffer = output, desc = 'Hide task output' })
  vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { buffer = output, desc = 'Leave terminal input' })
  vim.cmd('stopinsert')
  if t.keep_editor and source and vim.api.nvim_win_is_valid(origin) then
    vim.api.nvim_set_current_win(origin)
  end
end
-- BEGIN native build and run
local function run_target_state(root)
  return vim.fn.stdpath('state')..'/native-run-targets/'..vim.fn.sha256(root)..'.json'
end
local function cmake_context(c)
  return (c.ft=='c' or c.ft=='cpp') and exists(c.root..'/CMakeLists.txt')
end
local function native_run_workflow(c, select_only)
  if active then warn('A task is running. Stop it or wait for completion.');return end
  if not cmake_context(c) then warn('Open a C/C++ file in a CMake project.');return end
  local s,err=M.native_settings(c.root)
  if not s then warn(err);return end
  local build=M.native_build_dir(c,s)
  local function unchanged()
    if M.native_build_dir(c)~=build then
      warn('Toolchain changed. Start Build & Run again.');return false
    end
    return true
  end
  local function step(t,e,after)
    if not t then warn(e);return end
    t.no_repeat=true
    t.keep_editor=true
    local original=t.on_success
    t.on_success=function()
      if original then original() end
      if unchanged() and after then after() end
    end
    M.launch(t)
  end
  local function run_target(name)
    if not unchanged() then return end
    local t,e=M.native_plan(c,'build',name)
    step(t,e,function()
      local paths={}
      for _,target in ipairs(M.native_targets(c)) do
        if target.name==name and target.kind=='EXECUTABLE' then
          for _,path in ipairs(target.artifacts) do
            local stat=vim.uv.fs_stat(path)
            if stat and stat.type=='file' and executable(path) then table.insert(paths,path) end
          end
        end
      end
      local function run(path)
        if path and unchanged() then
          M.launch({cwd=c.root,label='Run '..name,argv={path},native_root=c.root,no_repeat=true,keep_editor=true})
        end
      end
      if #paths==0 then warn('Build succeeded but no executable artifact was found for '..name)
      elseif #paths==1 then run(paths[1])
      else vim.ui.select(paths,{prompt='Choose executable artifact'},run) end
    end)
  end
  local function choose()
    if not unchanged() then return end
    local choices={}
    for _,target in ipairs(M.native_targets(c)) do
      if target.kind=='EXECUTABLE' then table.insert(choices,target) end
    end
    if #choices==0 then warn('No executable CMake targets found.');return end
    local saved=read_json(run_target_state(c.root))
    local function use(item)
      if not item or not unchanged() then return end
      local ok,e=pcall(write_json,run_target_state(c.root),{target=item.name})
      if not ok then warn(tostring(e));return end
      if select_only or not saved or saved.target~=item.name then
        vim.notify('C/C++ run target: '..item.name)
      end
      if not select_only then
        last={native_root=c.root,workflow=function() native_run_workflow(c,false) end}
        run_target(item.name)
      end
    end
    if not select_only then
      for _,item in ipairs(choices) do
        if saved and saved.target==item.name then use(item);return end
      end
      if #choices==1 then use(choices[1]);return end
    end
    vim.ui.select(choices,{prompt='Choose CMake run target',format_item=function(x)
      return x.name..(saved and saved.target==x.name and ' (current)' or '')
    end},use)
  end
  -- Refresh target metadata explicitly for target selection, or when the cache
  -- or File API reply is missing. Normal CMake builds handle regeneration.
  if select_only or not exists(build..'/CMakeCache.txt') or #M.native_targets(c)==0 then
    local t,e=M.native_plan(c,'configure')
    step(t,e,choose)
  else
    choose()
  end
end
function M.build_and_run()
  local c,err=current();if not c then warn(err);return end
  if c.ft~='c' and c.ft~='cpp' then warn('Focus a C/C++ source file.');return end
  if cmake_context(c) then native_run_workflow(c,false)
  else
    local t,e=M.native_plan(c,'run')
    if not t then warn(e);return end
    t.keep_editor=true
    M.launch(t)
  end
end
function M.select_run_target()
  local c,err=current();if not c then warn(err);return end
  native_run_workflow(c,true)
end
-- END native build and run

function M.run(what)
  local c, err = current(); if not c then warn(err); return end
  if what=='run' and cmake_context(c) then native_run_workflow(c,false);return end
  local t; t, err = M.plan(c, what)
  if not t then warn(err); return end
  M.launch(t)
end
function M.repeat_last()
  if not last then warn('No previous task.'); return end
  if vim.bo.buftype == '' and vim.bo.modified then
    local ok, err = pcall(vim.cmd, 'update'); if not ok then warn(tostring(err)); return end
  end
  if last.workflow then last.workflow();return end
  M.launch(last)
end
function M.run_executable()
  local c, err = current(); if not c then warn(err); return end
  if (c.ft=='c' or c.ft=='cpp') and exists(c.root..'/CMakeLists.txt') then
    M.pick_native_executable(c,function(path) M.launch(task(c,'Run executable',{path})) end)
    return
  end
  vim.ui.input({ prompt = 'Executable: ', default = c.root..'/build/', completion = 'file' }, function(path)
    if not path or path == '' then return end
    path = vim.fn.fnamemodify(path, ':p')
    local stat = vim.uv.fs_stat(path)
    if not stat or stat.type ~= 'file' or not executable(path) then warn('Select an executable file.'); return end
    M.launch(task(c, 'Run executable', { path }))
  end)
end
-- BEGIN Python environment management
local function python_context()
  if vim.bo.buftype ~= '' or vim.bo.filetype ~= 'python' then
    warn('Focus a Python source file first.'); return
  end
  local name=vim.api.nvim_buf_get_name(0)
  local c=M.context(name,'python')
  if not c then warn('Save the Python file first.'); return end
  return c
end
local function choose_python(root,path)
  local ok,err=M.set_python(root,path)
  if not ok then warn(err);return end
  vim.notify('Python: '..(path or 'Automatic'))
end
function M.select_python()
  local c=python_context(); if not c then return end
  local current=M.python(c)
  local choices={{label='Automatic (project .venv → active venv → PATH)',automatic=true}}
  local seen={}
  local function add(p,label)
    if p and not seen[p] and valid_python(p) then
      seen[p]=true
      table.insert(choices,{path=p,label=(p==current and '● ' or '')..label..' — '..p})
    end
  end
  add(current,'Current interpreter')
  for _,name in ipairs({'.venv','venv','env'}) do add(c.root..'/'..name..'/bin/python',name) end
  if vim.env.VIRTUAL_ENV then add(vim.env.VIRTUAL_ENV..'/bin/python','Activated environment') end
  if vim.env.CONDA_PREFIX then add(vim.env.CONDA_PREFIX..'/bin/python','Activated conda environment') end
  for _, name in ipairs({'python3','python3.11','python3.12','python3.13','python3.14','python3.15'}) do
    for _,dir in ipairs(vim.split(vim.env.PATH or '',':',{plain=true,trimempty=true})) do
      add(dir..'/'..name,name)
    end
  end
  table.insert(choices,{custom=true,label='Enter another interpreter path…'})
  vim.ui.select(choices,{prompt='Python interpreter — '..vim.fs.basename(c.root),format_item=function(x)return x.label end},function(item)
    if not item then return end
    if item.custom then
      vim.ui.input({prompt='Absolute path to Python: ',default=c.root..'/.venv/bin/python',completion='file'},function(path)
        if path and path~='' then choose_python(c.root,vim.fn.fnamemodify(path,':p')) end
      end)
    else choose_python(c.root,item.path) end
  end)
end
local function env_task(c,label,args,on_success)
  M.launch({cwd=c.root,label=label,argv=args,on_success=on_success,no_repeat=true})
end
local function selected(c)
  local p,err=M.python(c)
  if not p then warn(err) end
  return p
end
local function isolated(p)
  return valid_python(p) and readable(vim.fs.dirname(vim.fs.dirname(p))..'/pyvenv.cfg')
end
function M.python_info()
  local c=python_context();if not c then return end
  local p=selected(c);if not p then return end
  env_task(c,'Python environment',{p,'-c','import sys; print(sys.version); print("Interpreter:",sys.executable); print("Environment:",sys.prefix); print("Base:",sys.base_prefix)'})
end
function M.create_python_env()
  local c=python_context();if not c then return end
  if exists(c.root..'/.venv') then warn('Project .venv already exists; choose it instead. Nothing replaced.');return end
  if exists(c.root..'/uv.lock') then warn('This is a uv project. Use Python: Sync locked dependencies instead.');return end
  if not executable('uv') then warn('uv is not installed. Install uv or create an environment manually.');return end
  vim.ui.input({prompt='Create '..c.root..'/.venv — installed Python version: ',default='3.12'},function(version)
    if not version or version=='' then return end
    if not version:match('^3%.%d+%.?%d*$') then warn('Enter a Python 3 version, e.g. 3.12.');return end
    if exists(c.root..'/.venv') then warn('.venv now exists; nothing replaced.');return end
    env_task(c,'Create project environment',{'uv','venv','--no-python-downloads','--python',version,c.root..'/.venv'},function()
      choose_python(c.root,c.root..'/.venv/bin/python')
    end)
  end)
end
function M.sync_python()
  local c=python_context();if not c then return end
  if not exists(c.root..'/uv.lock') then warn('No uv.lock in this project.');return end
  vim.ui.select({'Sync from uv.lock','Cancel'},{prompt='Install locked project dependencies (may update .venv)?'},function(item)
    if item~='Sync from uv.lock' then return end
    env_task(c,'uv sync (locked)',{'uv','sync','--locked','--no-python-downloads','--project',c.root},function()
      M.refresh_python(c.root)
    end)
  end)
end
function M.python_package(action)
  local c=python_context();if not c then return end
  if action=='add' then
    if not exists(c.root..'/pyproject.toml') then warn('No pyproject.toml; use Install package in a virtual environment.');return end
    vim.ui.input({prompt='Add project dependency (updates pyproject.toml and uv.lock): '},function(spec)
      spec=spec and vim.trim(spec)
      if not spec or spec=='' or spec:sub(1,1)=='-' then return end
      env_task(c,'uv add',{'uv','add','--no-python-downloads','--project',c.root,'--',spec},function() M.refresh_python(c.root) end)
    end)
    return
  end
  local p=selected(c);if not p then return end
  if action=='list' then
    local argv=executable('uv') and {'uv','pip','list','--python',p} or {p,'-m','pip','list'}
    env_task(c,'Installed Python packages',argv);return
  end
  if not isolated(p) then warn('Package installation requires a selected virtual environment; system Python is protected.');return end
  vim.ui.input({prompt='Install in '..p..' (one package spec): '},function(spec)
    spec=spec and vim.trim(spec)
    if not spec or spec=='' or spec:sub(1,1)=='-' then return end
    local args=executable('uv') and {'uv','pip','install','--python',p,'--',spec} or {p,'-m','pip','install','--',spec}
    env_task(c,'Install Python package',args,function() M.refresh_python(c.root) end)
  end)
end
local function kernel_name(c,p)
  return 'nvim-dev-'..vim.fn.sha256(c.root..'\n'..p):sub(1,16)
end
function M.register_python_kernel()
  local c=python_context();if not c then return end
  local p=selected(c);if not p then return end
  local host=vim.fn.stdpath('data')..'/python-host'
  if not exists(host) then warn('Molten Python host environment is missing.');return end
  local name=kernel_name(c,p)
  env_task(c,'Register selected Python as Jupyter kernel',
    {p,'-m','ipykernel','install','--prefix',host,'--name',name,'--display-name','Python ('..vim.fs.basename(c.root)..')'},
    function() vim.notify('Kernel registered. Open the source file and use Python: Start selected kernel.') end)
end
function M.start_python_kernel()
  local c=python_context();if not c then return end
  local p=selected(c);if not p then return end
  local name=kernel_name(c,p)
  if not exists(vim.fn.stdpath('data')..'/python-host/share/jupyter/kernels/'..name..'/kernel.json') then
    warn('Register this interpreter as a kernel first (install ipykernel in it if needed).');return
  end
  if vim.fn.exists(':MoltenInit')~=2 then warn('Molten is not available.');return end
  vim.cmd('MoltenInit '..name)
end
-- END Python environment management

-- BEGIN native toolchain actions
local function native_context()
  if vim.bo.buftype~='' or (vim.bo.filetype~='c' and vim.bo.filetype~='cpp') then warn('Focus a C or C++ source file.');return end
  local c=M.context(vim.api.nvim_buf_get_name(0),vim.bo.filetype)
  if not c then warn('Save the source file first.');return end
  return c
end
local function save_native(c,s)
  local ok,err=M.set_native(c.root,s)
  if not ok then warn(err);return end
  vim.notify('C/C++: '..s.profile..' · '..vim.fs.basename(s.cxx)..' · '..s.sanitizer..
    (exists(c.root..'/CMakeLists.txt') and '\nConfigure the selected build profile before building.' or ''))
end
function M.select_native_compiler()
  local c=native_context();if not c then return end
  local s=M.native_settings(c.root) or default_native()
  local choices,seen={},{}
  local function add(label,cc,cxx)
    if executable(cc) and executable(cxx) and not seen[cc..'\n'..cxx] then
      seen[cc..'\n'..cxx]=true
      table.insert(choices,{label=(cc==s.cc and cxx==s.cxx and '● ' or '')..label,cc=cc,cxx=cxx})
    end
  end
  add('Current compiler pair',s.cc,s.cxx)
  add('Apple Clang (Xcode / CLT)','/usr/bin/clang','/usr/bin/clang++')
  for _,prefix in ipairs(require('config.platform').brew_prefixes()) do
    add('Homebrew LLVM Clang',prefix..'/opt/llvm/bin/clang',prefix..'/opt/llvm/bin/clang++')
  end
  for _,dir in ipairs(vim.split(vim.env.PATH or '',':',{plain=true,trimempty=true})) do
    for _,cc in ipairs(vim.fn.glob(dir..'/gcc-[0-9]*',false,true)) do
      local version=vim.fs.basename(cc):match('^gcc%-(%d+)$')
      if version then add('GCC '..version,cc,dir..'/g++-'..version) end
    end
  end
  table.insert(choices,{label='Enter custom C and C++ compiler paths…',custom=true})
  vim.ui.select(choices,{prompt='Select C/C++ compiler pair',format_item=function(x)return x.label..(x.cxx and ' — '..x.cxx or '') end},function(x)
    if not x then return end
    if x.custom then
      vim.ui.input({prompt='C compiler (absolute path): ',default=s.cc,completion='file'},function(cc)
        if not cc or cc=='' then return end
        vim.ui.input({prompt='C++ compiler (absolute path): ',default=s.cxx,completion='file'},function(cxx)
          if not cxx or cxx=='' then return end
          cc=vim.fn.fnamemodify(cc,':p');cxx=vim.fn.fnamemodify(cxx,':p')
          if not executable(cc) or not executable(cxx) then warn('Both compilers must be executable.');return end
          s.cc=cc;s.cxx=cxx;save_native(c,s)
        end)
      end)
    else s.cc=x.cc;s.cxx=x.cxx;save_native(c,s) end
  end)
end
function M.select_native_option(option)
  local c=native_context();if not c then return end
  local s,err=M.native_settings(c.root);if not s then warn(err);return end
  local key,items
  if option=='standard' then
    key=c.ft=='c' and 'cstd' or 'cppstd'
    items=c.ft=='c' and {'project','c17','c23'} or {'project','c++17','c++20','c++23'}
  elseif option=='profile' then key='profile';items={'Debug','Release','RelWithDebInfo'}
  else key='sanitizer';items={'off','address','undefined','both'} end
  vim.ui.select(items,{prompt='C/C++ '..option,format_item=function(x)return (x==s[key] and '● ' or '')..x end},function(x)
    if x then s[key]=x;save_native(c,s) end
  end)
end
function M.native_info()
  local c=native_context();if not c then return end
  local s,err=M.native_settings(c.root);if not s then warn(err);return end
  vim.notify(table.concat({'C: '..s.cc,'C++: '..s.cxx,'C standard: '..s.cstd,'C++ standard: '..s.cppstd,
    'Profile: '..s.profile,'Sanitizer: '..s.sanitizer,'Build: '..M.native_build_dir(c,s)},'\n'))
end
function M.reset_native()
  local c=native_context();if not c then return end
  save_native(c,default_native())
end
function M.build_native_target()
  local c,err=current();if not c then warn(err);return end
  if c.ft~='c' and c.ft~='cpp' then warn('Focus a C/C++ file.');return end
  local targets=M.native_targets(c)
  if #targets==0 then warn('Configure CMake first (no target metadata available).');return end
  vim.ui.select(targets,{prompt='CMake build target',format_item=function(x)return x.name..' — '..(x.kind or '')end},function(x)
    if not x then return end
    local t,e=M.native_plan(c,'build',x.name)
    if not t then warn(e);return end
    M.launch(t)
  end)
end
-- END native toolchain actions

return M
