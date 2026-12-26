# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "../lib/uzume"

class MotionTest < Minitest::Test
  def deck(source)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "deck.md")
      File.write(path, source)
      return Uzume::Build.new(path).render
    end
  end

  def test_web
    build = Uzume::Build.new("examples/motion/deck.md", target: "web", base_url: "https://example.org/talk/").render
    info = build.manifest[:frames]
    assert_equal "none", info[0][:motion]["transition"]
    assert_equal "morph", info[2][:motion]["transition"]
    assert_equal %w[title intro sample], info[1][:timeline].map { |c| c[:target] }
    assert_equal "ast", info[2][:code]["sample"]["mode"]
    calls = info[2][:code]["sample"]["moves"].select { |m| m["kind"] == "CallNode" }
    assert_equal ["puts x.upcase".size], calls.map { |m| m["length"] }
    assert_includes build.files["index.html"], 'property="og:image" content="https://example.org/talk/ogp.png"'
    assert_equal "braces", build.manifest[:ogp][:step]
    assert build.files.keys.any? { |file| file.end_with?(".woff2") }
    refute build.files.key?("preview.js")
  end

  def test_fallback
    source = "```ruby\nputs 1\n(\n```\n{: #expr}\n\n+++ replace(expr)\n\n```ruby\nputs 1\n```"
    diff = deck(source).manifest[:frames].last[:code]["expr"]
    assert_equal "lines", diff["mode"]
    assert_equal 6, diff["moves"].first["length"]
  end

  def test_precedence
    build = deck(<<~MD)
      ---
      animation: {duration: 500}
      ---
      --- {#start duration=400}
      # Test
      {: fit="false" min-size="30"}

      +++ {#next duration=250ms}

      Text
      {: enter="zoom" duration="100"}
    MD
    assert_equal [400,250], build.manifest[:frames].map { |f| f[:motion]["duration"] }
    assert_includes build.files["index.html"], 'data-fit="false"'
    assert_includes build.files["index.html"], 'data-duration="100"'
  end

  def test_only_unambiguous_matches
    auto = deck("# A\n\n---\n\n# A")
    assert_equal({"block-5"=>"block-1"}, auto.manifest[:frames].last[:matches])
    manual = deck("# A\n\n--- {match=manual}\n\n# A")
    assert_empty manual.manifest[:frames].last[:matches]
    ambiguous = deck("A\n\nA\n\n---\n\nA")
    assert_empty ambiguous.manifest[:frames].last[:matches]
  end

  def test_diagnostics
    ["# test\n\n::: timeline\n0ms missing zoom 100ms\n:::", "---\nogp: {slide: 2}\n---\n# test",
     "![missing](assets/x.png)", "# test\n{: min-size=\"0\"}", "+++ {duration=bad}\n# test"].each do |md|
      assert_raises(Uzume::Error) { deck(md) }
    end
  end
end
