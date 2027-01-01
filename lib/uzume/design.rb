# frozen_string_literal: true

module Uzume
  module Design
    ATTRS = %w[file filename caption title header start numbers highlight focus wrap decorate crop position width zoom copy].freeze

    def self.validate(attrs, line)
      %w[numbers wrap copy].each do |key|
        if attrs.key?(key) && !%w[true false].include?(attrs[key].to_s)
          raise Error.new(line, "#{key} は true / false を指定してください")
        end
      end
      {"scheme"=>%w[light dark auto], "header"=>%w[auto none language file both],
       "irb-input"=>%w[terminal field],
       "decoration"=>%w[none frame], "decorate"=>%w[none frame],
       "crop"=>%w[auto contain cover], "position"=>%w[left center right top bottom]}.each do |key, choices|
        if attrs.key?(key) && !choices.include?(attrs[key])
          raise Error.new(line, "#{key} は #{choices.join(' / ')} を指定してください")
        end
      end
      if attrs["start"] && !attrs["start"].to_s.match?(/\A[1-9]\d{0,5}\z/)
        raise Error.new(line, "start は正の行番号です")
      end
      %w[highlight focus].each do |key|
        next unless attrs[key]
        attrs[key].to_s.split(",", -1).each do |part|
          unless part.match?(/\A[1-9]\d{0,5}(-[1-9]\d{0,5})?\z/) && part.split("-").last.to_i >= part.to_i
            raise Error.new(line, "#{key} は 1,3-5 のように指定してください")
          end
        end
      end
    end

    def self.settings(paths, deck)
      config = {"tokens"=>{}}
      sources = paths.filter_map do |dir|
        file = File.join(dir, "design.yml")
        next unless File.file?(file)
        text = File.read(file)
        parsed = Native.convert([["yaml", text]]).first if defined?(Native)
        parsed || Settings.load(text, 1)
      end
      sources << deck.fetch("design", {})
      sources.each do |source|
        unless source.is_a?(Hash) && source.fetch("tokens", {}).is_a?(Hash)
          raise Error.new(1, "design と tokens はマッピングで指定してください")
        end
        config["tokens"].merge!(source.fetch("tokens", {}))
        config.merge!(source.except("tokens"))
      end
      %w[prompt continuation].each do |key|
        next if !config.key?(key) || (config[key].is_a?(String) && config[key].size <= 32 && !config[key].include?("\n"))
        raise Error.new(1, "#{key} は32文字以内の文字列で指定してください")
      end
      validate(config, 1)
      config
    end

    def self.css(config)
      lines = config.fetch("tokens").map do |key, value|
        unless key.to_s.match?(/\A[a-z][a-z0-9-]*\z/) && value.to_s.match?(/\A[\w .%,#()+\/-]+\z/)
          raise Error.new(1, "不正なデザイントークン: #{key}")
        end
        "--#{key}:#{value};"
      end
      "#stage {#{lines.join}}"
    end

    def self.highlight(frames, config, code = nil)
      return frames unless frames.any? { |frame| frame.include?("<pre") }
      output, err, status = Open3.capture3("node", File.join(Uzume.root, "tools/highlight.mjs"),
        stdin_data: JSON.generate([frames, config, code]))
      raise Error.new(1, "コードの色分けに失敗しました #{err}") unless status.success?
      JSON.parse(output)
    end
  end
end
