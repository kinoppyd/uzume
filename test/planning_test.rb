# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/uzume"

class PlanningTest < Minitest::Test
  def parse(text)
    Uzume::Parser.new(text).parse.pages
  end

  def layouts
    Uzume::Layouts.new(Dir["#{Uzume::ROOT}/themes/default/layouts/*.html"].sort)
  end

  def test_replacement_chain_inherits_and_changes_destination
    pages = parse(<<~MD)
      # T

      First
      {: #example slot="left"}

      +++ replace(example)
      Second

      +++ replace(example)
      Third
      {: slot="right"}

      +++
      Last
      {: #last slot="left"}
    MD
    states = Uzume::States.for(pages.first)
    assert_equal %w[left left right right], states.map { |s| s[1].slot }
    assert_equal ["example"], states.map { |s| s[1].id }.uniq
    assert_same states[2][1], states[3][1]
    assert_includes states[0][1].html, "First"
    info, = layouts.render_pages(pages).last
    assert_equal ["example"], info[:slots]["right"]
    assert_equal ["last"], info[:slots]["left"]
  end

  def test_planning_data_excludes_slide_text
    pages = parse("# confidential-title {#a}\n+++\nconfidential-body")
    packet = JSON.generate(Uzume::Planning.request(pages, nil))
    refute_includes packet, "confidential"
    assert_equal [[0, "a", ""]], Uzume::Planning.run(pages).first.first["blocks"]
  end

  def test_empty_state_and_numbering_restart_per_page
    frames = layouts.render_pages(parse("# A {#a}\n+++ remove(a)\n---\n# B {#a}"))
    assert_equal 3, frames.size
    assert_empty frames[1].first[:slots].values.flatten
    assert_includes frames.last.last, ">B</h1>"
  end

  def test_explicit_slot_claims_capacity_before_an_earlier_unnamed_block
    Dir.mktmpdir do |dir|
      path = File.join(dir, "ordered.html")
      File.write(path, <<~HTML)
        <section><slot name="any" accepts="*" arity="0..*"></slot>
        <slot name="body" accepts="text" arity="1"></slot></section>
      HTML
      input = "First\n{: #a}\n\nSecond\n{: #b slot=\"body\"}\n\nThird\n{: #c}"
      info, = Uzume::Layouts.new([path]).render_pages(parse(input)).first
      assert_equal({"any"=>%w[a c], "body"=>["b"]}, info[:slots])
    end
  end
end
