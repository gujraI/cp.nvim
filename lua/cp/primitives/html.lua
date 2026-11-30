local treesitter = require('cp.primitives.treesitter')
local M = {}
local Document = {}
Document.__index = Document

local function text(node, source)
  return vim.treesitter.get_node_text(node, source)
end

local function add(index, key, node)
  index[key] = index[key] or {}
  table.insert(index[key], node)
end

---Parse HTML and construct an immutable search snapshot.
---@param source string
---@return table|nil, string|nil
function M.parse(source)
  local tree, err = treesitter.parse(source, 'html')
  if not tree then return nil, err end
  local doc = setmetatable({ source = source, tree = tree, root = tree:root(), elements = {}, tags = {}, classes = {}, attributes = {}, ids = {}, metadata = {} }, Document)
  local function visit(node, parent)
    local kind = node:type()
    local current = parent
    if kind == 'element' or kind == 'script_element' or kind == 'style_element' then
      local meta = { parent = parent, attrs = {}, classes = {} }
      current = node
      doc.metadata[node:id()] = meta
      table.insert(doc.elements, node)
      local start = node:named_child(0)
      if start then
        for child in start:iter_children() do
          if child:type() == 'tag_name' then
            meta.tag = text(child, source):lower()
            add(doc.tags, meta.tag, node)
          elseif child:type() == 'attribute' then
            local name, value
            for part in child:iter_children() do
              if part:type() == 'attribute_name' then name = text(part, source):lower()
              elseif part:type() == 'attribute_value' or part:type() == 'quoted_attribute_value' then
                value = text(part, source)
                if part:type() == 'quoted_attribute_value' then value = value:sub(2, -2) end
              end
            end
            if name and meta.attrs[name] == nil then
              value = value or ''
              meta.attrs[name] = value
              add(doc.attributes, name, node)
              if name == 'id' then add(doc.ids, value, node) end
              if name == 'class' then
                for class in value:gmatch('[^ \t\r\n\f]+') do
                  if not meta.classes[class] then meta.classes[class] = true; add(doc.classes, class, node) end
                end
              end
            end
          end
        end
      end
    end
    for child in node:iter_children() do visit(child, current) end
  end
  visit(doc.root, nil)
  return doc
end

local function within(node, root)
  if not root then return true end
  local current = node
  while current do
    if current:id() == root:id() then return true end
    current = current:parent()
  end
  return false
end

local function filter(list, root)
  local result = {}
  for _, node in ipairs(list or {}) do if within(node, root) then table.insert(result, node) end end
  return result
end

---Return metadata for an indexed element, or nil for another node.
---The returned tables are copies and can be modified safely.
---@param node TSNode
---@return table|nil
function Document:getMetadata(node)
  local meta = self.metadata[node:id()]
  if not meta then return nil end
  return {
    tag = meta.tag,
    parent = meta.parent,
    attrs = vim.tbl_extend("force", {}, meta.attrs),
    classes = vim.tbl_extend("force", {}, meta.classes),
  }
end

function Document:findByTag(tag, root) return filter(self.tags[tag:lower()], root) end
function Document:findByClassName(class, root) return filter(self.classes[class], root) end
function Document:findByAttribute(name, root) return filter(self.attributes[name:lower()], root) end
function Document:findById(id, root) return filter(self.ids[id], root) end

local function parse_nth(expression)
  expression = expression:match('^%s*(.-)%s*$'):lower()
  if expression == 'odd' then return 2, 1 end
  if expression == 'even' then return 2, 0 end
  if expression:match('^[+-]?%d+$') then return 0, tonumber(expression) end
  local coefficient, sign, offset = expression:match('^([+-]?%d*)n%s*([+-])%s*(%d+)$')
  if not coefficient then coefficient = expression:match('^([+-]?%d*)n$') end
  if not coefficient then return nil end
  local a = coefficient == '' and 1 or coefficient == '+' and 1 or coefficient == '-' and -1 or tonumber(coefficient)
  if not a then return nil end
  return a, offset and tonumber(offset) * (sign == '-' and -1 or 1) or 0
end

-- Parse a deliberately bounded CSS subset; reject anything we cannot interpret.
local function parse_selector(selector)
  local i, n, parts, combinators = 1, #selector, {}, {}
  local function whitespace()
    local start = i
    while i <= n and selector:sub(i, i):match('%s') do i = i + 1 end
    return i > start
  end
  local function ident()
    local s, e = selector:find('^[%w_-]+', i)
    if not s then return nil end
    i = e + 1
    return selector:sub(s, e)
  end
  whitespace()
  while i <= n do
    local part = { tests = {} }
    local c = selector:sub(i, i)
    if c == '*' then i = i + 1; part.tag = '*'
    elseif c:match('[%a_]') then part.tag = ident():lower() end
    while i <= n do
      c = selector:sub(i, i)
      if c == '.' or c == '#' then
        i = i + 1
        local value = ident()
        if not value then return nil, 'Expected identifier at position ' .. i end
        table.insert(part.tests, { kind = c, value = value })
      elseif c == ':' then
        i = i + 1
        local name = ident()
        if name == 'first-child' then
          table.insert(part.tests, { kind = 'first-child' })
        elseif name == 'nth-child' then
          if selector:sub(i, i) ~= '(' then return nil, 'Expected ( after :nth-child' end
          local ending = selector:find(')', i + 1, true)
          if not ending then return nil, 'Unterminated :nth-child' end
          local a, b = parse_nth(selector:sub(i + 1, ending - 1))
          if not a then return nil, 'Invalid :nth-child expression' end
          i = ending + 1
          table.insert(part.tests, { kind = 'nth-child', a = a, b = b })
        else return nil, 'Unsupported pseudo-class at position ' .. i end
      elseif c == '[' then
        i = i + 1; whitespace()
        local name = ident()
        if not name then return nil, 'Expected attribute name at position ' .. i end
        whitespace()
        local op, value
        local two = selector:sub(i, i + 1)
        if two == '~=' or two == '|=' or two == '^=' or two == '$=' or two == '*=' then op = two; i = i + 2
        elseif selector:sub(i, i) == '=' then op = '='; i = i + 1 end
        if op then
          whitespace()
          local quote = selector:sub(i, i)
          if quote == '"' or quote == "'" then
            local ending = selector:find(quote, i + 1, true)
            if not ending then return nil, 'Unterminated attribute value' end
            value = selector:sub(i + 1, ending - 1); i = ending + 1
          else value = ident(); if not value then return nil, 'Expected attribute value at position ' .. i end end
          whitespace()
        end
        if selector:sub(i, i) ~= ']' then return nil, 'Expected ] at position ' .. i end
        i = i + 1
        table.insert(part.tests, { kind = 'attr', name = name:lower(), op = op, value = value })
      else break end
    end
    if not part.tag and #part.tests == 0 then return nil, 'Expected selector at position ' .. i end
    table.insert(parts, part)
    local space = whitespace()
    if i > n then break end
    local combinator = selector:sub(i, i)
    if combinator == '>' or combinator == '+' or combinator == '~' then
      i = i + 1; whitespace(); table.insert(combinators, combinator)
    elseif space then table.insert(combinators, ' ')
    else return nil, 'Unsupported selector at position ' .. i end
    if i > n then return nil, 'Expected selector after combinator' end
  end
  if #parts == 0 then return nil, 'Empty selector' end
  return parts, combinators
end

local function matches(doc, node, meta, part)
  if part.tag and part.tag ~= '*' and meta.tag ~= part.tag then return false end
  for _, test in ipairs(part.tests) do
    if test.kind == '.' then if not meta.classes[test.value] then return false end
    elseif test.kind == '#' then if meta.attrs.id ~= test.value then return false end
    elseif test.kind == 'first-child' or test.kind == 'nth-child' then
      local position = 1
      local sibling = node:prev_named_sibling()
      while sibling do
        if doc.metadata[sibling:id()] then position = position + 1 end
        sibling = sibling:prev_named_sibling()
      end
      if test.kind == 'first-child' then
        if position ~= 1 then return false end
      elseif test.a == 0 then
        if position ~= test.b then return false end
      else
        local n = (position - test.b) / test.a
        if n < 0 or n % 1 ~= 0 then return false end
      end
    else
      local v, op, expected = meta.attrs[test.name], test.op, test.value
      if v == nil then return false end
      if op == '=' and v ~= expected then return false end
      if op == '~=' and not (' ' .. v:gsub('[\t\r\n\f]', ' ') .. ' '):find(' ' .. expected .. ' ', 1, true) then return false end
      if op == '|=' and v ~= expected and v:sub(1, #expected + 1) ~= expected .. '-' then return false end
      if op == '^=' and (expected == '' or v:sub(1, #expected) ~= expected) then return false end
      if op == '$=' and (expected == '' or v:sub(-#expected) ~= expected) then return false end
      if op == '*=' and (expected == '' or not v:find(expected, 1, true)) then return false end
    end
  end
  return true
end

function Document:querySelectorAll(selector, root)
  local parts, combinators = parse_selector(selector)
  if not parts then return nil, combinators end
  local function match_chain(node, index)
    local meta = self.metadata[node:id()]
    if not meta or not matches(self, node, meta, parts[index]) then return false end
    if index == 1 then return true end
    local combinator = combinators[index - 1]
    if combinator == '+' or combinator == '~' then
      local sibling = node:prev_named_sibling()
      while sibling do
        if self.metadata[sibling:id()] then
          if not within(sibling, root) then return false end
          if match_chain(sibling, index - 1) then return true end
          if combinator == '+' then return false end
        end
        sibling = sibling:prev_named_sibling()
      end
      return false
    end
    local parent = meta.parent
    if combinator == '>' then return parent ~= nil and within(parent, root) and match_chain(parent, index - 1) end
    while parent and within(parent, root) do
      if match_chain(parent, index - 1) then return true end
      parent = self.metadata[parent:id()].parent
    end
    return false
  end
  local last = parts[#parts]
  local candidates = last.tag and last.tag ~= '*' and (self.tags[last.tag] or {}) or self.elements
  local result = {}
  for _, node in ipairs(candidates) do
    if within(node, root) and match_chain(node, #parts) then table.insert(result, node) end
  end
  return result
end

function Document:querySelector(selector, root)
  local nodes, err = self:querySelectorAll(selector, root)
  if not nodes then return nil, err end
  return nodes[1]
end

return M
