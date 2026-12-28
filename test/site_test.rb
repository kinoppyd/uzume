# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/uzume"
require_relative "../lib/uzume/site"

class SiteTest < Minitest::Test
  def test_guide_rebuild_from_another_directory
    Dir.mktmpdir do |root|
      out = File.join(root, "dist/site")
      exe = File.join(Uzume.root, "bin/uzume")
      _, err, status = Open3.capture3(exe, "site", chdir: root)
      assert status.success?, err
      home = File.read(File.join(out, "index.html"))
      png = File.binread(File.join(out, "ogp.png"))
      assert_equal "\x89PNG\r\n\x1a\n".b, png[0, 8]
      assert_equal [1200, 630], png[16, 8].unpack("NN")
      public_url = "https://kinoppyd.github.io/uzume/"
      assert_equal 2, home.scan(/<iframe /).size
      assert_equal 2, home.scan(/<textarea /).size
      {"intro"=>"ruby-swiss", "intro-terminal"=>"ruby-terminal"}.each do |id, theme|
        assert_includes home, %(data-deck="#{id}")
        assert_includes home, %(src="decks/#{id}/index.html#)
        source = File.read(File.join(out, "decks", id, "deck.md"))
        assert_equal File.read(File.join(Uzume.root, "site", id, "deck.md")), source
        assert_includes source, "theme: #{theme}"
      end
      assert_includes home, 'src="editor.js"'
      %w[worker.js ruby.gz sources.gz tree-sitter.wasm tree-sitter-javascript.wasm].each do |asset|
        assert File.file?(File.join(out, "editor", asset)), asset
      end
      pages = Uzume::Site::ORDER
      assert_equal pages.sort, Uzume::Site::GUIDES.values.flat_map { |items| items.values.map(&:first) }.sort
      assert_equal pages.size + 2, Dir[File.join(out, "*.html")].size
      demos = pages.flat_map do |id|
        assert_includes home, %(href="#{id}.html")
        html = File.read(File.join(out, "#{id}.html"))
        count = id == "microphone" ? 2 : 1
        assert_equal count, html.scan(/<iframe /).size, id
        assert_equal count, html.scan(/<textarea /).size, id
        assert_includes html, 'src="editor.js"'
        assert_includes html, %(href="#{id}.html" aria-current="page")
        ids = html.scan(/data-deck="([^"]+)"/).flatten
        assert_equal count, ids.size, id
        ids.each do |demo|
          manifest = JSON.parse(File.read(File.join(out, "decks", demo, "manifest.json")))
          assert_operator manifest["frames"].length, :>=, 2, demo
        end
      end
      assert_equal demos.uniq, demos
      footer = File.join(out, "decks", "guide-microphone-footer")
      assert_equal "footer", JSON.parse(File.read(File.join(footer, "manifest.json"))).dig("globals", 0, "display")
      assert_equal File.read(File.join(Uzume.root, "site/demos/microphone-footer.md")), File.read(File.join(footer, "deck.md"))
      assert_includes File.read(File.join(out, "search.js")), "声を出してみよう"
      assert_includes File.read(File.join(out, "syntax.html")), "+++ replace(snippet)"
      assert_includes File.read(File.join(out, "motion.html")), "::: timeline"
      assert_includes File.read(File.join(out, "irb.html")), "::: irb"
      assert_includes File.read(File.join(out, "site.html")), "bin/uzume site"
      cli = File.read(File.join(out, "cli.html"))
      shell = cli[%r{<pre><code class="language-sh"[^>]*>(.*?)</code></pre>}m, 1]
      refute_nil shell
      assert_operator shell.scan(/--light:(#\w+);--dark:(#\w+)/).uniq.size, :>=, 3
      command = "bin/uzume lint my-talk/deck.md --json"
      assert_includes CGI.unescapeHTML(shell.gsub(/<[^>]+>/, "")), command
      assert_includes File.read(File.join(out, "search.js")), command
      assert_equal 23, File.read(File.join(out, "layouts.html")).scan(/<option value=/).size
      Dir[File.join(out, "*.html")].each do |page|
        html = File.read(page)
        path = File.basename(page)
        url = path == "index.html" ? public_url : public_url + path
        meta = html.scan(/<meta (?:property|name)="([^"]+)" content="([^"]*)">/).to_h
        assert_equal url, meta["og:url"], page
        assert_equal html[%r{<title>(.+?)</title>}, 1], meta["og:title"], page
        assert_equal meta.fetch("description"), meta["og:description"], page
        assert_equal public_url + "ogp.png", meta["og:image"], page
        assert_equal %w[image/png 1200 630], meta.values_at("og:image:type", "og:image:width", "og:image:height"), page
        assert_equal "summary_large_image", meta["twitter:card"], page
        assert_equal meta["og:image"], meta["twitter:image"], page
        assert_equal 1, html.scan(/class="theme-toggle"/).size, page
        assert_includes html, 'href="dark.css" id="dark-palette" media="(prefers-color-scheme: dark)"'
        ids = html.scan(/ id="([^"]+)"/).flatten
        assert_equal ids.uniq, ids, page
        html.scan(/<[^>]*?\s(?:href|src)="([^"]+)"/).flatten.uniq.each do |path|
          next if path.start_with?("https://")
          refute path.start_with?("/", "../"), path
          name, hash = path.split("#", 2)
          target = name.empty? ? page : File.join(out, name)
          assert File.file?(target), path
          next unless hash
          if name.start_with?("decks/")
            assert_includes File.read(target), %(data-route="#{hash}")
          else
            assert_includes File.read(target), %(id="#{hash}")
          end
        end
      end
      html = File.read(File.join(out, "gallery.html"))
      assert_equal Uzume::Site::EXAMPLES.size, html.scan(/<textarea /).size
      assert_includes html, 'src="editor.js"'
      Uzume::Site::EXAMPLES.each_key do |id|
        assert_includes html, %(<article id="example-#{id}">)
        assert_includes html, %(aria-describedby="edit-status-#{id}")
        assert_includes html, %(id="edit-status-#{id}")
        assert_includes html, %(<code id="source-#{id}">)
        assert_includes html, %(<iframe id="preview-#{id}" src="decks/#{id}/index.html#)
        deck = File.join(out, "decks", id)
        assert_equal File.read(File.join(Uzume.root, "examples", id, "deck.md")), File.read(File.join(deck, "deck.md"))
        assert_includes File.read(File.join(deck, "index.html")), "../shared/init.iife.js"
        refute File.exist?(File.join(deck, "preview.js"))
      end
      %w[picoruby.wasm parser.wasm fonts.css].each do |name|
        assert_equal [File.join(out, "decks/shared", name)], Dir[File.join(out, "decks/*", name)]
      end
      assert File.file?(File.join(out, "decks/motion/comments.json"))
      refute File.exist?(File.join(out, "recordings"))
      stale = File.join(out, "unused.txt")
      File.write(stale, "stale")
      custom = "https://example.org/guide"
      _, err, status = Open3.capture3(exe, "site", "-o", out, "--base-url", custom, chdir: root)
      assert status.success?, err
      refute File.exist?(stale)
      assert_equal png, File.binread(File.join(out, "ogp.png"))
      {"index.html"=>home, "gallery.html"=>html}.each do |file, original|
        expected = original.gsub(%(content="#{public_url}), %(content="#{custom}/))
        assert_equal expected, File.read(File.join(out, file))
      end
    end
  end

  def test_invalid_public_url
    %w[/guide/ https://example.org/?a=1 https://example.org/#top https://user@example.org/].each do |url|
      assert_raises(Uzume::Error) { Uzume::Site.new(base_url: url) }
    end
  end

  def test_existing_content_is_protected
    Dir.mktmpdir do |root|
      file = File.join(root, "index.html")
      File.write(file, "my deck")
      assert_raises(Uzume::Error) { Uzume::Site.new.write(root) }
      assert_equal "my deck", File.read(file)
      File.symlink(root, File.join(root, "link"))
      assert_raises(Uzume::Error) { Uzume::Site.new.write(File.join(root, "link")) }
    end
  end
end
