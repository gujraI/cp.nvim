local entities = require('cp.primitives.html.entities')
local M = {}

---Return the byte offsets of a node in its original source.
---@param node TSNode
---@return integer start_byte
---@return integer end_byte
local function offsets(node)
  local _, _, start_byte, _, _, end_byte = node:range(true)
  return start_byte, end_byte
end

---Locate an element's content between its tags.
---@param node TSNode
---@return integer|nil start_byte
---@return integer|nil end_byte
---@return string|nil error
local function content_range(node)
  local kind = node:type()
  if kind ~= 'element' and kind ~= 'script_element' and kind ~= 'style_element' then
    return nil, nil, 'Expected an HTML element node'
  end
  local first = node:named_child(0)
  if not first then return nil, nil, 'Element has no opening tag' end
  -- A self-closing tag has no content: both boundaries are at the tag's end.
  if first:type() == 'self_closing_tag' then
    local _, ending = offsets(first)
    return ending, ending
  end
  if first:type() ~= 'start_tag' then return nil, nil, 'Element has no opening tag' end
  -- Content begins after the opening tag and ends before the closing tag.
  -- An element may close implicitly (for example, <li>); in that case the
  -- element's own end is the content boundary because there is no end_tag.
  local _, start_byte = offsets(first)
  local _, end_byte = offsets(node)
  for child in node:iter_children() do
    if child:type() == 'end_tag' then end_byte = offsets(child); break end
  end
  return start_byte, end_byte
end

---Return the original HTML inside an element, without its outer tags.
---@param node TSNode Element from the parsed source.
---@param source string Original source used to parse the node.
---@return string|nil html
---@return string|nil error
function M.inner_html(node, source)
  local start_byte, end_byte, err = content_range(node)
  if not start_byte then return nil, err end
  -- Tree-sitter uses zero-based, end-exclusive byte offsets; Lua starts at 1.
  return source:sub(start_byte + 1, end_byte)
end

---Decode a semicolon-terminated named or numeric character reference.
---@param raw string
---@return string
local function decode_entity(raw)
  local name = raw:match('^&([%w]+);$')
  if name then return entities[name] or raw end
  local hex = raw:match('^&#[xX]([%da-fA-F]+);$')
  local decimal = raw:match('^&#(%d+);$')
  local code = hex and tonumber(hex, 16) or decimal and tonumber(decimal, 10)
  if not code then return raw end
  if code == 0 or code > 0x10FFFF or (code >= 0xD800 and code <= 0xDFFF) then
    return '\239\191\189'
  end
  return vim.fn.nr2char(code)
end

---Collect unformatted text in source order, preserving whitespace gaps.
---@param node TSNode Element node.
---@param source string Original source used to parse the node.
---@return string|nil text
---@return string|nil error
function M.text_content(node, source)
  local start_byte, end_byte, err = content_range(node)
  if not start_byte then return nil, err end
  local result = {}
  ---Append whitespace between syntax nodes without copying skipped markup.
  ---@param from integer
  ---@param to integer
  local function append_gap(from, to)
    local gap = source:sub(from + 1, to)
    if gap:match('^%s*$') then table.insert(result, gap) end
  end
  ---Walk an element's children, retaining text and entity nodes.
  ---@param element TSNode
  ---@param first_byte integer
  ---@param last_byte integer
  local function visit(element, first_byte, last_byte)
    -- Tree-sitter can leave whitespace between named nodes outside their ranges.
    -- Track the previous end so those gaps survive the traversal.
    local cursor = first_byte
    for child in element:iter_children() do
      local begin_byte, finish_byte = offsets(child)
      if begin_byte >= first_byte and finish_byte <= last_byte and finish_byte > begin_byte then
        append_gap(cursor, begin_byte)
        -- Keep text and decoded entities, recurse into elements, and skip tags
        -- and comments. Raw script/style text is kept without entity decoding.
        local kind = child:type()
        if kind == 'text' or kind == 'raw_text' then
          table.insert(result, vim.treesitter.get_node_text(child, source))
        elseif kind == 'entity' then
          table.insert(result, decode_entity(vim.treesitter.get_node_text(child, source)))
        elseif kind == 'element' or kind == 'script_element' or kind == 'style_element' then
          local inner_start, inner_end = content_range(child)
          if inner_start then visit(child, inner_start, inner_end) end
        end
        cursor = finish_byte
      end
    end
    -- Preserve whitespace after the final child, including whitespace-only content.
    append_gap(cursor, last_byte)
  end
  visit(node, start_byte, end_byte)
  return table.concat(result)
end

return M
