# frozen_string_literal: true

module Uzume
  module Settings
    def self.load(text, line)
      require "yaml"
      YAML.safe_load(text)
    rescue Psych::Exception => e
      raise Error.new(line, e.message)
    end
  end

  # Both global overlays and local blocks use the same validated descriptors.
  module Components
    def self.options(type, opts, line)
      type = "irb" if type == "picoruby-irb"
      raise Error.new(line, "未知の部品: #{type}") unless %w[irb spectrogram].include?(type)
      life = opts.fetch("lifecycle", "destroy")
      unless %w[destroy suspend persistent].include?(life)
        raise Error.new(line, "lifecycle は destroy / suspend / persistent です")
      end
      if opts.key?("source") && (type != "spectrogram" || opts["source"] != "microphone")
        raise Error.new(line, "source は spectrogram の microphone のみ対応しています")
      end
      config = {type: type, lifecycle: life}
      if opts.key?("input")
        unless type == "irb" && %w[terminal field].include?(opts["input"])
          raise Error.new(line, "input は IRB で terminal / field を指定してください")
        end
        config[:input] = opts["input"]
      end
      config
    end

    def self.globals(settings)
      entries = settings.fetch("globals", [])
      raise Error.new(1, "globals はリストで指定してください") unless entries.is_a?(Array)
      triggers = {}
      entries.map do |entry|
        unless entry.is_a?(Hash) && (entry.keys - %w[component lifecycle trigger source display input]).empty? &&
               (entry.fetch("display", "overlay") == "overlay" ||
                (entry["component"] == "spectrogram" && entry["display"] == "footer"))
          raise Error.new(1, "globals の指定が不正です。display は overlay（spectrogram は footer も可）です")
        end
        config = options(entry["component"], entry, 1)
        key = entry["trigger"].to_s.downcase
        unless key.match?(/\A[a-z0-9]\z/) && !triggers[key]
          raise Error.new(1, "trigger は重複しない英数字1文字で指定してください")
        end
        triggers[key] = true
        config[:display] = "footer" if entry["display"] == "footer"
        config.merge(trigger: key)
      end
    end

    def self.validate_example(node, consoles, line)
      attrs = node.fetch("attrs")
      if attrs.key?("irb") && attrs.key?("irb-lines")
        raise Error.new(line, "irb と irb-lines はどちらか一方を指定してください")
      end
      unless node["type"] == "code" && node["language"] == "ruby"
        raise Error.new(line, "irb / irb-lines は ruby のコードブロックに指定してください")
      end
      key = attrs["irb"] || attrs["irb-lines"]
      raise Error.new(line, "globals に対応する IRB がありません: #{key}") unless consoles.include?(key.downcase)
      source = node.fetch("code").chomp
      parts = attrs["irb-lines"] ? source.lines(chomp: true) : [source]
      if source.strip.empty? || parts.any? { |part| part.size > 4096 }
        raise Error.new(line, "IRB に挿入するコードは空でない4096文字以内の式にしてください")
      end
    end

    def self.block(type, text, line, parsed = nil)
      opts = parsed || Settings.load(text, line) || {}
      unless opts.is_a?(Hash) && (opts.keys - %w[id lifecycle slot source input]).empty?
        raise Error.new(line, "部品の設定は id / lifecycle / slot / source / input で指定してください")
      end
      config = options(type, opts, line)
      id = opts.fetch("id", "component-#{line}")
      slot = opts["slot"]
      unless [id, slot].compact.all? { |v| v.is_a?(String) && ID.match?(v) } && id
        raise Error.new(line, "部品のIDまたはスロット名が不正です")
      end
      input = config[:input] ? %( data-input="#{config[:input]}") : ""
      html = %(<div data-uzume="#{config[:type]}" data-life="#{config[:lifecycle]}"#{input}></div>)
      Block.new(id, "component", line, html, slot)
    end
  end
end
