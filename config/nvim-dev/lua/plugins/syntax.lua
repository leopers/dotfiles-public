return {
  { 'nvim-treesitter/nvim-treesitter', branch = 'master', lazy = false, build = ':TSUpdate',
    config = function()
      local clang = require('config.platform').find('clang','llvm')
      if vim.fn.executable(clang) == 1 then
        require('nvim-treesitter.install').compilers = { clang, 'cc', 'clang' }
      end
      require('nvim-treesitter.configs').setup({
        ensure_installed = { 'python', 'lua', 'vim', 'vimdoc', 'bash', 'json', 'toml', 'yaml', 'c', 'cpp', 'cmake', 'java' },
        highlight = { enable = true, additional_vim_regex_highlighting = false },
      })
    end },
}
