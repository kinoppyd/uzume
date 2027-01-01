# frozen_string_literal: true

require "tmpdir"
require_relative "../lib/uzume"
require_relative "bridge"
require_relative "corpus"

Uzume::Native.executable = File.expand_path(ARGV.fetch(0, "release/uzume"))

module CountHTML
  def convert(operation, items)
    (@batches ||= []) << operation unless items.empty?
    super
  end

  def batches
    @batches || []
  end
end
Uzume::HTML.singleton_class.prepend(CountHTML)

def build(path)
  result = Uzume::Build.new(path).render
  result.files.values_at("index.html", "manifest.json")
rescue Uzume::Error => e
  [e.line, e.message]
end

slot = '<slot name="body" accepts="*" arity="0..*"></slot>'
custom = %(<section data-priority="5"><div class="inner">#{slot}</div></section>\n)
fast = {
  quote: ["# A\n+++\n> comment\n+++ reset\n# A", nil],
  link: ["# A\n\n[link](https://example.org/)\n---\n# A", nil],
  reserve: ["--- {reserve=true}\n# A\n+++\nB\n+++\nC", nil],
  columns: [<<~MD, nil],
    --- {layout=columns}
    # 見出し

    First
    {: #a slot="left" fit="false" enter="fade-up" min-size="16"}

    +++ replace(a)
    Second
    {: slot="right"}

    +++ remove(a)
  MD
  custom: ["--- {layout=local}\n# A\n\nB\n{: #b match=\"manual\"}\n---\nB", custom],
  code: [<<~'MD', nil],
    ```rb
    puts "<slot> &amp; \" ' </code>"
    ```
    {: #c}
    +++ replace(c)
    ```ruby
    puts "<slot> &amp; \" ' changed"
    ```
  MD
  image: ["# 写真\n\n![日本語](assets/a.png?v=1#ok)", nil],
  missing: ["--- {reserve=true}\n# 写真\n+++\n![](assets/no.png)", nil],
  priority: ["# T", custom.sub('"5"', '"x"')],
  duplicate: ["# T", "<div>#{slot}#{slot}</div>"],
  range: ["# T", custom.sub("0..*", "3..1")],
  invalid_fit: ["A\n{: fit=\"no\"}", nil],
  invalid_match: ["B\n{: match=\"bad\"}", nil],
  invalid_size: ["B\n{: min-size=\"0\"}", nil]
}
fallback = {
  mixed: ["# A\n+++\n~~comment~~\n+++ reset\n# A", nil],
  template: ["--- {layout=local}\nA", "<section><!-- marker -->#{slot}</section>"],
  missing_custom: ["--- {layout=local}\nA", "<div><img src='unknown'>#{slot}</div>"],
  malformed: ["# A", "<div>#{slot}</div><div></div>"],
  rich: ["# A\n\n[link][url]\n\n[url]: https://example.org/\n---\n# A", nil]
}
Dir.mktmpdir do |root|
  Corpus.groups.each do |group, paths|
    paths.each do |path|
      result = Uzume::Build.new(File.join(Corpus::ROOT, path))
      abort "Uncertified frame: #{path}" unless result.frame_code.all?
    end
    abort "HTML5 adapter during #{group}: #{Uzume::HTML.batches}" unless Uzume::HTML.batches.empty?
    puts "PASS #{group}: #{paths.size} decks without HTML5 adapter"
  end
  paths = fast.merge(fallback).to_h do |name, (source, template)|
    dir = File.join(root, name.to_s)
    Dir.mkdir(dir)
    Dir.mkdir("#{dir}/layouts")
    Dir.mkdir("#{dir}/assets")
    File.write("#{dir}/deck.md", source)
    File.write("#{dir}/assets/a.png", "fixture")
    File.write("#{dir}/layouts/local.html", template) if template
    [name, "#{dir}/deck.md"]
  end
  large = (1..120).map do |i|
    "--- {#p#{i} reserve=true}\n# P #{i}\n" + (1..10).map { |j| "+++\n\n内容 #{j}\n" }.join
  end.join
  large_path = File.join(root, "large.md")
  File.write(large_path, large)
  large_build = Uzume::Build.new(large_path).render
  abort "Missing frames" unless large_build.manifest.fetch(:frames).size == 1320
  actual = {}
  fast.each_key { |key| actual[key] = build(paths[key]) }
  abort "Unexpected HTML5 adapter during compiled renders" unless Uzume::HTML.batches.empty?
  abort "Reserve did not hide content" unless actual[:reserve].first.to_s.include?('inert=""')
  abort "Missing reserved image went unnoticed" unless actual[:missing].first == 1
  fallback.each_key { |key| actual[key] = build(paths[key]) }
  abort "Expected HTML5 adapter" unless Uzume::HTML.batches.uniq.sort == %w[frames markdown templates]

  Uzume.send(:remove_const, :Native)
  # Keep parse5 as the independent reference for custom and standard layouts.
  UzumeDOM.define_singleton_method(:templates) { |texts| Array.new(texts.size) }
  abort "Large deck differs" unless large_build.files == Uzume::Build.new(large_path).render.files
  puts "PASS 1,320 complete frames including reserved blocks"
  paths.each do |key, path|
    expected = build(path)
    next if actual[key] == expected
    a, b = actual[key].to_s, expected.to_s
    index = (0...[a.size,b.size].max).find { |i| a[i] != b[i] } || 0
    abort "#{key} differs at #{index}: #{a[index, 160].inspect} vs #{b[index, 160].inspect}"
  end
  puts "PASS #{fast.size} DOM cases without HTML5 adapter and #{fallback.size} mixed/HTML5 cases"
end
