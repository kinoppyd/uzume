# frozen_string_literal: true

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

  module Design
    def self.highlight(frames, config, code = nil)
      return frames unless frames.any? { |frame| frame.include?("<pre") }
      output, err, status = Open3.capture3("node", File.join(Uzume.root, "tools/highlight.mjs"),
        stdin_data: JSON.generate([frames, config, code]))
      raise Error.new(1, "コードの色分けに失敗しました #{err}") unless status.success?
      JSON.parse(output)
    end
  end

  module Motion
    def self.external_diff(pairs)
      result, err, status = Open3.capture3("node", File.join(Uzume.root,"tools/diff.mjs"),
                                          stdin_data: JSON.generate(pairs))
      raise Error.new(1, "コード差分を生成できません: #{err.lines.last}") unless status.success?
      JSON.parse(result)
    end
  end
end
