# frozen_string_literal: true

require "test_helper"

class MarkdownTest < UiTest
  def html(text) = Views::Markdown.new(text).call

  test "renders GFM: headings, emphasis, code, tables (in their own scroll box), ``` fences" do
    out = html("## Plan\n\n*a* `b <c>`\n\n```ruby\nx < 1\n```\n\n| a | b |\n|---|---|\n| 1 | 2 |\n")

    assert_has out, '<div class="markdown">', "<h2>Plan</h2>", "<em>a</em>", "<code>b &lt;c&gt;</code>",
               "<td>1</td>", "x &lt; 1"
    assert_match %r{<pre><code class="language-ruby">x &lt; 1\n</code></pre>}, out
    assert_match %r{<div class="markdown-table">\s*<table>.*</table>\s*</div>}m, out
  end

  test "reads hard-wrapped text as GitHub does: a list right after a line, a code span across a wrap" do
    out = html("First cut:\n- list grouped\n- board\n\nRun `chorus\nlist` then -- and \"quotes\".\n")

    assert_has out, "<ul>", "<li>list grouped</li>", "<li>board</li>"
    assert_has out, "<code>chorus list</code>"
    refute_has out, "`", "–", "<br"
    assert_has out, '-- and "quotes"'
  end

  test "shows HTML in the text as text, drops comments, on* attributes and kramdown's raw output" do
    out = html("hi <b onclick=\"x()\">b</b> <script>alert(1)</script>\n\n<div onmouseover=y>d</div>\n\n<!-- c -->\n\n" \
               "{::nomarkdown}<img src=x onerror=z>{:/}\n\n*t*{: onclick=\"w()\"}\n")

    refute_match(/<(script|b|img|input)\b|onclick|onmouseover|<!--/, out)
    assert_equal 1, out.scan("<div").size # its own
    assert_has out, "alert(1)", "&lt;img src=x onerror=z&gt;", "<em>t</em>"
  end

  test "keeps http(s), mailto, paths and anchors in links, and drops any other address" do
    out = html("[a](javascript:alert(1)) [b](https://x.y) [c](../notes/n.md) [d](#t) [e](mailto:a@b) [f](data:x)")

    assert_has out, "<a>a</a>", '<a href="https://x.y">b</a>', '<a href="../notes/n.md">c</a>',
               '<a href="#t">d</a>', '<a href="mailto:a@b">e</a>', "<a>f</a>"
  end

  test "shows a task line's box" do
    out = html("- [x] T001 done\n- [ ] T002 not\n")
    assert_match %r{<li[^>]*>☑ T001 done</li>}, out
    assert_match %r{<li[^>]*>☐ T002 not</li>}, out
    refute_has out, "<input"
  end

  test "puts a ```mermaid fence in a diagram box for the diagram controller, its source as text" do
    out = html("```mermaid\nflowchart LR\n  A[<b>x</b>] --> B\n```\n{: onclick=\"x()\"}\n\n```ruby\nx\n```\n")

    assert_match(/<div class="diagram" data-controller="diagram">\s*<pre><code class="language-mermaid">/, out)
    assert_has out, "A[&lt;b&gt;x&lt;/b&gt;] --&gt; B"
    refute_has out, "onclick"
    assert_equal 1, out.scan('data-controller="diagram"').size # not the ruby one
  end
end
