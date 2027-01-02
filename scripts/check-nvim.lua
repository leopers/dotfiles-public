-- Validate Lua using the tested editor, without installing plugins or starting services.
local root = vim.fn.getcwd() .. '/config/nvim-dev'
local files = vim.fn.globpath(root, '**/*.lua', false, true)
assert(#files > 0, 'No configuration files found')
for _, file in ipairs(files) do
  local chunk, err = loadfile(file)
  assert(chunk, err)
end
vim.opt.rtp:prepend(root)
require('config.core')
assert(vim.o.autoread, 'External file reload should be enabled')
assert(vim.g.mapleader == ' ', 'Expected Space leader')
local ai = require('config.ai')
assert(type(ai.open) == 'function' and type(ai.project_root) == 'function')
print(('Validated %d Lua files and core editor startup.'):format(#files))
