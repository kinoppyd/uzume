# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/uzume"

class HTMLTest < Minitest::Test
  def test_highlight_metadata_preserves_repetitions_and_reserved_blocks
    source = "```rb\nputs '<&🍣'\n```\n{: file=\"a.rb\" start=\"3\"}"
    parser = Uzume::Parser.new("--- {reserve=true}\n#{source}\n+++\n#{source}")
    deck = parser.parse
    layouts = Uzume::Layouts.new(Dir["#{Uzume.root}/themes/default/layouts/*.html"], fragments: parser.fragments)
    frames = layouts.render_pages(deck.pages).map(&:last)
    assert_equal [2, 2], layouts.frame_code.map(&:size)
    assert_equal Uzume::Design.highlight(frames, {}), Uzume::Design.highlight(frames, {}, layouts.frame_code)
  end

  def test_shared_markdown_pass_matches_kramdown
    source = <<~'MD'
      **Markdown** で書くと、
      自動で配置。<br>
      次の行
      {: #intro enter="chars" duration="750"}

      > [**Ruby**](https://example.org/) と <kbd>Enter</kbd>

      | 左 | 中 | 右 |
      |:---|:---:|---:|
      |a\|b|`a&b`|12|
    MD
    nodes = UzumeSource.markdown(source)
    assert_equal %w[text quote table], nodes.map { |n| n.fetch("type") }
    assert_equal Uzume::Markdown.fallback([source]).first,
                 nodes.map { |n| n.slice("location", "type", "html", "attrs") }
  end

  def test_reference_links_fall_back_as_a_whole_document
    source = "前文\n次の行\n\n[参照][id]\n\n[id]: https://example.org/"
    assert_nil UzumeSource.markdown(source)
    blocks = Uzume::Parser.new(source).parse.pages.first.steps.first.blocks
    assert_equal [1, 4], blocks.map(&:line)
    assert_equal '<p><a href="https://example.org/">参照</a></p>', blocks.last.html
  end

  def test_html5_blocks_preserve_entities_and_attributes
    blocks = Uzume::Markdown.blocks(<<~'MD', 7)
      [A & B](https://example.org/)
      {: #first enter="fade" slot="left" fit="false"}

      ![説明](assets/demo.png "caption")

      | h | v |
      |---|---|
      | A | B |
    MD
    assert_equal %w[text image table], blocks.map(&:type)
    assert_equal ["first", "left", 7], blocks.first.to_h.values_at(:id, :slot, :line)
    assert_equal '<p data-enter="fade" data-fit="false"><a href="https://example.org/">A &amp; B</a></p>', blocks.first.html
    assert_includes blocks.last.html, "<tbody>"
  end

  def test_frame_metadata_ignores_reserved_blocks_but_keeps_their_images
    template = "<section><!-- keep --><slot name='body'></slot></section>"
    html = <<~HTML
      <div class="block text" data-key="hidden" inert><img src="a.png"></div>
      <div class="block code" data-key="sample"><pre data-match="manual"><code class="language-rb">a &lt; b</code></pre></div>
      <div class="block text" data-key="nested"><slot name="body">content</slot></div>
    HTML
    frame = Uzume::HTML.convert("frames", [[template, {"body"=>html}]]).first
    assert_equal ["a.png"], frame["images"]
    assert_equal %w[sample nested], frame["blocks"].map(&:first)
    assert_equal ["manual", "a < b", "rb"], frame["blocks"].first.last(3)
    assert_includes frame["html"], '<slot name="body">content</slot>'
  end
end
