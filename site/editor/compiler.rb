# frozen_string_literal: true

# Both WASM backends receive data, never user-provided paths or Ruby source.
module Uzume
  class EditorPreview < Build
    def initialize(request, resources)
      @request = request
      @target = "web"
      @runtime = "/app/runtime"
      @extensions = []
      @comments = request.fetch("comments")
      deck_id = request.fetch("deck")
      raise Error.new(1, "デモのIDが不正です") unless ID.match?(deck_id)
      parser = Parser.new(request.fetch("markdown"))
      deck = parser.parse
      @settings = deck.settings
      theme = @settings.fetch("theme", "ruby-swiss")
      dirs = ["themes/default"]
      case theme
      when "ruby-terminal" then dirs << "themes/ruby-terminal"
      when "ruby-swiss" then nil
      else raise Error.new(1, "テーマが見つかりません: #{theme}")
      end
      dirs << (%w[intro intro-terminal].include?(deck_id) ? "site/#{deck_id}" : "examples/#{deck_id}")
      layers = dirs.filter_map { |dir| resources[dir] }
      @design = Design.merge(layers.map { |layer| layer["design"] } + [@settings.fetch("design", {})])
      @css = ([Design.css(@design)] + layers.flat_map { |layer| layer["css"] }).join("\n")
      templates = layers.flat_map { |layer| layer["layouts"] }
      layouts = Layouts.new(templates.map(&:first), texts: templates.map(&:last), fragments: parser.fragments)
      assemble(deck, parser, layouts, nil)
    end

    def preview
      @frame_images.flatten.each do |image|
        unless @request.fetch("assets").include?(image)
          raise Error.new(1, "デモに同梱されていない画像です: #{image}")
        end
      end
      Motion.prepare(@frames, @frame_blocks)
      # Like the compatibility HTML filter, disable navigation in the preview.
      @frames.each { |frame| frame[1] = frame[1].gsub(/<a href="[^"]*">/, "<a>") }
      {html: render_html, manifest: @manifest, design: @design, css: @css,
       code: @frame_code.all? ? @frame_code.flatten(1) : nil}
    end

    def self.compile(request, resources)
      new(request, resources).preview
    rescue Error => e
      {error: e.message, line: e.line}
    end
  end
end
