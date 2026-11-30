local treesitter = require('cp.primitives.treesitter')
local M = {}
---@class CpHtmlMetadata
---@field tag string|nil Lowercase tag, if present in the parse tree.
---@field parent TSNode|nil Parent element node.
---@field attrs table<string, string> Attribute names and raw values.
---@field classes table<string, boolean> Set of class names.

---@class CpHtmlDocument
---@field source string
---@field tree TSTree
---@field root TSNode
---@field elements TSNode[]
---@field tags table<string, TSNode[]>
---@field classes table<string, TSNode[]>
---@field attributes table<string, TSNode[]>
---@field ids table<string, TSNode[]>
---@field metadata table<integer, CpHtmlMetadata>
local Document = {}
Document.__index = Document

---Get a node's source text.
---@param node TSNode
---@param source string
---@return string
local function text(node, source)
  return vim.treesitter.get_node_text(node, source)
end

---Append a node to an index entry in document order.
---@param index table<string, TSNode[]>
---@param key string
---@param node TSNode
local function add(index, key, node)
  index[key] = index[key] or {}
  table.insert(index[key], node)
end

---Parse HTML and construct an immutable search snapshot.
---@param source string
---@return CpHtmlDocument|nil document Parsed snapshot, or nil on failure.
---@return string|nil error Parser error, if any.
function M.parse(source)
  local tree, err = treesitter.parse(source, 'html')
  if not tree then return nil, err end
  local doc = setmetatable({ source = source, tree = tree, root = tree:root(), elements = {}, tags = {}, classes = {}, attributes = {}, ids = {}, metadata = {} }, Document)
  ---Index an element and recursively visit its children.
  ---@param node TSNode
  ---@param parent TSNode|nil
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

---Check whether a node is within the inclusive search root.
---@param node TSNode
---@param root TSNode|nil
---@return boolean
local function within(node, root)
  if not root then return true end
  local current = node
  while current do
    if current:id() == root:id() then return true end
    current = current:parent()
  end
  return false
end

---Filter an ordered node list to an inclusive search root.
---@param list TSNode[]|nil
---@param root TSNode|nil
---@return TSNode[]
local function filter(list, root)
  local result = {}
  for _, node in ipairs(list or {}) do if within(node, root) then table.insert(result, node) end end
  return result
end

---Return metadata for an indexed element, or nil for another node.
---The returned attribute and class tables are shallow copies.
---@param node TSNode
---@return CpHtmlMetadata|nil metadata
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

---Find elements by case-insensitive tag name.
---@param tag string
---@param root? TSNode Inclusive search root.
---@return TSNode[] nodes In document order.
function Document:findByTag(tag, root) return filter(self.tags[tag:lower()], root) end
---Find elements containing a class name.
---@param class string
---@param root? TSNode Inclusive search root.
---@return TSNode[] nodes In document order.
function Document:findByClassName(class, root) return filter(self.classes[class], root) end
---Find elements with an attribute, regardless of its value.
---@param name string
---@param root? TSNode Inclusive search root.
---@return TSNode[] nodes In document order.
function Document:findByAttribute(name, root) return filter(self.attributes[name:lower()], root) end
---Find all elements with an ID, including duplicate IDs.
---@param id string
---@param root? TSNode Inclusive search root.
---@return TSNode[] nodes In document order.
function Document:findById(id, root) return filter(self.ids[id], root) end

---Parse an nth-child expression into coefficients of an+b.
---@param expression string
---@return integer|nil a Nil for an invalid expression.
---@return integer|nil b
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

---@class CpHtmlSelectorConstraint
---@field kind string
---@field value? string
---@field name? string
---@field op? string
---@field a? integer
---@field b? integer

---@class CpHtmlSelectorCompound
---@field tag? string
---@field constraints CpHtmlSelectorConstraint[]

---Parse the supported CSS subset, rejecting unsupported syntax.
---@param selector string
---@return CpHtmlSelectorCompound[]|nil compounds
---@return string[]|string combinators_or_error
local function parse_selector(selector)
  local i, n, compounds, combinators = 1, #selector, {}, {}
  ---Advance past whitespace.
  ---@return boolean consumed
  local function whitespace()
    local start = i
    while i <= n and selector:sub(i, i):match('%s') do i = i + 1 end
    return i > start
  end
  ---Read an identifier at the current position.
  ---@return string|nil identifier
  local function ident()
    local s, e = selector:find('^[%w_-]+', i)
    if not s then return nil end
    i = e + 1
    return selector:sub(s, e)
  end
  whitespace()
  while i <= n do
    local compound = { constraints = {} }
    local c = selector:sub(i, i)
    if c == '*' then i = i + 1; compound.tag = '*'
    elseif c:match('[%a_]') then compound.tag = ident():lower() end
    while i <= n do
      c = selector:sub(i, i)
      if c == '.' or c == '#' then
        i = i + 1
        local value = ident()
        if not value then return nil, 'Expected identifier at position ' .. i end
        table.insert(compound.constraints, { kind = c, value = value })
      elseif c == ':' then
        i = i + 1
        local name = ident()
        if name == 'first-child' then
          table.insert(compound.constraints, { kind = 'first-child' })
        elseif name == 'nth-child' then
          if selector:sub(i, i) ~= '(' then return nil, 'Expected ( after :nth-child' end
          local ending = selector:find(')', i + 1, true)
          if not ending then return nil, 'Unterminated :nth-child' end
          local a, b = parse_nth(selector:sub(i + 1, ending - 1))
          if not a then return nil, 'Invalid :nth-child expression' end
          i = ending + 1
          table.insert(compound.constraints, { kind = 'nth-child', a = a, b = b })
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
        table.insert(compound.constraints, { kind = 'attr', name = name:lower(), op = op, value = value })
      else break end
    end
    if not compound.tag and #compound.constraints == 0 then return nil, 'Expected selector at position ' .. i end
    table.insert(compounds, compound)
    local space = whitespace()
    if i > n then break end
    local combinator = selector:sub(i, i)
    if combinator == '>' or combinator == '+' or combinator == '~' then
      i = i + 1; whitespace(); table.insert(combinators, combinator)
    elseif space then table.insert(combinators, ' ')
    else return nil, 'Unsupported selector at position ' .. i end
    if i > n then return nil, 'Expected selector after combinator' end
  end
  if #compounds == 0 then return nil, 'Empty selector' end
  return compounds, combinators
end

---Check whether one element matches a compound selector.
---@param doc CpHtmlDocument
---@param node TSNode
---@param meta CpHtmlMetadata
---@param compound CpHtmlSelectorCompound
---@return boolean
local function matches(doc, node, meta, compound)
  if compound.tag and compound.tag ~= '*' and meta.tag ~= compound.tag then return false end
  for _, constraint in ipairs(compound.constraints) do
    if constraint.kind == '.' then if not meta.classes[constraint.value] then return false end
    elseif constraint.kind == '#' then if meta.attrs.id ~= constraint.value then return false end
    elseif constraint.kind == 'first-child' or constraint.kind == 'nth-child' then
      local position = 1
      local sibling = node:prev_named_sibling()
      while sibling do
        if doc.metadata[sibling:id()] then position = position + 1 end
        sibling = sibling:prev_named_sibling()
      end
      if constraint.kind == 'first-child' then
        if position ~= 1 then return false end
      elseif constraint.a == 0 then
        if position ~= constraint.b then return false end
      else
        local n = (position - constraint.b) / constraint.a
        if n < 0 or n % 1 ~= 0 then return false end
      end
    else
      local v, op, expected = meta.attrs[constraint.name], constraint.op, constraint.value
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

---Find all elements matching a supported selector.
---@param selector string
---@param root? TSNode Inclusive search root; relationships stay within it.
---@return TSNode[]|nil nodes In document order, or nil for an invalid selector.
---@return string|nil error
function Document:querySelectorAll(selector, root)
  local compounds, combinators = parse_selector(selector)
  if not compounds then return nil, combinators end
  ---Match the selector chain backwards from a candidate.
  ---@param node TSNode
  ---@param index integer
  ---@return boolean
  local function match_chain(node, index)
    local meta = self.metadata[node:id()]
    if not meta or not matches(self, node, meta, compounds[index]) then return false end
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
  local last = compounds[#compounds]
  local candidates = last.tag and last.tag ~= '*' and (self.tags[last.tag] or {}) or self.elements
  local result = {}
  for _, node in ipairs(candidates) do
    if within(node, root) and match_chain(node, #compounds) then table.insert(result, node) end
  end
  return result
end

---Find the first element matching a supported selector.
---@param selector string
---@param root? TSNode Inclusive search root.
---@return TSNode|nil node Nil when no element matches or the selector is invalid.
---@return string|nil error Present for an invalid selector.
function Document:querySelector(selector, root)
  local nodes, err = self:querySelectorAll(selector, root)
  if not nodes then return nil, err end
  return nodes[1]
end

return M
