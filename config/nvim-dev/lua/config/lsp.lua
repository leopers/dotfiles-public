local M = {}
local executable = require('config.platform').find

function M.setup()
  -- Native Neovim 0.11 language-server API.
  local capabilities = require('blink.cmp').get_lsp_capabilities()
  vim.diagnostic.config({ underline = true, signs = true, virtual_text = false,
    severity_sort = true, float = { border = 'rounded', source = true } })

  vim.lsp.config('pyright', {
    cmd = { executable('pyright-langserver'), '--stdio' },
    filetypes = { 'python' },
    -- Share the exact project root and interpreter with Run/Test/Debug.
    root_dir = function(bufnr, on_dir)
      local c = require('config.tasks').context(vim.api.nvim_buf_get_name(bufnr), 'python')
      if c then on_dir(c.root) end
    end,
    capabilities = capabilities,
    settings = { python = { analysis = {
      typeCheckingMode = 'basic', autoSearchPaths = true,
      useLibraryCodeForTypes = true, diagnosticMode = 'openFilesOnly',
    } } },
    before_init = function(_, config)
      if type(config.root_dir) ~= 'string' then return end
      local python = require('config.tasks').python({root=config.root_dir,ft='python'})
      if python then
        config.settings = vim.tbl_deep_extend('force', config.settings or {},
          { python = { pythonPath = python } })
      end
    end,
  })
  vim.lsp.config('ruff', {
    cmd = { executable('ruff'), 'server' },
    filetypes = { 'python' },
    root_markers = { 'pyproject.toml', 'ruff.toml', '.ruff.toml', '.git' },
    capabilities = capabilities,
    on_attach = function(client)
      client.server_capabilities.hoverProvider = false
    end,
  })
  vim.lsp.enable({ 'pyright', 'ruff' })
  require('config.languages.cpp').setup(capabilities)
  require('config.languages.java').setup(capabilities)
  require('config.languages.latex').setup(capabilities)
end

function M.format()
  -- Formatting is deliberate, not an automatic save-time edit.
  if vim.bo.filetype == 'python' then
    vim.lsp.buf.format({ async = false, timeout_ms = 5000,
      filter = function(client) return client.name == 'ruff' end })
  else
    vim.lsp.buf.format({ async = false, timeout_ms = 5000 })
  end
end
return M
