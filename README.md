# cp.nvim

Fetch and parse competitive programming problems in Neovim. The command
reports the problem title. Problem display and language-specific test commands
are still in development.

## Usage

Install curl and the HTML Tree-sitter parser for CSES. No setup is required.

- `:Cp 1629` sends `1629` to the configured default platform (initially CSES).
- `:Cp cs:1629` selects CSES explicitly, regardless of the default.
- `:Cp cs1629` and `:Cp https://cses.fi/problemset/task/1629` work when CSES
  is the default. Only the CSES client interprets these formats.

Use `prefix:id` to select a platform. Unknown prefixes and empty IDs are
errors. Bare IDs and full URLs go directly to the default without guessing
the platform or retrying elsewhere.

## Register a platform

The plugin exposes `CP` globally. Use `require('cp')` to configure it before
the plugin loads. Each setup call starts from the built-ins and applies the
specified platform entries by name.

```lua
local CP = require('cp')
local client = require('cp.primitives.curl').new({ base_url = 'https://judge.example' })

CP.setup({
  default = 'myjudge',
  platforms = {
    myjudge = {
      prefix = 'mj',
      curl = {
        get_page = function(id, callback)
          if not id:match('^%d+$') then return false, 'Expected a numeric ID' end
          client:get('/problems/' .. id, { callback = callback })
          return true
        end,
      },
      parser = require('myjudge.parser'),
    },
  },
})
```

Now `:Cp 42` and `:Cp mj:42` both use `myjudge`. Omit `default` to keep
CSES as the default. Prefixes must be unique and may contain letters, digits,
underscores and hyphens.

- `curl.get_page(id, callback)` returns `true` when started or `false, error`
  for invalid input. Pass the curl response to the callback once.
- `parser.parse(page)` returns a [parsed problem](docs/cses-parser.md) or
  `nil, error`. The command runs the parser on Neovim's main loop after a
  successful request.

## Lua API

`CP.platforms` contains all registered platforms. The built-in CSES entry
is also available as `CP.cses`.

```lua
local platform, id = CP.resolve('cs:1629')
assert(platform, id)
assert(CP.get_page(platform.curl, id, vim.schedule_wrap(function(response)
  if not response.ok then return end
  local problem = assert(CP.parse(platform.parser, response.body))
  print(problem.title)
end)))
```

`CP.fetch_problem(input, callback)` combines resolution and fetching.
Its callback receives the raw response and the selected platform.
