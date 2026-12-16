local CP = require('cp')
_G.CP = CP

vim.api.nvim_create_user_command('Cp', function(opts)
  CP.command(opts.args)
end, { nargs = 1, desc = 'Fetch and parse a competitive programming problem' })
