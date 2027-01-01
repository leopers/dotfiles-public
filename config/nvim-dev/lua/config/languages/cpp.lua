local M = {}
function M.setup(capabilities)
  local clangd = require('config.platform').find('clangd','llvm')
  local tasks=require('config.tasks')
  vim.lsp.config('clangd', {
    cmd = function(dispatchers,config)
      local args={clangd,'--background-index','--completion-style=detailed'}
      if type(config.root_dir)=='string' then
        local dir=tasks.native_clangd_dir(config.root_dir)
        if dir then table.insert(args,'--compile-commands-dir='..dir) end
        local s=tasks.native_settings(config.root_dir)
        -- Only exact, locally selected compiler paths; no broad driver globs.
        if s and not (s.cc..s.cxx):find('[,%*%?%[%]]') then
          table.insert(args,'--query-driver='..s.cc..','..s.cxx)
        end
      end
      return vim.lsp.rpc.start(args,dispatchers,{cwd=config.root_dir})
    end,
    filetypes = { 'c', 'cpp', 'objc', 'objcpp', 'cuda' },
    root_dir=function(bufnr,on_dir)
      local file=vim.api.nvim_buf_get_name(bufnr)
      if file=='' then return end
      local ft=vim.bo[bufnr].filetype
      local c=tasks.context(file,ft)
      local root=c and c.root or vim.fs.root(file,{'.clangd','compile_commands.json','compile_flags.txt','CMakeLists.txt','.git'}) or vim.fs.dirname(file)
      on_dir(root)
    end,
    capabilities = capabilities,
  })
  vim.api.nvim_create_autocmd('FileType',{
    group=vim.api.nvim_create_augroup('NvimDevNativeCompilationDB',{clear=true}),
    pattern={'c','cpp'},callback=function(e)
      local c=tasks.context(vim.api.nvim_buf_get_name(e.buf),vim.bo[e.buf].filetype)
      if c then tasks.native_sync_db(c) end
    end,
  })
  vim.lsp.enable('clangd')
end
return M
