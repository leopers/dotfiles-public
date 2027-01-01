return {
  {
    'benlubas/molten-nvim',
    version = '1.9.2',
    lazy = false,
    dependencies = { '3rd/image.nvim' },
    build = ':UpdateRemotePlugins',
    init = function()
      vim.g.python3_host_prog = vim.fn.stdpath('data') .. '/python-host/bin/python'
      vim.g.molten_image_provider = 'image.nvim'
      vim.g.molten_auto_open_output = true
      vim.g.molten_output_win_max_height = 22
      vim.g.molten_output_virt_lines = true
      vim.g.molten_wrap_output = true
      vim.g.molten_use_border_highlights = true
      vim.g.molten_tick_rate = 200
      vim.keymap.set('x', '<leader>ir', ':<C-u>MoltenEvaluateVisual<CR>',
        { silent = true, desc = 'Interactive: Run selected code' })
    end,
  },
}
