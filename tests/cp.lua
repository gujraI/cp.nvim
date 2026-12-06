local requests = {}
package.loaded['cp.primitives.curl'] = {
  new = function(config)
    return { get = function(_, endpoint, opts)
      table.insert(requests, config.base_url .. endpoint)
      opts.callback({ ok = true, body = 'page', err = '', http_status_code = 200 })
    end }
  end,
}
local cp = require('cp')
for _, input in ipairs({ '1629', 'cs1629', 'https://cses.fi/problemset/task/1629' }) do
  local response
  assert(cp.fetch_problem(input, function(result) response = result end))
  assert(requests[#requests] == 'https://cses.fi/problemset/task/1629')
  assert(response.body == 'page')
end
for _, input in ipairs({ '', 'cf1629', 'cs', '1629abc', 'https://example.com/problemset/task/1629' }) do
  local ok, err = cp.fetch_problem(input, function() error('unexpected request') end)
  assert(not ok and err)
end
assert(#requests == 3)
dofile('plugin/cp.lua')
vim.cmd('Cp cs1629')
assert(#requests == 4 and requests[4] == requests[1])
