# frozen_string_literal: true

require "open3"

module Uzume
  # One invocation per batch, regardless of the number of pages or steps.
  module HTML
    def self.convert(operation, items)
      return [] if items.empty?
      input = {operation: operation, items: items, keys: Motion::KEYS + %w[fit min-size irb irb-lines] + Design::ATTRS}
      output, err, status = Open3.capture3("node", File.join(Uzume.root, "tools/html.mjs"),
                                          stdin_data: JSON.generate(input))
      raise Error.new(1, "HTML5変換に失敗しました: #{err}") unless status.success?
      rows = JSON.parse(output)
      return rows if rows.is_a?(Array) && rows.size == items.size
      raise Error.new(1, "HTML5変換の結果数が不正です")
    end
  end
end
