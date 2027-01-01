-- Keep plugin data and the lockfile isolated from the old LazyVim profile.
local path = vim.fn.stdpath('data') .. '/lazy/lazy.nvim'
if not vim.uv.fs_stat(path) then
  local output = vim.fn.system({ 'git', 'clone', '--filter=blob:none', '--branch=stable',
    'https://github.com/folke/lazy.nvim.git', path })
  if vim.v.shell_error ~= 0 then
    vim.notify('lazy.nvim bootstrap failed:\n' .. output, vim.log.levels.ERROR)
    return
  end
end
vim.opt.rtp:prepend(path)
require('lazy').setup({ spec = { { import = 'plugins' } }, checker = { enabled = false },
  change_detection = { notify = false } })
require('config.notebooks').setup()
require('config.actions').setup()
