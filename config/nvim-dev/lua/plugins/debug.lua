return {
  {
    'mfussenegger/nvim-dap', tag = '0.10.0', lazy = false,
    dependencies = {
      { 'rcarriga/nvim-dap-ui', tag = 'v4.0.0', dependencies = { { 'nvim-neotest/nvim-nio', tag = 'v1.10.1' } } },
    },
    config = function() require('config.debug').setup() end,
  },
}
