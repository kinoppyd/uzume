# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "../lib/uzume"

class ComponentsTest < Minitest::Test
  def build(source)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "deck.md")
      File.write(path, source)
      return Uzume::Build.new(path)
    end
  end

  def test_globals_are_validated_and_assets_included
    live = Uzume::Build.new(File.join(Uzume::ROOT, "examples/live/deck.md")).render
    assert_equal [{type:"irb", lifecycle:"suspend", trigger:"i"}], live.manifest[:globals]
    %w[components.js components.css worker.js irb.rb spectrogram.rb picoruby.js picoruby.wasm].each do |name|
      assert live.files.key?(name), name
    end
    assert_equal "split", live.manifest[:frames][1][:layout]
    assert_equal ["ruby"], live.manifest[:frames][2][:slots]["media"]
    assert_equal ["mic"], live.manifest[:frames][3][:slots]["body"].last(1)
    assert_includes live.files["index.html"], 'data-uzume="spectrogram" data-life="destroy"'
  end

  def test_directives_preserve_lines_and_fenced_code
    text = <<~MD
      # テスト
      ::: irb
      id: repl
      slot: left
      :::
      ::: spectrogram
      slot: right
      lifecycle: persistent
      :::
      +++ remove(repl)
      +++
      ~~~markdown
      ::: irb
      :::
      ~~~
    MD
    parser = Uzume::Parser.new(text)
    states = Uzume::States.for(parser.parse.pages.first)
    assert_equal [1,2,6], states[0].map(&:line)
    assert_equal %w[heading component component], states[0].map(&:type)
    assert_equal ["left","right"], states[0].drop(1).map(&:slot)
    assert_equal %w[heading component], states[1].map(&:type)
    assert_equal "code", states.last.last.type
    assert_includes states.last.last.html, "::: irb"
    assert_equal 12, states.last.last.line
    assert_includes parser.with_ids, "::: irb\nid: repl"
    assert_equal "columns", build(text).manifest[:frames].first[:layout]
  end

  def test_irb_input_modes
    html = build(<<~MD).render.files.fetch("index.html")
      ---
      design:
        irb-input: field
      globals:
        - component: picoruby-irb
          trigger: i
          input: terminal
      ---
      # Demo

      ::: irb
      input: field
      :::
    MD
    assert_includes html, '&quot;irb-input&quot;:&quot;field&quot;'
    assert_includes html, 'data-uzume="irb" data-life="destroy" data-input="field"'
    assert_includes html, 'data-trigger="i" data-uzume="irb" data-life="destroy" data-input="terminal"'
    assert_raises(Uzume::Error) { build("---\ndesign: {irb-input: invalid}\n---\n# Demo") }
  end

  def test_bad_configurations_report_errors
    ["# test\n::: irb\nfoo: 1\n:::",
     "text\n::: irb\ninput: invalid\n:::",
     "text\n::: spectrogram\ninput: terminal\n:::",
     "text\n::: irb\nlifecycle: unknown\n:::",
     "text\n::: spectrogram\nsource: file\n:::",
     "text\n::: spectrogram\nid: 123\n:::",
     "text\n::: irb\nid: [\n:::",
     "text\n::: irb\n"].each do |source|
      error = assert_raises(Uzume::Error) { build(source) }
      assert_equal 2, error.line
    end
    ["[{component: irb, trigger: ArrowRight}]",
     "[{component: irb, trigger: i, input: invalid}]",
     "[{component: irb, trigger: i}, {component: irb, trigger: I}]",
     "[{component: nope, trigger: x}]"].each do |globals|
      assert_raises(Uzume::Error) { build("---\nglobals: #{globals}\n---\n# Title") }
    end
  end
end
