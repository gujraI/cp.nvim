local CP = {}

---@class CPPlatform
---@field prefix string
---@field curl { get_page: fun(id: string, callback: fun(response: CurlResponse)): boolean, string? }
---@field parser { parse: fun(page: string): ParsedProblem?, string? }

---@type table<string, CPPlatform>
local builtins = {
  cses = {
    prefix = 'cs',
    curl = require('cp.clients.cses'),
    parser = require('cp.parsers.cses'),
  },
}
local prefixes = {}

---Rebuild the registry from built-ins and user overrides.
---@param opts? { default?: string, platforms?: table<string, CPPlatform> }
function CP.setup(opts)
  opts = opts or {}
  local platforms = vim.tbl_extend('force', builtins, opts.platforms or {})
  local default = opts.default or 'cses'
  assert(platforms[default], 'Unknown default platform: ' .. tostring(default))
  local by_prefix = {}
  for name, platform in pairs(platforms) do
    local prefix = platform.prefix
    assert(type(prefix) == 'string' and prefix:match('^[%w_-]+$'), 'Invalid prefix for ' .. name)
    assert(not by_prefix[prefix], 'Duplicate platform prefix: ' .. prefix)
    assert(platform.curl and type(platform.curl.get_page) == 'function', 'Missing curl.get_page for ' .. name)
    assert(platform.parser and type(platform.parser.parse) == 'function', 'Missing parser.parse for ' .. name)
    by_prefix[prefix] = platform
  end
  CP.platforms, CP.default, prefixes = platforms, default, by_prefix
  for name in pairs(builtins) do
    CP[name] = platforms[name]
  end
end

---Return the selected platform and ID, or nil and an error.
---@return CPPlatform|nil, string
function CP.resolve(input)
  if input == '' then return nil, 'Expected a problem ID' end
  -- A URL is an argument to the default client, including its scheme.
  if not input:match('^%a[%w+.-]*://') then
    local prefix, id = input:match('^([^:]*):(.*)$')
    if prefix then
      if not prefixes[prefix] then return nil, 'Unknown platform prefix: ' .. prefix end
      if id == '' then return nil, 'Expected a problem ID after ' .. prefix .. ':' end
      return prefixes[prefix], id
    end
  end
  return CP.platforms[CP.default], input
end

function CP.get_page(curl, id, callback)
  return curl.get_page(id, callback)
end

function CP.parse(parser, page)
  return parser.parse(page)
end

---Fetch a raw response and pass along the platform selected at request time.
---@param input string
---@param callback fun(response: CurlResponse, platform: CPPlatform)
---@return boolean started
---@return string|nil error
function CP.fetch_problem(input, callback)
  local platform, id = CP.resolve(input)
  if not platform then return false, id end
  return CP.get_page(platform.curl, id, function(response)
    callback(response, platform)
  end)
end

function CP.command(input)
  local started, err = CP.fetch_problem(input, vim.schedule_wrap(function(response, platform)
    if not response.ok then
      local detail = response.err ~= '' and response.err or ('HTTP ' .. response.http_status_code)
      vim.notify('Cp: fetch failed: ' .. detail, vim.log.levels.ERROR)
      return
    end
    local problem, parse_err = CP.parse(platform.parser, response.body)
    if not problem then
      vim.notify('Cp: parse failed: ' .. parse_err, vim.log.levels.ERROR)
      return
    end
    vim.notify('Cp: ' .. problem.title, vim.log.levels.INFO)
  end))
  if not started then
    vim.notify('Cp: ' .. err, vim.log.levels.ERROR)
  end
end

CP.setup()
return CP
