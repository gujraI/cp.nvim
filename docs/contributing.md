# Contributing

Install [StyLua](https://github.com/JohnnyMorganz/StyLua) and Python 3, then enable
the repository's commit hook once per checkout:

```sh
git config core.hooksPath .githooks
```

The hook formats staged Lua using `stylua.toml` and updates the staged content.
It preserves unstaged edits, including edits in partially staged files. When a
file is fully staged, the formatted version is also written to the working tree.
The generated HTML entity table is excluded. If StyLua is missing or formatting
fails, the commit stops with an error.
