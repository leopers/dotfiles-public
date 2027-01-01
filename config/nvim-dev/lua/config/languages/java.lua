local M = {}
function M.project_root(file)
  local root = vim.fs.root(file, { 'settings.gradle', 'settings.gradle.kts', 'pom.xml', 'build.gradle',
    'build.gradle.kts', 'mvnw', 'gradlew', '.project' })
    or vim.fs.root(file, '.git') or vim.fs.dirname(file)
  return vim.uv.fs_realpath(root) or root
end
function M.workspace(root)
  return vim.fn.stdpath('data') .. '/jdtls/workspaces/' .. vim.fn.sha256(root)
end

function M.setup(capabilities)
  local runtimes = require('config.platform').java_runtimes()
  local function attach(buf)
    if vim.bo[buf].buftype ~= '' then return end
    local file = vim.api.nvim_buf_get_name(buf)
    if file == '' then return end
    local root = M.project_root(file)
    local exe = vim.fn.exepath('jdtls')
    if exe == '' then
      vim.notify('jdtls is missing from PATH.', vim.log.levels.WARN)
      return
    end
    local workspace = M.workspace(root)
    vim.fn.mkdir(workspace, 'p')
    vim.api.nvim_buf_call(buf, function()
      require('jdtls').start_or_attach({
        cmd = { exe, '-data', workspace },
        root_dir = root,
        capabilities = capabilities,
        init_options = { bundles = (function()
          local jar = vim.fn.stdpath('data')..'/java-debug/com.microsoft.java.debug.plugin.jar'
          return vim.fn.filereadable(jar) == 1 and { jar } or {}
        end)() },
        settings = { java = { configuration = { runtimes = runtimes,
          updateBuildConfiguration = 'interactive' } } },
      })
    end)
  end
  vim.api.nvim_create_autocmd('FileType', {
    group = vim.api.nvim_create_augroup('NvimDevJava', { clear = true }),
    pattern = 'java', callback = function(event) attach(event.buf) end,
  })
  if vim.bo.filetype == 'java' then attach(vim.api.nvim_get_current_buf()) end
end
function M.organize_imports()
  if vim.bo.filetype ~= 'java' or #vim.lsp.get_clients({ bufnr = 0, name = 'jdtls' }) == 0 then
    vim.notify('Open a Java file with JDT LS connected first.', vim.log.levels.WARN)
    return
  end
  require('jdtls').organize_imports()
end
return M
