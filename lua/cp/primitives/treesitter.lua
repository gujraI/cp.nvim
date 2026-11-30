local M = {}

---Parse a source string with an installed Tree-sitter parser.
---@param source string
---@param language string
---@return TSTree|nil tree Parsed tree, or nil on failure.
---@return string|nil error Parser error, if any.
function M.parse(source, language)
  local ok, parser = pcall(vim.treesitter.get_string_parser, source, language)
  if not ok then
    return nil, ('Tree-sitter parser for %q is unavailable: %s'):format(language, parser)
  end
  local parsed, trees = pcall(parser.parse, parser)
  if not parsed or not trees or not trees[1] then
    return nil, ('Failed to parse %q: %s'):format(language, tostring(trees))
  end
  return trees[1]
end

return M
