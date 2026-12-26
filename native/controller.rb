# frozen_string_literal: true

require "optparse"

module Uzume
  class CompatibilityRequired < StandardError; end

  def self.root
    ENV.fetch("UZUME_RUNTIME")
  end

  class Markdown
    def self.fallback(_text)
      raise CompatibilityRequired, "GFM"
    end
  end

  # Same interface as the CRuby bridge, without spawning or serializing.
  module Native
    def self.scan(lines)
      UzumeBoundaries.scan(lines)
    end

    def self.plan(request)
      UzumePlanner.plan(request)
    end

    def self.templates(texts)
      texts.map { |text| UzumeDOM.template(text) }
    end

    def self.assemble(request)
      UzumeDOM.assemble(request)
    end

    def self.convert(requests)
      results = UzumeSource.convert(requests)
      raise CompatibilityRequired, "Markdown/YAML" if results.include?(nil)
      results
    end

    def self.html(data)
      UzumeAssets.html(data)
    end
  end
end

require_relative "../lib/uzume/core"
require_relative "../lib/uzume/preview"
require_relative "../lib/uzume/session"
require_relative "auth"

module Uzume
  class NativePreview < Preview
    private

    def render_preview
      super
    rescue CompatibilityRequired
      # Keep the listening socket and last good frame during a fallback.
      raise if @files.empty?
      raise Error.new(1, "この原稿にはCRubyが必要です") unless Package.uzume_compat == 0

      Dir.mktmpdir("uzume-preview") do |dir|
        root = Uzume.root
        result, err, status = Open3.capture3(File.join(root, "bin/ruby"), "--disable=gems,rubyopt",
          File.join(root, "boot.rb"), "--preview-worker", ENV.fetch("UZUME_EXECUTABLE"), @source, dir)
        raise Error.new(1, "プレビューの生成に失敗しました #{err}") unless status.success?
        data = JSON.parse(result)
        raise Error.new(data["line"], data["error"]) if data["error"]
        files = data.fetch("files").to_h { |name| [name, File.binread(File.join(dir, name))] }
        [data.fetch("inputs"), files]
      end
    end
  end

  module Controller
    def self.run(args)
      command = args.shift
      format = args.shift if command == "export"
      return Package.uzume_run if command == "export" && !%w[pdf png ogp].include?(format)
      port = 3000
      live = false
      out = "dist"
      target = "presentation"
      check = json = false
      comments = base_url = nil
      options = OptionParser.new do |o|
        o.on("-o DIR", "--output DIR") { |s| out = s }
        o.on("--target NAME") { |s| target = s }
        o.on("--base-url URL") { |s| base_url = s }
        o.on("--comments FILE") { |s| comments = s }
        o.on("--port N") { |n| port = Integer(n, exception: false) }
        o.on("--live") { live = true }
        o.on("--check") { check = true }
        o.on("--json") { json = true }
      end
      options.parse!(args)
      return Package.uzume_run if !port || args.size > 1 || !%w[presentation web].include?(target)
      return Package.uzume_run if comments && !(command == "build" && target == "web")
      return Package.uzume_run if live && command != "present"
      source = args.first || "deck.md"
      return 1 unless command == "assign-ids" || Package.uzume_prepare == 0
      if command == "preview" || command == "present"
        session = Live::Session.new if live
        session&.id
        NativePreview.new(source, present: command == "present", live: session).start(port)
      else
        Commands.run(command, source, out, target, base_url, check, comments, format, json)
      end
      0
    rescue CompatibilityRequired, OptionParser::ParseError
      Package.uzume_run
    rescue JSON::ParserError, URI::InvalidURIError, Error, SystemCallError => e
      line = e.is_a?(Error) ? e.line : nil
      if json
        puts JSON.generate({file: source, line: line, error: e.message})
      else
        warn "#{source}:#{line} #{e.message}"
      end
      1
    end
  end
end
