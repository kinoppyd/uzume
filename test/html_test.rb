# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/uzume"

class HTMLTest < Minitest::Test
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
