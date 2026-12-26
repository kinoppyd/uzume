# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/uzume"

class AuthoringTest < Minitest::Test
  IRB = <<~MD
    ---
    globals:
      - component: irb
        trigger: i
    ---
  MD

  def parse(source)
    Uzume::Parser.new(source).parse
  end

  def test_breaks_preserve_code
    html = parse("# 一<br>二<br/>三<br />`<br>`").pages.first.steps.first.blocks.first.html
    assert_equal "<h1>一<br>二<br>三<br><code>&lt;br&gt;</code></h1>", html
  end

  def test_pdf_selection
    parser = Uzume::Parser.new(<<~MD)
      --- {#a step=one pdf=three,one}
      # A
      +++ {#two}
      B
      +++ {#three}
      C
      --- {#b pdf=all}
      # D
      +++
      E
      --- {#c pdf=last}
      # F
    MD
    deck = parse(parser.with_ids)
    layouts = Uzume::Layouts.new(Dir["#{Uzume::ROOT}/themes/default/layouts/*.html"])
    frames = layouts.render_pages(deck.pages).map(&:first)
    assert_equal [true, false, true, true, true, nil], frames.map { |frame| frame[:pdf] }
    assert_equal 6, frames.size
  end

  def test_pdf_errors
    %w[foo bar,bar bar, ,bar].each do |value|
      error = assert_raises(Uzume::Error) { parse("--- {pdf=#{value}}\n# Title\n+++ {#bar}\nEnd") }
      assert_equal 1, error.line
    end
    assert_raises(Uzume::Error) { parse("# Title\n+++ {pdf=all}\nEnd") }
  end

  def test_irb_examples
    blocks = parse(IRB + <<~MD).pages.first.steps.first.blocks
      ```ruby
      1 < 2
      ```
      {: irb="i"}

      ```ruby
      puts "<br>"
      ```
      {: irb-lines="i"}
    MD
    assert_includes blocks.first.html, 'data-irb="i"'
    assert_includes blocks.last.html, 'data-irb-lines="i"'
    assert_includes blocks.last.html, '&lt;br&gt;'
  end

  def test_irb_errors
    code = "```ruby\na = 1\n```"
    ["text\n{: irb=\"i\"}", "#{code}\n{: irb=\"x\"}", "#{code}\n{: irb=\"i\" irb-lines=\"i\"}",
     "#{code.sub('ruby', 'js')}\n{: irb=\"i\"}", "#{code.sub('a = 1','x'*4097)}\n{: irb-lines=\"i\"}"].each do |fragment|
      error = assert_raises(Uzume::Error) { parse(IRB + fragment) }
      assert_equal 6, error.line
    end
    assert_raises(Uzume::Error) { parse("#{code}\n{: irb=\"i\"}") }
  end
end
