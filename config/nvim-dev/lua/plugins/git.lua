return {
  { 'lewis6991/gitsigns.nvim', event = { 'BufReadPre', 'BufNewFile' }, cmd = 'Gitsigns',
    opts = { current_line_blame = false, signcolumn = true, numhl = false, linehl = false } },
  { 'sindrets/diffview.nvim', cmd = { 'DiffviewOpen', 'DiffviewClose', 'DiffviewRefresh', 'DiffviewFileHistory' },
    dependencies = { 'nvim-lua/plenary.nvim', 'nvim-tree/nvim-web-devicons' }, opts = {} },
}
