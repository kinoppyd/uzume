# frozen_string_literal: true

require "net/http"
require_relative "session"

module Uzume
  module Live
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
