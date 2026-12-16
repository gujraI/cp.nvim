local client = require('cp.primitives.curl').new({ base_url = 'https://example.com' })
local path = vim.env.PATH
vim.env.PATH = vim.fn.tempname()
local response
client:get('/', { callback = function(result) response = result end })
vim.env.PATH = path
assert(response and not response.ok and response.exit_code ~= 0)
assert(response.err:find('curl'))
