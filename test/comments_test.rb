# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "../lib/uzume"
require_relative "../lib/uzume/live"

class CommentsTest < Minitest::Test
  def read(rows)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "comments.json")
      File.write(path, JSON.generate(rows))
      Uzume::Comments.read(path, [{page: "intro", step: "first"}])
    end
  end

  def test_reviewed_fields_only
    row = {"slide_id"=>"intro", "step_id"=>"first", "offset_ms"=>0, "message"=>"テスト"}
    assert_equal [row], read([row.merge("private"=>"除外")])
    assert_empty read([])
    [nil, {}, [nil], [row.merge("offset_ms"=>-1)], [row.merge("message"=>" ")],
     [row.merge("step_id"=>"missing")], [row.merge("message"=>"あ" * 501)]].each do |rows|
      assert_raises(Uzume::Error) { read(rows) }
    end
  end

  def test_no_live_files_by_default
    files = Uzume::Build.new("examples/demo/deck.md").render.files
    assert_empty files.keys.grep(/comments/)
    refute_includes files["index.html"], 'id="comment-mode"'
  end

  def test_only_web_replay_includes_display_selector
    source = "examples/motion/deck.md"
    live = Uzume::Build.new(source).render(live: true).files
    assert_includes live["index.html"], 'id="comments"'
    refute_includes live["index.html"], 'id="comment-mode"'

    web = Uzume::Build.new(source, target: "web").render(comments: "examples/comments/reviewed.json").files
    assert_includes web["index.html"], 'id="comment-mode"'
  end

  def test_no_http_credentials_to_remote
    old = ENV["UZUME_LIVE_URL"]
    ENV["UZUME_LIVE_URL"] = "http://example.org"
    error = assert_raises(Uzume::Error) { Uzume::Live::Backend.new }
    assert_match(/HTTPS/,error.message)
  ensure
    ENV["UZUME_LIVE_URL"] = old
  end
end
