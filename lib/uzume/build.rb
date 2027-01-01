# frozen_string_literal: true

require "uri"
require "tmpdir"

module Uzume
  class Build
    attr_reader :files, :manifest, :inputs, :frame_code

    def initialize(source, target: "presentation", base_url: nil)
      raise Error.new(1, "target は presentation または web です") unless %w[presentation web].include?(target)
      @runtime = File.join(Uzume.root, "runtime")
      @wasm = File.join(Uzume.root, "node_modules/@picoruby/wasm-wasi/dist")
      @target = target
      @source = File.expand_path(source)
      @dir = File.dirname(@source)
      @files = {}
      parser = Parser.new(File.read(@source))
      deck = parser.parse
      @settings = deck.settings
      base = File.join(Uzume.root, "themes/default")
      theme = @settings.fetch("theme", "ruby-swiss").to_s
      @themes = case theme
                when "ruby-swiss" then [base]
                when "ruby-terminal" then [base, File.join(Uzume.root, "themes/ruby-terminal")]
                else [File.expand_path(theme, @dir)]
                end
      @themes.each do |path|
        raise Error.new(1, "テーマが見つかりません: #{path}") unless File.directory?(path)
      end
      @design = Design.settings(directories, @settings)
      paths = directories.flat_map { |dir| Dir[File.join(dir, "layouts/*.html")].sort }
      layouts = Layouts.new(paths, fragments: parser.fragments)
      assemble(deck, parser, layouts, base_url)
      @inputs = directories
    end

    def assemble(deck, parser, layouts, base_url)
      @frames = layouts.render_pages(deck.pages)
      @frame_blocks = layouts.frame_blocks
      @frame_images = layouts.frame_images
      @frame_code = layouts.frame_code
      canvas = @settings.fetch("canvas", {})
      unless canvas.is_a?(Hash) && canvas.values_at("width","height").compact.all? { |n| n.is_a?(Integer) && n.positive? }
        raise Error.new(1, "canvas の width, height は正の整数にしてください")
      end
      @manifest = {title: @settings.fetch("title", "Uzume").to_s, target: @target,
                   description: @settings.fetch("description", "").to_s,
                   width: canvas["width"] || 1920, height: canvas["height"] || 1080,
                   globals: parser.globals,
                   pages: deck.pages.size, frames: @frames.map(&:first)}
      @manifest[:ogp] = ogp(base_url || @settings["base_url"])
    end

    def directories
      (@themes + [@dir]).uniq
    end

    def ogp(base)
      config = @settings.fetch("ogp", {})
      raise Error.new(1, "ogp は slide と step を指定してください") unless config.is_a?(Hash)
      pages = @manifest[:frames].group_by { |frame| frame[:page] }
      page = config.fetch("slide", pages.keys.first)
      page = pages.keys[page-1] if page.is_a?(Integer) && page.positive?
      candidates = pages.fetch(page) { raise Error.new(1, "OGP のページが見つかりません") }
      step = config["step"]
      frame = if step.is_a?(Integer) && step.positive?
                candidates[step-1]
              elsif step.nil?
                candidates.last
              else
                candidates.find { |f| f[:step] == step }
              end
      raise Error.new(1, "OGP のステップが見つかりません") unless frame
      if base
        uri = URI.parse(base.to_s)
        raise Error.new(1, "base_url は公開先のHTTP(S) URLです") unless uri.is_a?(URI::HTTP) && uri.host && !uri.query && !uri.fragment
      end
      {page: frame[:page], step: frame[:step], image: base ? "#{base.to_s.delete_suffix('/')}/ogp.png" : "ogp.png"}
    rescue URI::InvalidURIError
      raise Error.new(1, "base_url が不正です")
    end

    def fonts
      @fonts = %w[m-plus-1 jetbrains-mono].map do |font|
        dir = File.join(Uzume.root, "node_modules/@fontsource-variable", font)
        css = File.read(File.join(dir, "index.css"))
        @files["fonts/#{font}-LICENSE.txt"] = File.binread(File.join(dir, "LICENSE"))
        css.gsub(%r{\./files/([\w.-]+\.woff2)}) do
          name = Regexp.last_match(1)
          @files["fonts/#{name}"] = File.binread(File.join(dir,"files",name))
          "fonts/#{name}"
        end
      end.join("\n")
      @files["fonts.css"] = @fonts
    end

    def render_html
      data = @manifest.slice(:title, :description, :width, :height, :target).transform_keys(&:to_s)
      %w[width height].each { |key| data[key] = data[key].to_s }
      data["image"] = @manifest.dig(:ogp, :image)
      data["globals"] = @manifest[:globals].map { |entry| entry.transform_keys(&:to_s) }
      data["design"] = JSON.generate(@design.except("tokens"))
      highlighted = Design.highlight(@frames.map(&:last), @design, @frame_code)
      data["frames"] = @frames.map.with_index do |(info, _html), i|
        html = highlighted.fetch(i)
        info.slice(:page, :step, :layout, :margin, :align, :variant, :ratio, :group).transform_keys(&:to_s).merge(
          "html" => html, "plan" => JSON.generate(info.slice(:motion, :timeline, :matches, :code))
        )
      end
      data.merge!("preview" => @preview, "comments" => !!@comments, "extensions" => !@extensions.empty?)
      return Native.html(data) if defined?(Native)

      require "erb"
      require "cgi/escape"
      ERB.new(File.read(File.join(@runtime, "index.html.erb"))).result_with_hash(data: data)
    end

    def render(preview: false, comments: nil, live: false)
      unless File.file?(File.join(@wasm, "picoruby.wasm"))
        raise Error.new(1, "PicoRuby が見つかりません。Uzumeのルートで npm ci を実行してください")
      end
      @preview = preview
      @comments = comments || live
      if @comments
        @files["comments.json"] = JSON.generate(Comments.read(comments, @manifest[:frames])) if comments
        %w[comments.js comments.css].each { |name| @files[name] = File.binread(File.join(@runtime,name)) }
      end
      Motion.prepare(@frames, @frame_blocks)
      fonts
      @extensions = directories.filter_map do |dir|
        path = File.join(dir, "animations.js")
        File.read(path) if File.file?(path)
      end
      @files["animations.js"] = @extensions.join("\n;\n") unless @extensions.empty?
      @files["manifest.json"] = JSON.pretty_generate(@manifest)
      @files["index.html"] = render_html
      %w[player.rb player.js design.js design.css fit.js units.js motion.js base.css components.js components.css worker.js irb.rb spectrogram.rb].each do |name|
        @files[name] = File.binread(File.join(@runtime,name))
      end
      @files["preview.js"] = File.binread(File.join(@runtime,"preview.js")) if preview
      %w[init.iife.js picoruby.wasm picoruby.js].each { |name| @files[name] = File.binread(File.join(@wasm,name)) }
      irb_assets if @manifest[:globals].any? { |g| g[:type] == "irb" } || @frames.any? { |_, h| h.include?('data-uzume="irb"') }
      css = [Design.css(@design)]
      directories.each do |dir|
        Dir[File.join(dir,"styles/*.css")].sort.each { |file| css << File.read(file) }
        Dir[File.join(dir,"assets/**/*")].each do |path|
          next unless File.file?(path) && File.realpath(path).start_with?(File.realpath(dir) + "/assets/")
          @files[path.delete_prefix(dir + "/")] = File.binread(path)
        end
      end
      @files["theme.css"] = css.join("\n")
      verify_assets unless preview
      self
    end

    # PicoRuby registers Prism in the VM. parse_lex loads these Ruby bindings
    # on demand, without the visitors, compilers or IRB bundled for debugging.
    def self.prism_files(dir)
      files = JSON.parse(File.read(File.join(dir, "irb-gems.json")))
      %w[node node_ext parse_result serialize polyfill/byteindex polyfill/warn polyfill/unpack1].to_h do |name|
        path = "gems/prism-2.1.0/lib/prism/#{name}.rb"
        [path, files.fetch(path) { raise Error.new(1, "Prismのファイルが見つかりません: #{path}") }]
      end
    end

    def irb_assets
      dir = File.join(Uzume.root, "node_modules/uzume-prism-vm/dist")
      @files["parser.wasm"] = File.binread(File.join(dir, "picoruby.wasm"))
      loader = File.read(File.join(dir, "picoruby.js"))
      # 4.1.0-debug includes the shared web/worker fetch path, but its
      # generated entry point only admits window. Adapt this pinned loader.
      @files["parser.js"] = loader.sub(/^assert\(!ENVIRONMENT_IS_WORKER, .*$/, "")
      @files["prism.json"] = JSON.generate(Build.prism_files(dir))
      %w[highlighter.rb assistant.js signatures.json].each do |file|
        @files[file] = File.binread(File.join(@runtime, file))
      end
    end

    def verify_assets
      @frames.each_with_index do |(info, _html), i|
        @frame_images.fetch(i).each do |src|
          next if src.start_with?("data:") || @files.key?(src.split(/[?#]/).first)
          next if @target == "web" && src.match?(%r{\Ahttps?://})
          raise Error.new(info[:line], "画像を同梱できません。assets/ を確認してください: #{src}")
        end
      end
    end

    def export(format, out)
      raise Error.new(1, "出力形式は pdf, png, ogp, check です") unless %w[pdf png ogp check].include?(format)
      FileUtils.mkdir_p(File.dirname(out))
      Dir.mktmpdir("uzume") do |dir|
        write(dir)
        _, err, status = Open3.capture3("node", File.join(Uzume.root,"tools/render.mjs"), dir, format, out)
        raise Error.new(1, "Chromeでの描画に失敗しました\n#{err}") unless status.success?
        warn err unless err.empty?
      end
    end

    def write(out)
      FileUtils.mkdir_p(out)
      @files.each do |name, bytes|
        path = File.join(out, name)
        FileUtils.mkdir_p(File.dirname(path))
        File.binwrite(path, bytes)
      end
    end
  end
end
