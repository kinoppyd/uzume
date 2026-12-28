# frozen_string_literal: true

require "cgi/escape"
require "erb"
require "kramdown"
require "kramdown-parser-gfm"
require "uri"

module Uzume
  # Publish only the public guides and curated examples, never the working tree.
  class Site
    INTROS = {"intro" => "Ruby Swiss", "intro-terminal" => "Ruby Terminal"}.freeze
    EXAMPLES = {
      "demo" => ["基本のステップ", "追記・置換・削除を順に試す"],
      "design" => ["コードと画像", "行の強調と3枚の画像のズーム"],
      "advanced" => ["モーション", "文字の時間差表示と構文の移動"],
      "live" => ["ライブデモ", "PicoRubyのIRBとマイク入力"],
      "motion" => ["コメント再生", "ステップに合わせて投稿を再生"],
      "layouts" => ["レイアウト", "表紙から図、表、比較まで"]
    }.freeze
    # Source heading => page slug, title and a prompt for the embedded demo.
    GUIDES = {
      "README.md" => {
        "Uzumeでできること" => ["overview", "Uzumeでできること", "1つの原稿から、説明、実演、公開へ進む流れを見てみましょう。"],
        "単体バイナリで使う" => ["binary", "単体バイナリ", "Macで新しい資料を作って開くまでのコマンドを順に確認できます。"],
        "まず動かす" => ["start", "はじめ方", "スライドをクリックしてから、左右の矢印キーで進めてみましょう。"],
        "自分の資料を作る" => ["cli", "原稿の作成と検査", "ステップを切り替えると、原稿から決まったページIDとステップIDを確認できます。"],
        "原稿の書き方" => ["syntax", "ページとステップ", "+++ で内容を積み重ね、--- でページを切り替えます。"],
        "見出しの改行" => ["breaks", "見出しの改行", "同じ見出しを、改行の位置を変えて見比べてください。"],
        "レイアウトとテーマ" => ["layout", "レイアウトの自動選択", "箇条書き、引用、表でどのレイアウトが選ばれるか確認できます。"],
        "ライブデモ（Phase 2）" => ["components", "ライブ部品の配置", "本文の横とスライド全面で、同じIRBの見え方を比べられます。"],
        "資料全体で呼び出す" => ["globals", "ショートカットで呼び出す", "スライドをクリックして I でIRBを開き、Esc で閉じて次のページからもう一度開いてみましょう。"],
        "原稿のコードをIRBに挿入する" => ["insert", "コードをIRBに挿入", "スライド内のIRBを開き、式を選んで挿入し、Enter で実行します。"],
        "操作と実行環境" => ["lifecycle", "部品の状態を保つ", "IRBで a = 42 を実行し、次のページへ進んでから戻り、a の値を確認してください。"],
        "登壇と公開（Phase 3）" => ["publish", "Web公開と静止画出力", "公開版と同じ操作で、タップや左右のスワイプを試せます。"],
        "PDFに残すステップを選ぶ" => ["pdf", "PDFに残すステップ", "問題、ヒント、解答を進めながら、どの状態がPDFに残るか確認できます。"],
        "原稿の設定" => ["settings", "原稿の設定とOGP", "表紙以外のステップを共有画像に指定し、対象をプレビューします。"],
        "演出の指定" => ["transition", "画面遷移", "フェード、スライド、ズームを順に試せます。戻ると逆向きに再生します。"],
        "高度な演出（Phase 4）" => ["motion", "タイムライン", "次へ進むと、見出しと本文が少しずつずれて現れます。スライド内で . を押すと一時停止します。"],
        "同じブロックを時間差で表示する" => ["stagger", "文字・項目の時間差表示", "矢印で進めて、文字ごと、リスト項目ごとの表示間隔を見比べてください。"],
        "言語ごとのコード演出" => ["morph", "コードの変形", "RubyとJavaScriptで、書き換えた式がどこに移動するか追ってみましょう。"],
        "静的ガイドの生成" => ["site", "ガイドのビルド", "ガイドの生成からローカルでの表示確認まで、実行するコマンドを順にたどれます。"]
      },
      "examples/layouts/README.md" => {
        "ページと原稿の対応" => ["layouts", "23種類のレイアウト", "メニューでレイアウトを選ぶと、見本と対応する原稿に切り替わります。"],
        "配置の調整" => ["spacing", "余白・比率・配置", "同じ説明とコードで列の比率や余白を変えてみましょう。"]
      },
      "examples/design/README.md" => {
        "テーマと設定の優先順位" => ["theme", "テーマと配色", "Ruby Terminalの標準色と、ページごとに指定したライト配色を比べます。"],
        "コード" => ["code", "コードの表示", "行の強調とフォーカスの違いを、RubyとERBのコードで確認できます。"],
        "画像" => ["images", "画像とズーム", "画像をクリックして拡大するか、次へ進んで1枚ずつ拡大します。"],
        "IRBの操作" => ["irb", "PicoRubyのIRB", "コンソールをクリックし、6 * 7 と入力して Enter で実行します。最後のページでは独立した入力欄も試せます。"]
      },
      "site/features.md" => {
        "置換・削除・リセット" => ["replace", "置換・削除・リセット", "同じ場所の数式を入れ替え、削除してから、ページ全体を更新します。"],
        "マイク入力" => ["microphone", "マイクと周波数バー", "声に合わせて動くバーを、スライド内と全ページ共通のフッターで試せます。"],
        "登壇" => ["present", "ブラウザで登壇する", "スライドをクリックし、Space で進み、Home と End で最初と最後へ移動できます。"]
      },
      "live/README.md" => {
        "手元で試す" => ["comments", "ライブコメント", "下の入力欄から投稿すると、コメントがスライドの右から左へ流れます。"],
        "公開後の再生" => ["replay", "コメントの再生", "ステップを変えるたびに、その場面のコメントが記録時の間隔で流れます。"],
        "本番用の設定" => ["hosting", "投稿サービスの公開", "会場で共有するURLと、登壇者の手元に残す情報を順に確認します。"],
        "現在の運用上の制約" => ["limits", "記録と運用上の注意", "会場での表示と公開用の記録を、架空のコメントで見比べてください。"]
      }
    }.freeze
    GROUPS = {
      "はじめる" => %w[overview start binary cli],
      "原稿を書く" => %w[syntax replace breaks layout layouts spacing theme code images],
      "動きをつける" => %w[transition motion stagger morph],
      "会場で動かす" => %w[present components irb globals insert lifecycle microphone],
      "コメントを使う" => %w[comments replay hosting limits],
      "公開する" => %w[publish pdf settings site]
    }.freeze
    ORDER = GROUPS.values.flatten.freeze
    DEMO_GROUPS = {
      "microphone" => {
        "microphone" => ["スライド内に表示", "「マイクを開始」を押して入力を許可してください。次のページに進むとマイクは停止します。"],
        "microphone-footer" => ["フッターにグローバル表示", "スライド下端の点列を押すと、ページをめくってもマイク入力が続きます。もう一度押すと停止します。"]
      }
    }.freeze
    START_PAGES = {"demo"=>"steps", "advanced"=>"story", "live"=>"console", "motion"=>"loop"}.freeze
    COMMENT_FILES = {"motion"=>"examples/comments/reviewed.json", "guide-replay"=>"site/demos/replay.json",
                     "guide-comments"=>"site/demos/comments.json"}.freeze
    SHARED_FILES = %w[fonts.css init.iife.js picoruby.js picoruby.wasm worker.js irb.rb spectrogram.rb
                      parser.js parser.wasm prism.json highlighter.rb assistant.js signatures.json].freeze
    MARKER = ".uzume-site"
    PUBLIC_URL = "https://kinoppyd.github.io/uzume/"

    def initialize(base_url: nil)
      uri = URI.parse(base_url || PUBLIC_URL)
      unless uri.is_a?(URI::HTTP) && uri.host && !uri.userinfo && !uri.query && !uri.fragment
        raise Error.new(1, "--base-url には公開先のHTTP(S) URLを指定してください")
      end
      @base_url = uri.to_s.delete_suffix("/") + "/"
    rescue URI::InvalidURIError
      raise Error.new(1, "--base-url が不正です")
    end

    def write(out)
      dest = File.expand_path(out)
      marker = File.join(dest, MARKER)
      generated = !File.symlink?(marker) && File.file?(marker) && File.read(marker) == "Generated by uzume site\n"
      if File.symlink?(dest) || (File.exist?(dest) && !(File.directory?(dest) && (Dir.empty?(dest) || generated)))
        raise Error.new(1, "サイト専用の空の出力先を指定してください: #{out}")
      end
      parent = File.dirname(dest)
      FileUtils.mkdir_p(parent)
      # A failed build must leave the previous guide intact. Rename only
      # within the same filesystem, and drop stale files on the next build.
      Dir.mktmpdir(".uzume-site-", parent) do |work|
        stage = File.join(work, "new")
        generate(stage)
        File.write(File.join(stage, MARKER), "Generated by uzume site\n")
        old = File.join(work, "old")
        File.rename(dest, old) if File.exist?(dest)
        begin
          File.rename(stage, dest)
        rescue SystemCallError
          File.rename(old, dest) if File.exist?(old)
          raise
        end
      end
    end

    private

    def generate(stage)
      @sections = {}
      @decks = {}
      @assets = {}
      @sources = {}
      INTROS.each_key { |id| deck(stage, id, "site/#{id}/deck.md") }
      EXAMPLES.each_key { |id| deck(stage, id, "examples/#{id}/deck.md") }
      GUIDES.each { |file, headings| guide(file, headings) }
      ORDER.each do |slug|
        next if slug == "layouts" # The 23-layout reference already has a dedicated deck.
        demo_names(slug).each do |name|
          path = name == "images" ? "examples/design/images.md" : "site/demos/#{name}.md"
          deck(stage, demo_id(name), path)
        end
      end
      packed = File.join(Uzume.root, "site/packed-editor")
      if File.directory?(packed)
        FileUtils.cp_r(packed, File.join(stage, "editor"))
        FileUtils.cp(File.join(Uzume.root, "site/ogp.png"), stage)
      else
        require_relative "site_editor"
        SiteEditor.pack(File.join(stage, "editor"))
        system("node", File.join(Uzume.root, "tools/site-ogp.mjs"), File.join(stage, "ogp.png"), exception: true)
      end
      %w[site.js site.css dark.css editor.js mark.svg].each do |file|
        FileUtils.cp(File.join(Uzume.root, "site", file), stage)
      end
      search = ORDER.map do |slug|
        title, hint, html = @sections.fetch(slug)
        body = CGI.unescapeHTML(html.gsub(/<[^>]+>/, " "))
        sources = demo_names(slug).flat_map do |name|
          [*DEMO_GROUPS.dig(slug, name), *@sources.fetch(demo_id(name))]
        end
        [slug, title, [hint, body, *sources].join(" ").gsub(/\s+/, " ")]
      end
      File.write(File.join(stage, "search.js"), "const guideIndex = #{JSON.generate(search)};\n")
      # Index plain code before Shiki inserts tags between tokens. Paint all guides in one pass.
      bodies = ORDER.map { |slug| @sections.fetch(slug).last }
      ORDER.zip(Design.highlight(bodies, guide: true)) do |slug, html|
        @sections.fetch(slug)[2] = html
      end
      @showcase = template("showcase")
      page = template("index")
      %w[index gallery].concat(ORDER).each do |slug|
        File.write(File.join(stage, "#{slug}.html"), page.result(binding))
      end
    end

    def template(name)
      ERB.new(File.read(File.join(Uzume.root, "site/#{name}.html.erb")), trim_mode: "-")
    end

    def demo_names(slug)
      DEMO_GROUPS[slug]&.keys || [slug]
    end

    def demo_id(slug)
      slug == "layouts" ? slug : "guide-#{slug}"
    end

    def deck(stage, id, path)
      source = File.join(Uzume.root, path)
      comments = COMMENT_FILES[id] && File.join(Uzume.root, COMMENT_FILES[id])
      build = Build.new(source, target: "web").render(comments: comments)
      dir = File.join(stage, "decks", id)
      # Embedded examples don't have separately rendered social images.
      build.files["index.html"] = build.files.fetch("index.html").lines.reject do |line|
        line.start_with?('<meta property="og:image', '<meta name="twitter:card"')
      end.join
      share_runtime(stage, build.files)
      build.write(dir)
      FileUtils.cp(source, File.join(dir, "deck.md"))
      @assets[id] = build.files.keys.grep(%r{\Aassets/})
      @decks[id] = build.manifest
      @sources[id] = File.readlines(source, chomp: true)
    end

    # Keep the runtime's module-relative URLs intact while sharing the large
    # WASM binaries, IRB support files and fonts between independent decks.
    def share_runtime(stage, files)
      files.delete_if do |name, bytes|
        next false unless SHARED_FILES.include?(name) || name.start_with?("fonts/")
        dest = File.join(stage, "decks/shared", name)
        unless File.exist?(dest)
          FileUtils.mkdir_p(File.dirname(dest))
          File.binwrite(dest, bytes)
        end
        true
      end
      files["index.html"].sub!('href="fonts.css"', 'href="../shared/fonts.css"')
      files["index.html"].sub!('src="init.iife.js"', 'src="../shared/init.iife.js"')
      # The worker reads its component type from its own URL's query string.
      files["worker.js"] = "import '../shared/worker.js';\n"
    end

    def step_index(id, page)
      return 0 unless page
      @decks.fetch(id)[:frames].index { |frame| frame[:page] == page } ||
        raise(Error.new(1, "#{id} に作例のページ #{page} がありません"))
    end

    def showcase(id, title)
      frames = @decks.fetch(id)[:frames]
      start = step_index(id, START_PAGES[id])
      first = frames.fetch(start)
      url = "decks/#{id}/index.html##{first[:page]}/#{first[:step]}"
      # Each source range starts at a page/step delimiter in the build manifest.
      step = -1
      lines = @sources.fetch(id).map.with_index do |line, i|
        step += 1 if frames[step + 1]&.fetch(:line) == i + 1
        text = h(line).gsub(/^(# .+|\+\+\+.*|---.*|:::.*)$/, '<b>\1</b>').gsub(/\*\*(.+?)\*\*/, '<strong>**\1**</strong>')
        %(<span class="line#{' active' if step == start}" data-step="#{step}">#{text}</span>)
      end
      @showcase.result(binding)
    end

    def guide(file, headings)
      doc = Kramdown::Document.new(File.read(File.join(Uzume.root, file)), input: "GFM",
                                   auto_ids: false, syntax_highlighter: nil, hard_wrap: false)
      groups = doc.root.children.slice_before do |n|
        n.type == :header && (n.options[:level] <= 2 || headings.key?(n.options[:raw_text]))
      end
      groups.each do |heading, *nodes|
        id, title, hint = headings[heading.options[:raw_text]]
        next unless id
        root = doc.root.dup
        root.children = nodes
        resolve_links(root, file)
        body, = Kramdown::Converter::Html.convert(root, doc.options)
        @sections[id] = [title, hint, body]
      end
      missing = headings.values.map(&:first) - @sections.keys
      raise Error.new(1, "#{file} の見出しを確認してください: #{missing.join(', ')}") unless missing.empty?
    end

    def resolve_links(node, file)
      if node.type == :a
        href = node.attr.fetch("href")
        if href.start_with?("http://127.0.0.1")
          # Loopback links are instructions for local use, not public URLs.
          node.type = :strong
          node.attr.clear
        elsif href.start_with?("#") && (entry = GUIDES.fetch(file)[href.delete_prefix("#")])
          node.attr["href"] = "#{entry.first}.html"
        elsif !href.start_with?("https://", "http://")
          path = File.expand_path(href.split("#").first, File.dirname("/#{file}")).delete_prefix("/")
          dest = {"examples/layouts/README.md"=>"layouts.html", "examples/design/README.md"=>"theme.html",
                  "live/README.md"=>"comments.html", "README.md"=>"syntax.html"}[path]
          match = %r{\Aexamples/(\w+)/deck\.md\z}.match(path)
          dest ||= "decks/#{match[1]}/deck.md" if match && EXAMPLES.key?(match[1])
          if dest
            node.attr["href"] = dest
          else
            node.type = :em
            node.attr.clear
          end
        end
      end
      node.children.each { |child| resolve_links(child, file) }
    end

    def h(value)
      CGI.escapeHTML(value.to_s)
    end
  end
end
