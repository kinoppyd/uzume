# frozen_string_literal: true

module Uzume
  module Comments
    KEYS = %w[slide_id step_id offset_ms message].freeze
    def self.read(path, frames)
      routes = frames.to_h { |f| [[f[:page], f[:step]], true] }
      rows = JSON.parse(File.read(path))
      raise Error.new(1, "コメントはJSON配列で指定してください") unless rows.is_a?(Array)
      rows.map.with_index do |row,i|
        unless row.is_a?(Hash) && routes[[row["slide_id"], row["step_id"]]] &&
               row["offset_ms"].is_a?(Integer) && (0..2_147_483_647).cover?(row["offset_ms"]) &&
               row["message"].is_a?(String) && (1..500).cover?(row["message"].strip.size)
          raise Error.new(1, "#{path} のコメント#{i+1}件目の形式またはステップが不正です")
        end
        row.slice(*KEYS)
      end
    rescue JSON::ParserError
      raise Error.new(1, "#{path} のJSONが不正です")
    end
  end
end
