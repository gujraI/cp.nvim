# HTML primitives

The HTML Tree-sitter parser must be installed and available on Neovim's
runtimepath. `require('cp.primitives.html').parse(source)` returns a document
snapshot, or `nil, error` if the parser is unavailable. Keep the snapshot for
as long as its nodes are used; parse again when the source changes.

```lua
local doc = assert(require('cp.primitives.html').parse(html))
local divs = doc:findByTag('div')
local first = doc:querySelector('div.notice > .title')
local nodes, err = doc:querySelectorAll('[data-kind="example"]')
```

`findByTag`, `findByClassName`, `findByAttribute`, and `findById` return
arrays of nodes in document order. All searches accept an optional final root
node and include that node when it matches; selector ancestors are restricted
to that root. `querySelector` returns the first match or nil. Invalid or
unsupported selectors return `nil, error`.

`doc:getMetadata(node)` returns the element's `tag`, `parent` element node,
`attrs` map, and `classes` set, or `nil` if the node is not an indexed element
in this snapshot. The attribute and class tables are copies; changing them does
not change the document's indexes. Attribute names and tags are lowercase.

The supported selector subset is tags, `*`, classes, IDs, attribute presence
and `=`, `~=`, `|=`, `^=`, `$=`, `*=` comparisons, compound selectors, and
child (`>`), descendant, adjacent sibling (`+`), and general sibling (`~`)
combinators, and the `:first-child` and `:nth-child(an+b)` pseudo-classes (including
integer, `odd`, and `even` forms). The `of selector` syntax is not supported. CSS escapes, selector lists,
and other pseudo-classes are not supported. Attribute values are matched
as they appear in source, without entity decoding.

Run the focused tests with an installed HTML parser:
`nvim --headless -u NONE --cmd "set rtp^=." -l tests/html.lua`.

## Content extraction

`require('cp.primitives.html.content')` provides `inner_html(node, source)` and
`text_content(node, source)`. Pass an element node and the same source string
used to parse it; invalid node types return `nil, error`. `inner_html` returns
exact source between the element's tags. Self-closing elements have empty
content. `text_content` walks nested elements in source order, preserves
whitespace, skips tags and comments, and includes script and style raw text.
It does not add formatting for `<br>` or other elements.

Text extraction decodes semicolon-terminated HTML named and numeric character
references. Unknown or unterminated references remain unchanged. This is not
an HTML rendering or browser-compatible parsing implementation: whitespace is
not collapsed, and malformed HTML follows the Tree-sitter parse tree.

Run the content tests with:
`nvim --headless -u NONE --cmd "set rtp^=." -l tests/html_content.lua`.
