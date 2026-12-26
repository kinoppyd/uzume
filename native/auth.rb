# frozen_string_literal: true

module Uzume
  module Live
    class Backend
      private

      # Only the presenter handshake runs here. The bundled Node runtime
      # provides HTTPS without linking the outer executable to Homebrew SSL.
      def request(path)
        result, _, status = Open3.capture3("node", File.join(Uzume.root, "tools/auth.mjs"), @origin + path)
        raise Error.new(1, "コメントサービスに接続できません") unless status.success?
        code, value = JSON.parse(result)
        raise Error.new(1, "コメントサービス HTTP #{code} #{value['error']}") unless code.between?(200, 299)
        value
      rescue JSON::ParserError
        raise Error.new(1, "コメントサービスの応答が不正です")
      end
    end
  end
end
