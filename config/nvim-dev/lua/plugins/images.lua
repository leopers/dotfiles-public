return {
  {
    '3rd/image.nvim',
    lazy = false,
    build = false,
    main = 'image',
    opts = {
      backend = 'kitty',
      processor = 'magick_cli',
      integrations = {
        markdown = { enabled = true, download_remote_images = false },
        neorg = { enabled = false },
        typst = { enabled = false },
      },
      hijack_file_patterns = { '*.png', '*.jpg', '*.jpeg', '*.webp' },
      max_width = 100,
      max_height = 18,
      max_height_window_percentage = math.huge,
      max_width_window_percentage = math.huge,
      window_overlap_clear_enabled = true,
      window_overlap_clear_ft_ignore = { 'cmp_menu', 'cmp_docs', '' },
      editor_only_render_when_focused = true,
      tmux_show_only_in_active_window = true,
    },
    config = function(_, opts)
      if #vim.api.nvim_list_uis() > 0 then require('image').setup(opts) end
    end,
  },
}
