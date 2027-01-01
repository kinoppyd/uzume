# frozen_string_literal: true

require "open3"
require_relative "code_diff"

module Uzume
  module Motion
    KEYS = %w[transition duration easing enter exit backward match].freeze
    DEFAULT = {"slide"=>"none", "step"=>"morph", "duration"=>300, "easing"=>"ease-in-out",
               "enter"=>"fade-in", "exit"=>"fade-out", "backward"=>"none", "match"=>"auto"}.freeze

    def self.defaults(config)
      unless config.is_a?(Hash) && (config.keys - DEFAULT.keys).empty?
        raise Error.new(1, "animation の設定が不正です")
      end
      validate(DEFAULT.merge(config), 1)
    end

    def self.validate(config, line)
      config.each do |key, value|
        valid = case key
                when "duration" then value.to_s.match?(/\A\d{1,6}(?:ms)?\z/)
                when "easing" then %w[linear ease ease-in ease-out ease-in-out].include?(value)
                when "match" then %w[auto manual].include?(value)
                else value.is_a?(String) && ID.match?(value)
                end
        raise Error.new(line, "animation.#{key} の値が不正です: #{value}") unless valid
      end
      config["duration"] = config["duration"].to_i if config.key?("duration")
      config
    end

    def self.validate_attributes(attrs, line)
      validate(attrs.slice(*KEYS), line)
      if attrs["fit"] && !%w[true false].include?(attrs["fit"])
        raise Error.new(line, "fit は true または false を指定してください")
      end
      if attrs["min-size"] && !attrs["min-size"].match?(/\A[1-9]\d{0,3}\z/)
        raise Error.new(line, "min-size は正の整数です")
      end
    end

    def self.timeline(lines, start)
      lines.each_with_index.filter_map do |text, i|
        next if text.strip.empty?
        body = text.strip.split(/\s+/)
        m = body.shift(4).join(" ").match(/\A(\d{1,6})ms\s+([\w-]+)\s+([\w-]+)\s+(\d{1,6})ms\z/)
        raise Error.new(start+i, "timeline は 0ms title fade 300ms の形式です") unless m
        cue = {delay: m[1].to_i, target: m[2], name: m[3], duration: m[4].to_i, line: start+i}
        body.each do |option|
          key, value = option.split("=", 2)
          case key
          when "unit"
            if !cue[:unit] && %w[char word item line].include?(value)
              cue[:unit] = value
              next
            end
          when "stagger"
            if !cue[:stagger] && /\A\d{1,6}ms\z/.match?(value)
              cue[:stagger] = value.to_i
              next
            end
          end
          raise Error.new(start+i, "timeline の指定が不正です: #{option}")
        end
        if cue[:unit] && %w[chars morph none].include?(cue[:name])
          raise Error.new(start+i, "unit にはCSSまたは独自の演出名を指定してください")
        end
        if cue[:unit].nil? != cue[:stagger].nil?
          raise Error.new(start+i, "unit と stagger は一緒に指定してください")
        end
        cue
      end
    end

    Element = Data.define(:css, :html, :match, :code, :language)

    # Match stable IDs first. Identical content must be unique on both sides.
    def self.match_blocks(previous, current, mode)
      matches = (previous.keys & current.keys).to_h { |id| [id, id] }
      unique = lambda do |blocks|
        blocks.group_by { |_, block| [block.css, block.html] }
              .select { |_, group| group.one? }.transform_values { |group| group.first.first }
      end
      before = unique.call(previous)
      unique.call(current).each do |signature, id|
        source = before[signature]
        next unless source && !current.key?(source) && !previous.key?(id)
        next if current[id].match == "manual"
        next if mode == "manual" && current[id].match != "auto"
        matches[id] = source
      end
      matches
    end

    # Run the parser once per deck, never during playback.
    def self.prepare(frames, frame_blocks)
      pairs = []
      destinations = []
      previous = {}
      frames.each_with_index do |(info, _html), i|
        current = frame_blocks.fetch(i)
        info[:matches] = match_blocks(previous, current, info[:motion]["match"])
        info[:matches].each do |id, source|
          node = current[id]
          from = previous[source]
          next unless from.code && node.code && node.code != from.code
          languages = [node, from].map do |n|
            {"rb"=>"ruby", "js"=>"javascript"}.fetch(n.language, n.language)
          end
          pairs << [from.code, node.code, languages.uniq.one? ? languages.first : "other"]
          destinations << [info, id]
        end
        previous = current
      end
      return if pairs.empty?
      diff(pairs).zip(destinations).each do |plan, (info,id)|
        (info[:code] ||= {})[id] = plan
      end
    end

    def self.diff(pairs)
      other = pairs.reject { |pair| pair.last == "ruby" }
      plans = other.empty? ? [] : external_diff(other)
      pairs.map do |before, after, lang|
        lang == "ruby" ? CodeDiff.match(before, after) : plans.shift
      end
    end

    def self.external_diff(pairs)
      result, err, status = Open3.capture3("node", File.join(Uzume.root,"tools/diff.mjs"),
                                          stdin_data: JSON.generate(pairs))
      raise Error.new(1, "コード差分を生成できません: #{err.lines.last}") unless status.success?
      JSON.parse(result)
    end
  end
end
