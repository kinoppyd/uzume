# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/uzume"

class AdvancedTest < Minitest::Test
  def test_units_and_stagger
    frames = Uzume::Build.new("examples/advanced/deck.md").manifest[:frames]
    assert_equal [nil, "char", "item"], frames[1][:timeline].map { |cue| cue[:unit] }
    assert_equal 480, frames[1][:timeline].last[:stagger]
    assert_equal [nil, "word", "line"], frames[2][:timeline].map { |cue| cue[:unit] }
  end

  def test_timeline_diagnostics
    ["unit=char", "stagger=1ms", "unit=x stagger=50ms", "unit=item stagger=0ms",
     "unit=line stagger=1ms", "unit=word stagger=-1ms", "unit=char stagger=30ms unit=char"].each do |flags|
      error = assert_raises(Uzume::Error) do
        page = Uzume::Parser.new("# test {#t}\n\n::: timeline\n0ms t fade 100ms #{flags}\n:::").parse.pages.first
        Uzume::Layouts.new(Dir["themes/default/layouts/*.html"]).frames(page)
      end
      assert_equal 4, error.line
    end
  end
end
