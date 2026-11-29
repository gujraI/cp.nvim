# cp.nvim

Solve cp problems w/o leaving the comfort of neovim :). 
In active development.

## HTML primitives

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

The supported selector subset is tags, `*`, classes, IDs, attribute presence
and `=`, `~=`, `|=`, `^=`, `$=`, `*=` comparisons, compound selectors, and
child (`>`) and descendant combinators. CSS escapes, selector lists, sibling
combinators, and pseudo-classes are not supported. Attribute values are matched
as they appear in source, without entity decoding.

Run the focused tests with an installed HTML parser:
`nvim --headless -u NONE --cmd "set rtp^=." -l tests/html.lua`.
