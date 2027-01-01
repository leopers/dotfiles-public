-- Portable discovery for macOS (Intel, Apple Silicon and custom Homebrew prefixes).
local M = {}
function M.brew_prefixes()
  local seen, result = {}, {}
  local function add(p)
    if p and p ~= '' and not seen[p] then seen[p]=true;table.insert(result,p) end
  end
  add(vim.env.HOMEBREW_PREFIX)
  local brew=vim.fn.exepath('brew')
  if brew~='' then add(vim.fs.dirname(vim.fs.dirname(brew))) end
  add('/opt/homebrew');add('/usr/local')
  return result
end
function M.find(name,formula)
  if formula then
    for _,prefix in ipairs(M.brew_prefixes()) do
      local p=prefix..'/opt/'..formula..'/bin/'..name
      if vim.fn.executable(p)==1 then return p end
    end
  end
  local exe=vim.fn.exepath(name)
  if exe~='' then return exe end
  for _,prefix in ipairs(M.brew_prefixes()) do
    local p=prefix..'/bin/'..name
    if vim.fn.executable(p)==1 then return p end
  end
  return name
end
function M.java_runtimes()
  local seen, result={},{}
  local function add(home)
    if not home or home=='' or seen[home] or vim.fn.executable(home..'/bin/java')~=1 then return end
    local ok, lines=pcall(vim.fn.readfile,home..'/release')
    if not ok then return end
    for _,line in ipairs(lines) do
      local version=line:match('^JAVA_VERSION="([^"]+)"')
      if version then
        local major=tonumber(version:match('^1%.(%d+)') or version:match('^(%d+)'))
        if not major then return end
        local name=major<=8 and ('JavaSE-1.'..major) or ('JavaSE-'..major)
        if seen[name] then return end
        seen[home]=true;seen[name]=true
        table.insert(result,{name=name,path=home,default=#result==0})
        return
      end
    end
  end
  add(vim.env.JAVA_HOME)
  if vim.fn.executable('/usr/libexec/java_home')==1 then
    local r=vim.system({'/usr/libexec/java_home'},{text=true}):wait()
    if r.code==0 then add(vim.trim(r.stdout or '')) end
  end
  return result
end
return M
