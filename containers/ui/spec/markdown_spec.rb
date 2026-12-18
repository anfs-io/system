# frozen_string_literal: true

RSpec.describe Views::Markdown do
  def html(text) = described_class.new(text).call

  it "renders GFM: headings, emphasis, code, tables (in their own scroll box), ``` fences" do
    out = html("## Plan\n\n*a* `b <c>`\n\n```ruby\nx < 1\n```\n\n| a | b |\n|---|---|\n| 1 | 2 |\n")

    expect(out).to include('<div class="markdown">', "<h2>Plan</h2>", "<em>a</em>", "<code>b &lt;c&gt;</code>",
                           "<td>1</td>", "x &lt; 1")
    expect(out).to match(%r{<pre><code class="language-ruby">x &lt; 1\n</code></pre>})
    expect(out).to match(%r{<div class="markdown-table">\s*<table>.*</table>\s*</div>}m)
  end

  it "reads hard-wrapped text as GitHub does: a list right after a line, a code span across a wrap" do
    out = html("First cut:\n- list grouped\n- board\n\nRun `chorus\nlist` then -- and \"quotes\".\n")

    expect(out).to include("<ul>", "<li>list grouped</li>", "<li>board</li>")
    expect(out).to include("<code>chorus list</code>")
    expect(out).not_to include("`", "–", "<br")
    expect(out).to include('-- and "quotes"')
  end

  it "shows HTML in the text as text, drops comments, on* attributes and kramdown's raw output" do
    out = html("hi <b onclick=\"x()\">b</b> <script>alert(1)</script>\n\n<div onmouseover=y>d</div>\n\n<!-- c -->\n\n" \
               "{::nomarkdown}<img src=x onerror=z>{:/}\n\n*t*{: onclick=\"w()\"}\n")

    expect(out).not_to match(/<(script|b|img|input)\b|onclick|onmouseover|<!--/)
    expect(out.scan("<div").size).to eq(1) # its own
    expect(out).to include("alert(1)", "&lt;img src=x onerror=z&gt;", "<em>t</em>")
  end

  it "keeps http(s), mailto, paths and anchors in links, and drops any other address" do
    out = html("[a](javascript:alert(1)) [b](https://x.y) [c](../notes/n.md) [d](#t) [e](mailto:a@b) [f](data:x)")

    expect(out).to include("<a>a</a>", '<a href="https://x.y">b</a>', '<a href="../notes/n.md">c</a>',
                           '<a href="#t">d</a>', '<a href="mailto:a@b">e</a>', "<a>f</a>")
  end

  it "shows a task line's box" do
    out = html("- [x] T001 done\n- [ ] T002 not\n")
    expect(out).to match(%r{<li[^>]*>☑ T001 done</li>}).and match(%r{<li[^>]*>☐ T002 not</li>})
    expect(out).not_to include("<input")
  end

  it "puts a ```mermaid fence in a diagram box for the diagram controller, its source as text" do
    out = html("```mermaid\nflowchart LR\n  A[<b>x</b>] --> B\n```\n{: onclick=\"x()\"}\n\n```ruby\nx\n```\n")

    expect(out).to match(/<div class="diagram" data-controller="diagram">\s*<pre><code class="language-mermaid">/)
    expect(out).to include("A[&lt;b&gt;x&lt;/b&gt;] --&gt; B")
    expect(out).not_to include("onclick")
    expect(out.scan('data-controller="diagram"').size).to eq(1) # not the ruby one
  end
end
