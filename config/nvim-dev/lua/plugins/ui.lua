return {
  { 'rebelot/kanagawa.nvim', lazy = false, priority = 1000,
    config = function()
      require('kanagawa').setup({
        theme = 'dragon',
        background = { dark = 'dragon', light = 'lotus' },
        overrides = function(colors)
          return {
            SignColumn = { fg = colors.theme.ui.special, bg = 'NONE' },
            CursorLineSign = { fg = colors.theme.ui.special, bg = 'NONE' },
            LineNr = { fg = '#727169', bg = 'NONE', bold = false },
            CursorLineNr = { fg = '#727169', bg = 'NONE', bold = false },
            -- A restrained, darker sidebar with a visible file selection.
            WinSeparator = { fg = colors.theme.ui.bg_p2, bg = 'NONE' },
            NeoTreeNormal = { fg = colors.theme.ui.fg, bg = colors.theme.ui.bg_m2 },
            NeoTreeNormalNC = { link = 'NeoTreeNormal' },
            NeoTreeEndOfBuffer = { link = 'NeoTreeNormal' },
            NeoTreeSignColumn = { bg = colors.theme.ui.bg_m2 },
            NeoTreeWinSeparator = { link = 'WinSeparator' },
            NeoTreeCursorLine = { bg = colors.theme.ui.bg_p1 },
            -- Keep ordinary cursor-line highlighting disabled in code windows,
            -- but leave the theme's CursorLine group for debugger stop markers.
            FloatBorder = { fg = colors.theme.ui.special, bg = colors.theme.ui.float.bg },
            FloatTitle = { fg = colors.theme.syn.fun, bg = colors.theme.ui.float.bg, bold = true },
            -- Slightly brighter semantic colors, within the Dragon palette.
            Function = { fg = '#a3bcc6' },
            Type = { fg = '#a2c0b7' },
            ['@function'] = { link = 'Function' },
            ['@function.call'] = { link = 'Function' },
            ['@function.method'] = { link = 'Function' },
            ['@function.method.call'] = { link = 'Function' },
            ['@type'] = { link = 'Type' },
            ['@type.builtin'] = { link = 'Type' },
            ['@type.definition'] = { link = 'Type' },
            ['@lsp.type.class'] = { link = 'Type' },
            ['@lsp.type.struct'] = { link = 'Type' },
            ['@lsp.type.interface'] = { link = 'Type' },
            ['@lsp.type.type'] = { link = 'Type' },
            ['@lsp.type.function'] = { link = 'Function' },
            ['@lsp.type.method'] = { link = 'Function' },

          }
        end,
      })
      vim.cmd.colorscheme('kanagawa-dragon')
    end },
  { 'nvim-tree/nvim-web-devicons', lazy = true, opts = {} },
  { 'folke/which-key.nvim', lazy = false,
    opts = { preset = 'modern', delay = 200 } },
  { 'nvim-neo-tree/neo-tree.nvim', branch = 'v3.x', lazy = false,
    dependencies = { 'nvim-lua/plenary.nvim', 'MunifTanjim/nui.nvim', 'nvim-tree/nvim-web-devicons' },
    opts = {
      close_if_last_window = true,
      enable_git_status = true,
      enable_diagnostics = true,
      window = { width = 30 },
      filesystem = {
        follow_current_file = { enabled = true },
        hijack_netrw_behavior = 'open_default',
        components = {
          name = function(config, node, state)
            local result = require('neo-tree.sources.common.components').name(config, node, state)
            if node:get_depth() == 1 and node.type == 'directory' and node.path then
              local short = vim.fs.basename(node.path)
              if short and short ~= '' then
                -- Only change the displayed name; preserve the real path and root behavior.
                result.text = short .. result.text:sub(#node.name + 1)
              end
            end
            return result
          end,
        },
      },
    } },
  { 'ibhagwan/fzf-lua', cmd = 'FzfLua', dependencies = { 'nvim-tree/nvim-web-devicons' },
    opts = {} },
  { 'akinsho/bufferline.nvim', lazy = false,
    dependencies = { 'nvim-tree/nvim-web-devicons' },
    opts = {
      options = {
        mode = 'buffers', always_show_bufferline = false, diagnostics = false,
        -- Hide idle, empty unnamed buffers without deleting any buffer.
        custom_filter = function(buf)
          if not vim.api.nvim_buf_is_valid(buf) or not vim.api.nvim_buf_is_loaded(buf) then return true end
          if vim.api.nvim_buf_get_name(buf) ~= '' or vim.bo[buf].modified or vim.bo[buf].buftype ~= '' then return true end
          if #vim.fn.win_findbuf(buf) > 0 then return true end
          return vim.api.nvim_buf_line_count(buf) ~= 1
            or vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] ~= ''
        end,
        separator_style = 'thin',
        offsets = { { filetype = 'neo-tree', text = 'Explorer', text_align = 'left', highlight = 'NeoTreeNormal' } },
      },
      highlights = {
        buffer_selected = { bold = true, italic = false },
        indicator_selected = { fg = '#8ba4b0' },
      },
    } },
  { 'nvim-lualine/lualine.nvim', lazy = false,
    dependencies = { 'nvim-tree/nvim-web-devicons' },
    opts = { options = { theme = 'auto', globalstatus = true,
      component_separators = { left = '', right = '' }, section_separators = { left = '', right = '' } },
      sections = { lualine_x = { 'filetype' } },
      extensions = { 'neo-tree', 'quickfix' } } },
}
