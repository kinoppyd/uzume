# frozen_string_literal: true

require "tmpdir"
require_relative "../lib/uzume"
require_relative "bridge"
Uzume::Native.executable = File.expand_path(ARGV.fetch(0, "release/uzume"))

def render(path, target)
  build = Uzume::Build.new(path, target: target, base_url: "https://example.org/talk/")
  build.render(preview: target == "presentation", live: true)
  build.files.values_at("index.html", "manifest.json")
end

def parse(text)
  Uzume::Parser.new(text).parse
rescue Uzume::Error => e
  [e.line, e.message]
end

paths = Dir[File.expand_path("../examples/*/deck.md", __dir__)]
# The full catalogue deliberately includes GFM quotes and a pipe table.
catalogue = File.expand_path("../examples/layouts/deck.md", __dir__)
abort "Missing layout catalogue" unless paths.delete(catalogue)
abort "Missing examples" if paths.empty?
paths << File.expand_path("../talks/uzume/deck.md", __dir__)
Dir.mktmpdir do |dir|
  extra = File.join(dir, "deck.md")
  File.write(extra, <<~'DECK')
    ---
    title: "日本語 <>&'\""
    description: 'a & b <test> 🎉'
    canvas: {width: 960, height: 540}
    ---
    # 見出し {#title}

    **説明** と `<tag> & "quote"`
    {: #note}

    ```ruby
    puts "<>&"
    ```
  DECK
  File.write(File.join(dir, "animations.js"), "// test")
  cases = (paths + [extra]).product(%w[presentation web])
  before = $LOADED_FEATURES.dup
  actual = cases.map { |args| render(*args) }
  loaded = ($LOADED_FEATURES - before).grep(%r{/(?:yaml|kramdown|erb)\.rb$})
  abort "Unexpected fallback: #{loaded}" unless loaded.empty?

  direct = [["yaml", "number: 123\nflags: [true, false, null]"], ["markdown", "# Hi\n\n- **hello**"]]
  expected = [{"number"=>123, "flags"=>[true, false, nil]},
              [[1, "<h1>Hi</h1>"], [3, "<ul>\n  <li><strong>hello</strong></li>\n</ul>"]]]
  settings, blocks = Uzume::Native.convert(direct)
  abort "Native parser failed" unless [settings, blocks.map { |b| b.values_at("location", "html") }] == expected

  unsupported = ["- 1. nested", "- a\n\n- b", "a\nb", "[a](url)", "> quote", "a | b\n---|---\n1 | 2",
                 "![img](pic.png \"title\")", "<b>html</b>", "~~~\na\n~~~", "a &amp; b", "*italic*"]
  yaml = ["a: !!binary /w==", "a: &id 1\nb: *id", "a: !ruby/object:Foo {}", "a: [", "a: 2026-01-02",
          "a: 1_000_000_000_000_000_000_000", "a: {on: value}", "a: 1.25"]
  requests = unsupported.map { |s| ["markdown", s] } + yaml.map { |s| ["yaml", s] }
  abort "Unsafe conversion" unless Uzume::Native.convert(requests).all?(&:nil?)
  samples = unsupported + yaml.map { |s| "---\n#{s}\n---\n# X" } +
            ["# A\n\n::: irb\nid: [\n:::", "# A\n\n::: irb\nid: 'x'\n:::\n\n> hi"]
  parsed = samples.map { |s| parse(s) }

  mixed = render(catalogue, "presentation")
  # Switch this isolated test process back to the development backend.
  Uzume.send(:remove_const, :Native)
  abort "Layout catalogue differs" unless mixed == render(catalogue, "presentation")
  puts "PASS native and fallback assembly of all 23 layouts"
  cases.each_with_index do |args, i|
    abort "Output differs: #{args}" unless actual[i] == render(*args)
  end
  samples.each_with_index do |s, i|
    abort "Fallback differs: #{s}" unless parsed[i] == parse(s)
  end
  puts "PASS #{cases.size} HTML/manifest comparisons without runtime ERB, YAML or Kramdown; #{samples.size} fallback cases"
end
