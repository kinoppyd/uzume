# frozen_string_literal: true

require "net/http"
require_relative "session"
require_relative "qr" unless defined?(Uzume::Native)

module Uzume
  module Live
    class Session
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
    end

    class Backend
      private

      def request(path, data = nil)
        uri = URI(@origin + path)
        req = (data ? Net::HTTP::Post : Net::HTTP::Get).new(uri)
        req["Authorization"] = "Bearer #{@key}"
        req.content_type = "application/json"
        req.body = JSON.generate(data) if data
        res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 5, read_timeout: 15) { |http| http.request(req) }
        value = JSON.parse(res.body)
        raise Error.new(1, "コメントサービス HTTP #{res.code} #{value['error']}") unless res.is_a?(Net::HTTPSuccess)
        value
      rescue SocketError, Timeout::Error, IOError, JSON::ParserError, OpenSSL::SSL::SSLError => e
        raise Error.new(1, "コメントサービスに接続できません (#{e.class})")
      end
    end
  end
end
