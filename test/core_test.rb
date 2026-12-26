# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "../lib/uzume"

class CoreTest < Minitest::Test
  def parse(md)
    Uzume::Parser.new(md).parse
  end

  def frames(md)
    layouts = Uzume::Layouts.new(Dir["#{Uzume::ROOT}/themes/default/layouts/*.html"])
    parse(md).pages.flat_map { |page| layouts.frames(page) }
  end

  def test_cumulative_example
    deck = parse("# Rubyの特徴\n\n- 一\n\n+++\n\n- 二\n\n---\n\n# 次")
    assert_equal 2, deck.pages.length
    first, second = Uzume::States.for(deck.pages.first)
    assert_equal %w[heading list], first.map(&:type)
    assert_equal %w[heading list list], second.map(&:type)
    assert_same first[1], second[1]
    assert_equal 7, second.last.line
  end

  def test_replacement_and_deletion
    md = <<~MD
      # title {#title}

      First
      {: #item}

      +++ replace(item)
      Updated

      +++ remove(title)
      +++ reset
      # last
    MD
    a,b,c,d = Uzume::States.for(parse(md).pages.first)
    assert_equal %w[title item], b.map(&:id)
    assert_match(/First/,a.last.html)
    assert_match(/Updated/,b.last.html)
    assert_equal %w[item], c.map(&:id)
    assert_equal %w[heading], d.map(&:type)
    assert_equal 2, a.size
  end

  def test_fences
    ["````ruby\n```\n---\n+++\n````","~~~md\n---\n+++\n~~~"].each do |code|
      deck = parse("#{code}\n\n---\n\n# heading")
      assert_equal [1,1], deck.pages.map { |page| page.steps.size }
      block = deck.pages.first.steps.first.blocks.first
      assert_equal 'code', block.type
      assert_includes block.html, "---\n+++"
    end
  end

  def test_id_roundtrip
    ["\n# A","---\ntitle: Ruby\n---\n\n# A", "--- {#hello}\n# A"].each do |start|
      original = (start + "\n+++\ntext\n+++ {#custom}\ntext\n---\n# A").gsub("\n","\r\n")
      parser = Uzume::Parser.new(original)
      ids = ->(deck){deck.pages.map { |p| [p.id,p.steps.map(&:id)] }}
      first = ids.call(parser.parse)
      written = parser.with_ids
      assert_equal 2, first.map(&:first).uniq.size
      assert_equal 3, first[0].last.uniq.size
      assert_equal "custom", first[0].last.last
      assert_equal written, Uzume::Parser.new(written).with_ids
      assert_equal first, ids.call(parse(written.gsub("text","changed")))
      assert_includes written,"\r\n"
    end
  end

  def test_failed_operations_report_lines
    {"# test\n+++ remove(other)"=>2,"+++\nNo"=>1,
     "a\n+++ replace(b)\nx\n\ny"=>2,
     "--- {#a}\nHi\n--- {#a}\nthere"=>3,
     "--- {step=one}\nHi\n+++ {#one}"=>3,
     "a\n{: #x}\n\nb\n{: #x}"=>4,
     "a\n+++ remove(a)\nb"=>2,
     "--- {layout=missing}\ntest"=>1,
     "--- {layout=title}\ntest"=>1}.each do |source,line|
      e = assert_raises(Uzume::Error,source){frames(source)}
      assert_equal line,e.line,source
    end
  end

  def test_fixed_and_per_step
    md = "# Hello\n+++\nhello\n+++\n![Hello](assets/hello.png)"
    assert_equal %w[split split split],frames(md).map{|info,_| info[:layout]}
    assert_equal %w[title body split],frames("--- {scope=step}\n"+md).map{|info,_| info[:layout]}
    assert_equal "body",frames("--- {layout=body}\n# Only")[0][0][:layout]
    assert_equal "body",frames(md+"\n+++\n![Again](assets/x.png)").last.first[:layout]
  end

  def test_direct_slots_override_explicit_layout
    info,html = frames("--- {layout=title}\n# Title\n\nLeft\n{: slot='left'}\n\nRight\n{: slot='right'}").first
    assert_equal "columns",info[:layout]
    assert_match %r{<aside><div [^>]*><p>Left</p></div></aside>\s*<aside><div [^>]*><p>Right</p></div></aside>}, html
  end

  def test_reserved_space_for_cumulative_content
    first, last = frames("--- {reserve=true}\n# Header\n+++\nText")
    assert_includes first.last, 'visibility:hidden'
    assert_includes first.last, '<p>Text</p>'
    refute_includes last.last, 'visibility:hidden'
    first, last = frames("--- {reserve=true}\nHi\n+++ reset\nNext")
    refute_includes first.last, "Next"
    refute_includes last.last, "Hi"
  end

  def test_priority_and_ambiguity
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/layouts")
      %w[a b].each { |id| File.write("#{dir}/layouts/#{id}.html",'<div><slot name="hello" accepts="text" arity="1"></slot></div>') }
      src = "#{dir}/deck.md"
      File.write(src,"hi")
      assert_raises(Uzume::Error) {Uzume::Build.new(src)}
      File.write(src,"--- {layout=a}\nhi")
      files = Uzume::Build.new(src).render.files
      assert_includes files['index.html'], "<p>hi</p>"
      refute_includes files['index.html'], "preview.js"
    end
  end

  def test_assets_and_canvas
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/assets")
      File.write("#{dir}/assets/example.txt","example")
      src = "#{dir}/deck.md"
      File.write(src,"---\ncanvas: {width: 960, height: 540}\n---\n# テスト")
      File.symlink(src,"#{dir}/assets/leak")
      build = Uzume::Build.new(src).render
      assert_equal 'example', build.files["assets/example.txt"]
      refute build.files.key?("assets/leak")
      assert_includes build.files["index.html"],"width:960px;height:540px"
    end
  end
end
