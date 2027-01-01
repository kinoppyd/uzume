# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "../lib/uzume"

class DesignTest < Minitest::Test
  def build(source)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "deck.md")
      File.write(path, source)
      File.write(File.join(dir, "design.yml"), "tokens:\n  irb-radius: 6px\n")
      return Uzume::Build.new(path).render
    end
  end

  def test_settings_are_layered_and_escaped
    result = build(<<~'MD')
      ---
      theme: ruby-terminal
      design:
        prompt: '<ruby>'
        tokens:
          zoom-duration: 180ms
      ---
      # Demo

      ```erb
      <%= user %>
      ```
      {: filename="view.html.erb" start="21" highlight="21"}
    MD
    css = result.files.fetch("theme.css")
    %w[--irb-blur:16px --irb-radius:6px --zoom-duration:180ms].each { |text| assert_includes css, text }
    html = result.files.fetch("index.html")
    assert_includes html, 'data-label="view.html.erb"'
    assert_includes html, 'data-n="21" class="marked"'
    assert_includes html, '&lt;ruby&gt;'
    assert_includes html, '--dark:'
    refute_includes html, '<%= user %>'
    refute result.files.key?("parser.wasm")
  end

  def test_unknown_language_is_readable_and_does_not_execute_markup
    html = build("```unknownlang\n<script>alert(1)</script>\n```").files["index.html"]
    assert_includes html, '&lt;script&gt;alert(1)&lt;/script&gt;'
  end

  def test_rejects_invalid_metadata
    ["--- {zoom=missing}\n# Title", "--- {scheme=none}\n# Title",
     "Text\n{: highlight=\"3-1\"}", "---\ndesign: {tokens: {accent: 'red;}'}}\n---\n# A"].each do |source|
      assert_raises(Uzume::Error) { build(source) }
    end
  end

  def test_irb_assets_and_footer
    result = Uzume::Build.new("examples/design/deck.md").render
    assert_equal "footer", result.manifest[:globals].last[:display]
    assert_equal %w[stripe circle steps none], result.manifest[:frames].filter_map { |f| f[:motion]["zoom"] }
    assert result.files.key?("parser.wasm")
    bindings = JSON.parse(result.files["prism.json"])
    assert_equal 7, bindings.size
    assert bindings.keys.all? { |f| f.start_with?("gems/prism-") }
    assert_includes bindings.keys, "gems/prism-2.1.0/lib/prism/serialize.rb"
    refute result.files.key?("irb-gems.json")
    refute result.files["parser.js"].include?("worker environment detected but not enabled")
  end
end
