# frozen_string_literal: true

# This file runs only in a dedicated browser worker. User input is data, never Ruby source.
require "js"
require "uzume"
require "erb"
require "cgi/escape"

module Uzume
  module HTML
    def self.convert(operation, items)
      return [] if items.empty?
      keys = Motion::KEYS + %w[fit min-size irb irb-lines] + Design::ATTRS
      JSON.parse(JS.global.convertBlocks(JSON.generate(operation: operation, items: items, keys: keys)).to_s)
    end
  end

  module Design
    # Shiki runs asynchronously after the Ruby pass.
    def self.highlight(frames, _config, _code)
      frames
    end
  end

  module Motion
    def self.external_diff(pairs)
      pairs.map { |pair| JSON.parse(JS.global.matchBlocks(JSON.generate(pair)).to_s) }
    end
  end

  class EditorPreview < Build
    def preview(comments)
      @comments = comments
      @extensions = []
      Motion.prepare(@frames, @frame_blocks)
      css = [Design.css(@design)]
      directories.each do |dir|
        Dir[File.join(dir, "styles/*.css")].sort.each { |file| css << File.read(file) }
      end
      {html: render_html, manifest: @manifest, design: @design, css: css.join("\n"),
       code: @frame_code.all? ? @frame_code.flatten(1) : nil}
    end

    def self.compile
      # Use the source directory's design.yml and styles just like the static build.
      deck = JS.global[:deck].to_s
      raise Error.new(1, "デモのIDが不正です") unless ID.match?(deck)
      dir = %w[intro intro-terminal].include?(deck) ? "/app/site/#{deck}" : "/app/examples/#{deck}"
      FileUtils.mkdir_p(dir)
      source = File.join(dir, "deck.md")
      File.write(source, JS.global[:markdown].to_s)
      JSON.generate(new(source, target: "web").preview(JS.global[:comments].to_s == "true"))
    rescue Error => e
      JSON.generate(error: e.message, line: e.line)
    rescue StandardError => e
      JSON.generate(error: e.message)
    end
  end
end
