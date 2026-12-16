# CSES parser

`require('cp').cses.parser` (also available as
`require('cp.parsers.cses')` and `require('cp').platforms.cses.parser`) provides
`parse(html)`. It uses the HTML Tree-sitter parser, which must be installed on
Neovim's runtimepath. The function returns a problem or `nil, error` if the
HTML parser is unavailable or the page lacks a problem title or statement.

The problem has `title`, `description`, `input`, and `output` text strings;
`constraints` is an array of strings. Paragraphs are separated by blank lines,
and mathematical expressions retain their original TeX text. `test_cases` is
an array of `{ input = ..., expected_output = ... }` tables. Example text
preserves whitespace, including trailing newlines.

Run the focused test with:
`nvim --headless -u NONE --cmd "set rtp^=." -l tests/cses.lua`.
