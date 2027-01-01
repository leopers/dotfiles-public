return {
  { 'windwp/nvim-autopairs', event = 'InsertEnter', main = 'nvim-autopairs',
    opts = {
      -- Blink owns Enter for completion; do not install a competing CR mapping.
      map_cr = false,
      map_bs = true,
      disable_filetype = { 'TelescopePrompt', 'spectre_panel', 'fzf', 'neo-tree', 'dap-repl', 'dapui_console', 'molten_output' },
    } },
  { 'saghen/blink.cmp', version = '1.*', lazy = false,
    opts = {
      keymap = { preset = 'enter' },
      appearance = { nerd_font_variant = 'mono' },
      completion = {
        list = { selection = { preselect = false, auto_insert = false } },
        documentation = { auto_show = true, auto_show_delay_ms = 300 },
      },
      signature = { enabled = true },
      sources = { default = { 'lsp', 'path', 'snippets', 'buffer' } },
      fuzzy = { implementation = 'lua' },
    },
    config = function(_, opts)
      require('blink.cmp').setup(opts)
      require('config.lsp').setup()
    end },
}
