# frozen_string_literal: true

require "uri"
require_relative "qr" unless defined?(Uzume::Native)

module Uzume
  module Live
    class Backend
      def initialize
        @origin = ENV.fetch("UZUME_LIVE_URL", "http://127.0.0.1:8787").delete_suffix("/")
        uri = URI.parse(@origin)
        unless uri.is_a?(URI::HTTP) && uri.host && uri.path.empty? && !uri.userinfo && !uri.query && !uri.fragment &&
               (uri.scheme == "https" || %w[127.0.0.1 localhost].include?(uri.host))
          raise Error.new(1, "UZUME_LIVE_URL にHTTPSのサービスURLを指定してください")
        end
        @key = ENV["UZUME_ADMIN_KEY"]
        raise Error.new(1, "UZUME_ADMIN_KEY が必要です") if @key.to_s.empty?
      end

      def create(config)
        request("/rooms", config).fetch("id")
      end

      def url(id)
        "#{@origin}/rooms/#{id}"
      end

      def connect(id)
        request("/rooms/#{id}/auth").merge("socket" => url(id).sub(/\Ahttp/, "ws") + "/socket", "url" => url(id))
      end

      def recording(id)
        request("/rooms/#{id}/export")
      end

      def close(id)
        request("/rooms/#{id}/close", {})
      end
    end

    class Session
      def initialize(backend = Backend.new)
        @backend = backend
        @path = ".uzume-room"
      end

      def id
        return @room if @room
        value = ENV["UZUME_ROOM"] || (File.read(@path).strip if File.file?(@path))
        raise Error.new(1, "live start または UZUME_ROOM でルームを指定してください") unless /\A[a-f0-9]{32}\z/.match?(value)
        @room = value
      end

      def start(config)
        raise Error.new(1, "既存のルームを live close で終了してください") if File.exist?(@path) || ENV["UZUME_ROOM"]
        raise Error.new(1, "ルーム設定はJSONオブジェクトです") unless config.is_a?(Hash)
        room = @backend.create(config)
        File.write(@path, room)
        url = @backend.url(room)
        puts "参加URL  #{url}"
        terminal, png = if defined?(Native)
                          Native.qr(url)
                        else
                          qr = QR.new(url)
                          [qr.terminal, qr.png]
                        end
        print terminal
        FileUtils.mkdir_p("recordings")
        File.binwrite("recordings/#{room}.png", png)
      rescue ArgumentError => e
        raise Error.new(1, e.message)
      end

      def connect
        @backend.connect(id)
      end

      def export(out, close: false)
        room = id
        @backend.close(room) if close
        data = @backend.recording(room)
        FileUtils.mkdir_p(out)
        path = File.join(out,"#{room}.json")
        # Do not overwrite an already reviewed or edited file.
        path = File.join(out,"#{room}-#{Time.now.to_i}.json") if File.exist?(path)
        File.open(path, "wx", 0o600) { |f| f.puts JSON.pretty_generate(data) }
        File.unlink(@path) if close && File.file?(@path) && File.read(@path).strip == room
        puts path
      end
    end
  end
end
