# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/uzume"

class LayoutsTest < Minitest::Test
  NAMES = %w[cover section body message ending split columns code compare terminal demo
             image fullscreen gallery background diagram profile agenda quote number timeline table cards].freeze

  def frames(source)
    deck = Uzume::Parser.new(source).parse
    Uzume::Layouts.new(Dir["themes/default/layouts/*.html"]).render_pages(deck.pages)
  end

  def test_catalogue_and_explicit_selection
    source = File.read("examples/layouts/deck.md")
    assert_equal NAMES, frames(source).map { |info,_| info[:layout] }
    explicit = source.gsub(/^--- \{#(\w+)([^}]*)\}/) do
      "--- {layout=#{$1}#{$2.sub(/ layout=\w+/, '')}}"
    end
    assert_equal NAMES, frames(explicit).map { |info,_| info[:layout] }
    assert_equal "title", frames("# Compatible").first.first[:layout]
    assert_equal "body", frames("# Intro\n\nText").first.first[:layout]
  end

  def test_media_and_columns
    assert_includes frames(%(--- {layout=fullscreen}\n<video controls src="assets/talk.mp4"></video>)).first.last, "<video"
    info, = frames("--- {layout=columns}\n# A\n\nOne\n\nTwo\n\nThree").first
    assert_equal 3, info[:slots]["items"].size
    assert_equal "columns", frames("Hi\n{: slot=\"third\"}").first.first[:layout]
    assert_equal "4:8", frames("# Test\n\nCode\n\n::: irb\n:::\n").first.first[:ratio]
  end

  def test_stable_slots_and_overrides
    states = frames(<<~MD)
      --- {layout=split ratio=7:5 align=right margin=standard variant=question}
      # Test

      One
      {: #a}

      ```ruby
      puts 1
      ```

      +++ replace(a) {variant=answer}
      Two

      +++ remove(a)

      +++ reset
      # New
    MD
    assert_equal %w[question answer answer answer], states.map { |f,_| f[:variant] }
    assert_equal %w[0 0 0 1], states.map { |f,_| f[:group] }
    assert_equal %w[7:5 right standard], states.first.first.values_at(:ratio,:align,:margin)
    assert_includes states[1].last, "Two"
    assert_empty states[2].first[:slots]["body"]
    assert_includes states[2].last, 'aria-hidden="true"'
    refute_includes states[3].last, 'aria-hidden'
    refute_includes frames("--- {reserve=false}\nA\n+++\nB").first.last, "<p>B</p>"
  end

  def test_invalid_options_and_slots
    ["margin=none","ratio=4:5","ratio=4:8","align=bottom","variant=custom",
     "layout=gallery","layout=compare","layout=demo","layout=table"].each do |option|
      assert_raises(Uzume::Error) { frames("--- {#{option}}\n# Heading") }
    end
  end
end
