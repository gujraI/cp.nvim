local client = require('cp.primitives.curl').new({ base_url = 'https://cses.fi' })
local M = {}

function M.get_page(input, callback)
  local id = input:match('^(%d+)$') or input:match('^cs(%d+)$')
    or input:match('^https://cses%.fi/problemset/task/(%d+)/?$')
  if not id then
    return false, 'Expected a CSES problem ID, cs<ID>, or https://cses.fi/problemset/task/<ID>'
  end
  client:get('/problemset/task/' .. id, { callback = callback })
  return true
end

return M
