local html = require('cp.primitives.html')
local source = [[<main><div id="first" class="box big" data-x="hello-world"><span class="big">one</span><span disabled>two</span></div><div class="box" data-x="hello other"></div></main>]]
local doc, err = html.parse(source)
assert(doc, err)
local function count(nodes, expected) assert(#nodes == expected, ('expected %d, got %d'):format(expected, #nodes)) end
count(doc:findByTag('DIV'), 2)
count(doc:findByClassName('big'), 2)
count(doc:findByAttribute('disabled'), 1)
count(doc:findById('first'), 1)
local first = doc:findById('first')[1]
local meta = doc:getMetadata(first)
assert(meta.tag == 'div' and meta.attrs.id == 'first' and meta.classes.box)
assert(meta.parent:id() == doc:findByTag('main')[1]:id())
meta.attrs.id = 'changed'
meta.classes.box = nil
assert(doc:getMetadata(first).attrs.id == 'first' and doc:getMetadata(first).classes.box)
assert(doc:getMetadata(doc.root) == nil)
count(doc:findByTag('div', first), 1)
count(doc:querySelectorAll('main > div.box'), 2)
count(doc:querySelectorAll('div.box > span.big'), 1)
count(doc:querySelectorAll('main span'), 2)
count(doc:querySelectorAll('[data-x^="hello"][data-x$="world"]'), 1)
count(doc:querySelectorAll('[data-x~="other"]'), 1)
count(doc:querySelectorAll('main span', first), 0)
assert(doc:querySelector('#first'):id() == first:id())
local invalid, message = doc:querySelectorAll('div :hover')
assert(not invalid and message)
local special = assert(html.parse('<main><script class="code">x < y</script><style id="theme">p { color: red; }</style></main>'))
local script = special:findByTag('script')[1]
local style = special:findById('theme')[1]
assert(script and script:type() == 'script_element')
assert(style and style:type() == 'style_element')
count(special:querySelectorAll('main > script.code'), 1)
count(special:querySelectorAll('main > style#theme'), 1)
local siblings = assert(html.parse('<main><h1>A</h1> text <!-- comment --><p class="first">B</p><div><p>nested</p></div><p class="last">C</p><script>x</script><style>x</style></main>'))
count(siblings:querySelectorAll('h1 + p.first'), 1)
count(siblings:querySelectorAll('h1+p.last'), 0)
count(siblings:querySelectorAll('h1 ~ p'), 2)
count(siblings:querySelectorAll('h1 ~ div + p.last'), 1)
count(siblings:querySelectorAll('script + style'), 1)
count(siblings:querySelectorAll('h1 ~ p', siblings:findByClassName('last')[1]), 0)
for _, selector in ipairs({ 'p +', 'p ~', 'p + ~ div', '+ p' }) do
  local result, parse_error = siblings:querySelectorAll(selector)
  assert(not result and parse_error, selector)
end
local first_children = assert(html.parse('<main><!-- comment --> text <p class="first">A</p><p>B</p><section><h2>H</h2><p>C</p></section></main>'))
count(first_children:querySelectorAll('main > p:first-child'), 1)
count(first_children:querySelectorAll('section > p:first-child'), 0)
count(first_children:querySelectorAll('section > h2:first-child'), 1)
count(first_children:querySelectorAll(':first-child + p'), 2)
count(first_children:querySelectorAll('p:first-child', first_children:findByTag('section')[1]), 0)
for _, selector in ipairs({ ':nth-child(2)', ':first-child(2)', ':' }) do
  local result, parse_error = first_children:querySelectorAll(selector)
  assert(not result and parse_error, selector)
end
print('HTML primitive tests passed')
