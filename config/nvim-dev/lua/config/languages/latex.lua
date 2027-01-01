local M = {}
function M.setup(capabilities)
  local exe = vim.fn.exepath('texlab')
  if exe == '' then exe = 'texlab' end
  vim.lsp.config('texlab', {
    cmd = { exe },
    filetypes = { 'tex', 'plaintex', 'bib' },
    root_markers = { '.latexmkrc', 'latexmkrc', '.texlabroot', 'texlabroot', '.git' },
    capabilities = capabilities,
    settings = { texlab = { build = { onSave = false, forwardSearchAfter = false,
      auxDirectory = 'build', logDirectory = 'build', pdfDirectory = 'build' } } },
  })
  vim.lsp.enable('texlab')
end
function M.run(command)
  if vim.fn.exists(':' .. command) ~= 2 then
    vim.notify('Open a LaTeX document first.', vim.log.levels.WARN)
    return
  end
  local ok, err = pcall(vim.cmd, command)
  if not ok then vim.notify(tostring(err), vim.log.levels.WARN) end
end
return M
