return {
  { 'lervag/vimtex', lazy = false, commit = '528c0671d4d579e1ce126e8958b388a67586d282',
    init = function()
      -- VimTeX owns continuous compilation and SyncTeX; TexLab provides LSP.
      vim.g.vimtex_view_method = 'skim'
      vim.g.vimtex_compiler_method = 'latexmk'
      vim.g.vimtex_compiler_latexmk = { out_dir = 'build', aux_dir = 'build' }
      vim.g.vimtex_view_automatic = 0 -- open once per PDF using native macOS launch
      vim.g.vimtex_view_skim_activate = 1
      require('config.latex_live').setup()
      vim.g.vimtex_mappings_enabled = 0
      vim.g.vimtex_quickfix_mode = 2
    end },
}
