# frozen_string_literal: true

require "webrick/httpserver"

module Uzume
  class Preview
    TYPES = {".wasm" => "application/wasm", ".rb" => "text/plain", ".js" => "text/javascript",
             ".json" => "application/json", ".woff2" => "font/woff2", ".mp4" => "video/mp4", ".webm" => "video/webm"}.freeze
    def initialize(source, present: false, live: nil)
      @source = File.expand_path(source)
      @present = present
      if present
        @live = live
        @files = Build.new(source).render(live: !!live).files
        return
      end
      @lock = Mutex.new
      @state = {}
      @inputs = [File.dirname(@source)]
      @files = {}
      refresh
    end

    def start(port)
      server = WEBrick::HTTPServer.new(BindAddress: "127.0.0.1", Port: port, AccessLog: [],
                                      Logger: WEBrick::Log.new($stderr, WEBrick::Log::WARN))
      server.mount_proc("/") do |request, response|
        name = request.path.delete_prefix("/")
        name = "index.html" if name.empty?
        response["Cache-Control"] = "no-store"
        if @live && name == "_live" && request.host == "127.0.0.1" && request["X-Uzume"] == "present"
          response["Content-Type"] = "application/json"
          begin
            response.body = JSON.generate(@live.connect)
          rescue Error, SystemCallError => e
            warn e.message
            response.status = 503
            response.body = "{}"
          end
        elsif !@present && name == "_preview"
          response["Content-Type"] = "application/json"
          response.body = @lock.synchronize { refresh }
        elsif name == "index.html" && !@files.key?(name)
          response["Content-Type"] = "text/html; charset=utf-8"
          response.body = '<!doctype html><meta charset="utf-8"><pre id="diagnostic"></pre><script src="preview.js"></script>'
        elsif !@present && name == "preview.js"
          response["Content-Type"] = "text/javascript"
          response.body = File.binread(File.join(Uzume.root, "runtime", name))
        elsif (body = @files[name])
          response["Content-Type"] = TYPES.fetch(File.extname(name)) { WEBrick::HTTPUtils.mime_type(name, WEBrick::HTTPUtils::DefaultMimeTypes) }
          response.body = body
        else
          response.status = 404
          response.body = "Not found"
        end
      end
      %w[INT TERM].each { |signal| trap(signal) { server.shutdown } }
      puts "Uzume  http://127.0.0.1:#{server.config[:Port]}/"
      $stdout.flush
      server.start
    end

    private

    def snapshot
      paths = @inputs.flat_map do |dir|
        Dir[File.join(dir, "{layouts,styles,assets}/**/*"), File.join(dir,"{animations.js,design.yml}")]
      end
      (paths << @source).map do |file|
        time = File.mtime(file)
        [file, time.to_i, time.nsec, File.size(file)]
      end
    end

    def render_preview
      build = Build.new(@source).render(preview: true)
      [build.inputs, build.files]
    end

    def rebuild
      @inputs, @files = render_preview
      content = Digest::SHA256.new
      @files.each { |name,data| content << name << data unless name == "theme.css" }
      @state = {content: content.hexdigest, css: Digest::SHA256.hexdigest(@files.fetch("theme.css"))}
      @snapshot = snapshot
    end

    def refresh
      current = snapshot
      rebuild unless current == @snapshot
      JSON.generate(@state)
    rescue Error, SystemCallError => e
      @snapshot = current if @files.key?("index.html")
      @state[:error] = e.is_a?(Error) ? "#{e.line}行: #{e.message}" : e.message
      JSON.generate(@state)
    end
  end
end
