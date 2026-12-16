vim.api.nvim_create_user_command('Cp', function(opts)
  require('cp').command(opts.args)
end, { nargs = 1, desc = 'Fetch a competitive programming problem' })
