# frozen_string_literal: true

module Uzume
  module Commands
    def self.run(command, source, out, target, base_url, check, comments, format, json)
      case command
      when "export"
        path = File.join(out, {"pdf"=>"deck.pdf","png"=>"png","ogp"=>"ogp.png"}.fetch(format))
        Uzume::Build.new(source).render.export(format, path)
        puts path
      when "build"
        build = Uzume::Build.new(source, target: target, base_url: base_url).render(comments: comments)
        build.export("check", out) if check
        if target == "web"
          warn "og:image は相対パスです。公開時は --base-url を指定してください" if build.manifest[:ogp][:image] == "ogp.png"
          build.export("ogp", File.join(out, "ogp.png"))
        end
        build.write(out)
        puts "#{out}/index.html (#{build.manifest[:pages]} pages, #{build.manifest[:frames].size} steps)"
      when "lint", "layouts"
        manifest = Uzume::Build.new(source).manifest
        if json
          puts JSON.generate(manifest)
        else
          manifest[:frames].each do |f|
            notice = ""
            notice = f[:pdf] ? " [PDFに出力]" : " [PDF対象外]" if f.key?(:pdf)
            puts "#{source}:#{f[:line]} #{f[:page]}/#{f[:step]} → #{f[:layout]} (#{f[:reason]})#{notice}"
          end
        end
      when "assign-ids"
        parser = Uzume::Parser.new(File.read(source))
        Uzume::Planning.run(parser.parse.pages)
        File.write(source, parser.with_ids)
      end
    end
  end
end
