# frozen_string_literal: true

require "tmpdir"
require_relative "../lib/uzume"
require_relative "bridge"
require_relative "corpus"
Uzume::Native.executable = File.expand_path(ARGV.fetch(0, "release/uzume"))

module CountSource
  def convert(requests)
    results = super
    if @counts
      requests.zip(results).each do |(kind, text), result|
        abort "Unexpected fallback: #{kind} #{text[0, 120].inspect}" unless result
        @counts[kind] += 1
      end
    end
    results
  end

  def count
    @counts = Hash.new(0)
    yield
    @counts
  ensure
    @counts = nil
  end
end
Uzume::Native.singleton_class.prepend(CountSource)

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
    +++
    ```
    +++

    追加<br>
    **ステップ**
    {: enter="chars" duration="750"}
  DECK
  File.write(File.join(dir, "animations.js"), "// test")
  before = $LOADED_FEATURES.dup
  actual = {}
  Corpus.groups.each do |group, files|
    paths = files.map { |path| File.join(Corpus::ROOT, path) }
    %w[presentation web].each do |target|
      counts = Uzume::Native.count do
        paths.each { |path| actual[[path, target]] = render(path, target) }
      end
      puts "PASS #{group} #{target}: #{paths.size} decks without fallback #{counts}"
    end
  end
  %w[presentation web].each { |target| actual[[extra, target]] = render(extra, target) }
  loaded = ($LOADED_FEATURES - before).grep(%r{/(?:yaml|kramdown|erb)\.rb$})
  abort "Unexpected fallback: #{loaded}" unless loaded.empty?

  direct = [["yaml", "number: 123\nflags: [true, false, null]"], ["markdown", "# Hi\n\n- **hello**"]]
  expected = [{"number"=>123, "flags"=>[true, false, nil]},
              [[1, "<h1>Hi</h1>"], [3, "<ul>\n  <li><strong>hello</strong></li>\n</ul>"]]]
  settings, blocks = Uzume::Native.convert(direct)
  abort "Native parser failed" unless [settings, blocks.map { |b| b.values_at("location", "html") }] == expected

  supported = [
    "\n**Markdown** で書くと、\n自動で配置。\n\n次\n",
    "A<br>\nB<br />\nC  \nD\\\nE",
    "\nこの行は `+++` で追加。\n{: enter=\"chars\" duration=\"750\"}\n\n",
    "> 継続は力なり\n> **引用**\n\n出典",
    "| 左 | 右 | 中央 | 通常 |\n|:---|---:|:---:|---|\n|a\\|b|`a&b`|**太字**||\n|1|2|3|4|",
    "a | b\n---|---\n1 | 2\n{: #table}",
    "[**Ruby**](https://example.org/) と **a `b`** と *italic*",
    "<kbd>Enter</kbd> と <b>html</b>"
  ]
  converted = Uzume::Native.convert(supported.map { |s| ["markdown", s] })
  ruby_sources = ["puts '🍣'\n日本語.strip", "x = [1, 2].map { |n| n + 1 }", "x = ("]
  ruby_sources.each do |source|
    abort "libprism differs: #{source}" unless Uzume::Native.nodes(source) == Uzume::CodeDiff.ruby_nodes(source)
  end
  keys = %w[location type html attrs]
  fixed = [
    [2, "text", "<p><strong>Markdown</strong> で書くと、\n自動で配置。</p>"],
    [1, "text", "<p>A<br>\nB<br>\nC<br>\nD<br>\nE</p>"],
    [2, "text", %(<p data-duration="750" data-enter="chars">この行は <code>+++</code> で追加。</p>)],
    [1, "quote", "<blockquote>\n  <p>継続は力なり\n<strong>引用</strong></p>\n</blockquote>"]
  ]
  fixed.each_with_index do |expected_block, i|
    abort "Block #{i}: #{converted[i]}" unless converted[i]&.first&.values_at(*keys.take(3)) == expected_block
  end
  abort "Wrong quote boundary" unless converted[3].last.values_at("location", "html") == [4, "<p>出典</p>"]

  unsupported = ["- 1. nested", "- a\n\n- b", "a\n- b", "a\n===", "> > nested", "> a\nlazy",
                 "*hi**hi*", "|a|b|\n|---|---|\n|-|-|",
                 "a | b\n---|---\n1 | 2 | 3", "a\n\n[ref][id]\n\n[id]: url", "~~del~~",
                 "![img](pic.png \"title\")", "<b id='x'>html</b>", "~~~\na\n~~~", "a &amp; b", "***bold***"]
  yaml = ["a: !!binary /w==", "a: &id 1\nb: *id", "a: !ruby/object:Foo {}", "a: [", "a: 2026-01-02",
          "a: 1_000_000_000_000_000_000_000", "a: {on: value}", "a: 1.25"]
  requests = unsupported.map { |s| ["markdown", s] } + yaml.map { |s| ["yaml", s] }
  abort "Unsafe conversion" unless Uzume::Native.convert(requests).all?(&:nil?)
  samples = unsupported + yaml.map { |s| "---\n#{s}\n---\n# X" } +
            ["# A\n\n::: irb\nid: [\n:::", "# A\n\n::: irb\nid: 'x'\n:::\n\n> hi"]
  parsed = samples.map { |s| parse(s) }
  abort "Missing component YAML diagnostic" unless parsed[-2].first == 3 && parsed[-2].last.include?("line 2")
  require "yaml"
  scalars = ["a: [true, false, yes, off, null, ~, 'true', '42']", "a: [0x1A, 01, 08, 1_000, 2147483647]",
             "a: {text: 日本語, nested: [1, null]}"]
  values = Uzume::Native.convert(scalars.map { |s| ["yaml", s] })
  scalars.each_with_index do |s, i|
    abort "YAML type differs: #{s}" unless values[i].eql?(YAML.safe_load(s))
  end

  # Force the independent Kramdown reference even for documents now
  # supported by the shared parser in development Ruby.
  Uzume.send(:remove_const, :Native)
  UzumeSource.define_singleton_method(:markdown) { |_text| nil }
  Uzume::Markdown.fallback(supported).each_with_index do |nodes, i|
    rows = converted[i]&.map { |node| node.slice(*keys) }
    abort "#{supported[i]}: #{rows.inspect} vs #{nodes.inspect}" unless rows == nodes
  end
  actual.each do |args, files|
    abort "Output differs: #{args}" unless files == render(*args)
  end
  samples.each_with_index do |s, i|
    abort "Fallback differs: #{s}" unless parsed[i] == parse(s)
  end
  puts "PASS #{actual.size} HTML/manifest comparisons, #{supported.size} GFM samples and #{samples.size} compatibility cases"
end
