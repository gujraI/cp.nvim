local html = require('cp.primitives.html')
local content = require('cp.primitives.html.content')
local source = '<main><p> text <strong> strong &amp; text </strong> <!-- comment --> <br/> end &#39; &#x1F600; &unknown; </p><div><i></i> \n <b></b></div><script>if (a < b && c) x++;</script><style>p { color: red; }</style><hr/></main>'
local doc = assert(html.parse(source))
local p = doc:findByTag('p')[1]
assert(content.inner_html(p, source) == ' text <strong> strong &amp; text </strong> <!-- comment --> <br/> end &#39; &#x1F600; &unknown; ')
assert(content.text_content(p, source) == " text  strong & text    end ' 😀 &unknown; ")
local div = doc:findByTag('div')[1]
assert(content.text_content(div, source) == ' \n ')
assert(content.text_content(doc:findByTag('script')[1], source) == 'if (a < b && c) x++;')
assert(content.text_content(doc:findByTag('style')[1], source) == 'p { color: red; }')
assert(content.inner_html(doc:findByTag('hr')[1], source) == '')
assert(content.text_content(doc:findByTag('hr')[1], source) == '')
local value, err = content.text_content(doc.root, source)
assert(value == nil and err)
local entities_source = '<p>&lt;&gt;&quot;&apos;&nbsp;&NotEqualTilde;&#0;&#xD800;&#x110000;</p>'
local entities_doc = assert(html.parse(entities_source))
assert(content.text_content(entities_doc:findByTag('p')[1], entities_source) == '<>"\'\194\160≂̸���')
print('HTML content tests passed')
