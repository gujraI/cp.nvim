local curl = require('cp.primitives.curl')
local cses = curl.new({ base_url = 'https://cses.fi' })
local M = {
  parsers = { cses = require('cp.parsers.cses') },
  judges = { cses = { client = cses, parser = require('cp.parsers.cses') } },
}

---Fetch a supported problem. The callback receives a CurlResponse.
---@param input string
---@param callback fun(response: CurlResponse)
---@return boolean started
---@return string|nil error
function M.fetch_problem(input, callback)
  local id = input:match('^(%d+)$') or input:match('^cs(%d+)$')
    or input:match('^https://cses%.fi/problemset/task/(%d+)/?$')
  if not id then
    return false, 'Expected a CSES problem ID, cs<ID>, or https://cses.fi/problemset/task/<ID>'
  end
  cses:get('/problemset/task/' .. id, { callback = callback })
  return true
end

function M.command(input)
  local started, err = M.fetch_problem(input, function(response)
    vim.schedule(function()
      if response.ok then
        vim.notify('Cp: problem fetched', vim.log.levels.INFO)
      else
        local detail = response.err ~= '' and response.err or ('HTTP ' .. response.http_status_code)
        vim.notify('Cp: fetch failed: ' .. detail, vim.log.levels.ERROR)
      end
    end)
  end)
  if not started then
    vim.notify('Cp: ' .. err, vim.log.levels.ERROR)
  end
end

return M
