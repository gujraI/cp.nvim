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
assert(_G.CP == cp)
local notices = {}
vim.notify = function(message, level)
  table.insert(notices, { message, level })
end
local function expect_notice(message, level)
  assert(vim.wait(1000, function() return #notices > 0 end), 'No notification')
  local notice = table.remove(notices, 1)
  assert(notice[1] == message and notice[2] == level, vim.inspect(notice))
end

local ids, pending = {}, nil
local custom = {
  prefix = 'mj',
  curl = {
    get_page = function(id, callback)
      table.insert(ids, id)
      pending = callback
      return true
    end,
  },
  parser = {
    parse = function(page)
      if page == 'invalid' then return nil, 'bad page' end
      return { title = 'Custom ' .. page }
    end,
  },
}
cp.setup({ default = 'mine', platforms = { mine = custom } })
assert(cp.platforms.mine == custom)
for _, input in ipairs({ '281', 'cs1629', 'https://cses.fi/problemset/task/1629' }) do
  local platform, id = cp.resolve(input)
  assert(platform == custom and id == input)
end
vim.cmd('Cp cs:281')
assert(requests[4] == 'https://cses.fi/problemset/task/281')
expect_notice('Cp: parse failed: CSES problem title or statement not found', vim.log.levels.ERROR)
for _, input in ipairs({ 'unknown:281', 'cs:', ':281' }) do
  local platform, err = cp.resolve(input)
  assert(not platform and err)
end
vim.cmd('Cp unknown:281')
expect_notice('Cp: Unknown platform prefix: unknown', vim.log.levels.ERROR)
assert(#ids == 0 and #requests == 4)

assert(not pcall(cp.setup, { default = 'missing' }))
assert(not pcall(cp.setup, { platforms = { duplicate = cp.cses } }))
assert(not pcall(cp.setup, { platforms = { broken = { prefix = 'b' } } }))
vim.cmd('Cp 281')
assert(ids[1] == '281')
pending({ ok = false, err = '', http_status_code = 404 })
expect_notice('Cp: fetch failed: HTTP 404', vim.log.levels.ERROR)

cp.setup({ platforms = { mine = custom } })
vim.cmd('Cp mj:abc:42')
assert(ids[2] == 'abc:42')
pending({ ok = true, body = 'invalid' })
expect_notice('Cp: parse failed: bad page', vim.log.levels.ERROR)
vim.cmd('Cp mj:42')
assert(ids[3] == '42')
cp.setup()
assert(cp.resolve('281') == cp.cses and not cp.resolve('mj:42'))
pending({ ok = true, body = 'problem' })
expect_notice('Cp: Custom problem', vim.log.levels.INFO)
