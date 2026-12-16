local cses = require('cp.parsers.cses')
local source = [[
<div class="title-block"><h1>Movie &amp; Festival</h1></div>
<div class="content"><div class="md">
<p>Watch <span class="math">n</span> movies.</p><p>Choose wisely.</p>
<h1 id="input">Input</h1><p>Read <b>n</b>.</p><p>Then read movies.</p>
<h1 id="output">Output</h1><p>Print the answer.</p>
<h1 id="constraints">Constraints</h1><ul><li>1 &le; n</li><li>a &lt; b</li></ul>
<h1 id="example">Example</h1><p>Input:</p><pre>3
3 5
4 9
5 8
</pre><p>Output:</p><pre>2
</pre>
<p>Input:</p><pre>1
</pre><p>Output:</p><pre>1
</pre>
</div></div><div class="sidebar"><pre>ignored</pre></div>]]
local problem = assert(cses.parse(source))
assert(problem.title == 'Movie & Festival')
assert(problem.description == 'Watch n movies.\n\nChoose wisely.')
assert(problem.input == 'Read n.\n\nThen read movies.')
assert(problem.output == 'Print the answer.')
assert(vim.deep_equal(problem.constraints, { '1 ≤ n', 'a < b' }))
assert(vim.deep_equal(problem.test_cases, {
  { input = '3\n3 5\n4 9\n5 8\n', expected_output = '2\n' },
  { input = '1\n', expected_output = '1\n' },
}))
local numbered = assert(cses.parse([[
<div class="title-block"><h1>Permutations</h1></div>
<div class="content"><div class="md">
<h1 id="example1">Example 1</h1><p>Input:</p><pre>5</pre><p>Output:</p><pre>4 2 5 3 1</pre>
<h1 id="example2">Example 2</h1><p>Input:</p><pre>3</pre><p>Output:</p><pre>NO SOLUTION</pre>
</div></div>]]))
assert(vim.deep_equal(numbered.test_cases, {
  { input = '5', expected_output = '4 2 5 3 1' },
  { input = '3', expected_output = 'NO SOLUTION' },
}))
local missing, err = cses.parse('<html><body>Not a problem</body></html>')
assert(missing == nil and err)
assert(require('cp').cses.parser == cses)
assert(require('cp').platforms.cses.parser == cses)
print('CSES parser tests passed')
