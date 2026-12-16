local html = require('cp.primitives.html')
local content = require('cp.primitives.html.content')
local M = {}

local function trim(value)
  return (value:gsub('^%s+', ''):gsub('%s+$', ''))
end

---Parse a CSES problem page into text sections and example test cases.
---@param source string HTML source
---@return ParsedProblem|nil problem
---@return string|nil error
function M.parse(source)
  local doc, err = html.parse(source)
  if not doc then return nil, err end
  local title = doc:querySelector('.title-block h1')
  local statement = doc:querySelector('.content div.md')
  if not title or not statement then return nil, 'CSES problem title or statement not found' end

  ---@type ParsedProblem
  local result = {
    title = trim(content.text_content(title, source)),
    description = '', input = '', output = '', constraints = {}, test_cases = {},
  }
  local sections = { description = {}, input = {}, output = {} }
  local section, example_label, pending_input = 'description', nil, nil
  for child in statement:iter_children() do
    local meta = doc:getMetadata(child)
    if meta then
      local tag = meta.tag
      local value = trim(content.text_content(child, source))
      if tag == 'h1' or tag == 'h2' then
        local heading = value:lower()
        if heading == 'input' or heading == 'output' or heading == 'constraints' then
          section = heading
        elseif heading == 'example' or heading == 'examples' or heading:match('^example %d+$') then
          section = 'example'
          pending_input = nil
        else
          section = nil
        end
        example_label = nil
      elseif section == 'example' then
        if tag == 'pre' and example_label then
          local example = content.text_content(child, source)
          if example_label == 'input' then
            pending_input = example
          elseif pending_input then
            table.insert(result.test_cases, { input = pending_input, expected_output = example })
            pending_input = nil
          end
          example_label = nil
        elseif tag == 'p' then
          example_label = value:lower():match('^(input)%s*:?%s*$') or value:lower():match('^(output)%s*:?%s*$')
        end
      elseif section == 'constraints' then
        if tag == 'ul' or tag == 'ol' then
          for _, item in ipairs(doc:findByTag('li', child)) do
            table.insert(result.constraints, trim(content.text_content(item, source)))
          end
        elseif value ~= '' then
          table.insert(result.constraints, value)
        end
      elseif section and value ~= '' then
        table.insert(sections[section], value)
      end
    end
  end
  result.description = table.concat(sections.description, '\n\n')
  result.input = table.concat(sections.input, '\n\n')
  result.output = table.concat(sections.output, '\n\n')
  return result
end

return M
