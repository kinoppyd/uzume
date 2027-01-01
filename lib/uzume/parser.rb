# frozen_string_literal: true

require_relative "boundaries" unless defined?(Uzume::Native)
require_relative "source" unless defined?(Uzume::Native)

module Uzume
  class Markdown
    def self.blocks(text, start, parsed = nil, consoles = [])
      nodes = parsed || fallback([text]).first
      nodes.map do |node|
        line = start + node.fetch("location") - 1
        attrs = node.fetch("attrs")
        Motion.validate_attributes(attrs, line)
        Design.validate(attrs, line)
        if attrs.key?("irb") || attrs.key?("irb-lines")
          Components.validate_example(node, consoles, line)
        end
        block(attrs["id"], attrs["slot"], node.fetch("type"), line, node.fetch("html"))
      end
    end

    def self.block(id, slot, type, line, html)
      [id,slot].compact.each do |name|
        raise Error.new(line, "無効なIDまたはスロット名: #{name}") unless ID.match?(name)
      end
      Block.new(id || "block-#{line}", type, line, html, slot)
    end
  end

  class Parser
    Segment = Struct.new(:kind, :line, :first, :options, :action, :target, :body) do
      def components
        @components ||= []
      end

      def documents
        @documents ||= begin
          cursor = first
          lines = body.lines
          docs = []
          components.each do |from, to, type|
            docs << ["markdown", lines[cursor-first...from-first].join, cursor+1]
            docs << [type, lines[from+1-first...to-first].join, from+1]
            cursor = to + 1
          end
          docs << ["markdown", lines.drop(cursor-first).join, cursor+1]
        end
      end

      def content(parsed, consoles)
        result = []
        cues = []
        documents.each do |type, text, line|
          if type == "timeline"
            cues.concat(Motion.timeline(text.lines, line+1))
          elsif type == "markdown"
            result.concat(Markdown.blocks(text, line, parsed[[type, text]], consoles))
          else
            result << Components.block(type, text, line, parsed[[type, text]])
          end
        end
        [result, cues]
      end
    end
    PAGE_KEYS = (%w[id step layout scope reserve pdf align margin ratio variant zoom scheme] + Motion::KEYS).freeze

    VARIANTS = %w[default emphasis question answer warning success failure aside punchline demo summary].freeze

    attr_reader :fragments, :globals

    def initialize(source)
      @lines = source.lines(chomp: true)
      @eol = source.include?("\r\n") ? "\r\n" : "\n"
      @terminated = source.end_with?("\n")
    end

    def parse
      @edits = {}
      @settings = {}
      @start = 0
      frontmatter
      defaults = Motion.defaults(@settings.fetch("animation", {}))
      @globals = Components.globals(@settings)
      consoles = @globals.filter_map { |g| g[:trigger] if g[:type] == "irb" }
      segments = split
      parsed = {}
      @fragments = {}
      requests = segments.flat_map(&:documents).filter_map do |type, text, _|
        [type, text] unless type == "timeline"
      end.uniq
      if defined?(Native)
        parsed = requests.zip(Native.convert(requests)).to_h
        # Only the native parser certifies a fragment for direct assembly.
        parsed.each do |(type, _), nodes|
          next unless type == "markdown" && nodes
          nodes.each { |node| @fragments[node.fetch("html")] = node }
        end
      else
        requests.each do |key|
          parsed[key] = UzumeSource.markdown(key.last) if key.first == "markdown"
        end
      end
      missing = requests.select { |key| key.first == "markdown" && !parsed[key] }
      unless missing.empty?
        rows = Markdown.fallback(missing.map(&:last))
        missing.each_with_index { |key, i| parsed[key] = rows.fetch(i) }
      end
      pages = segments.slice_before { |s| s.kind == :page }.to_a
      page_ids = reserve(pages.map(&:first))
      result = pages.map do |parts|
        head = parts.first
        opts = head.options
        pid = opts["id"] || generate("p", head.body, page_ids)
        step_ids = reserve(parts, first_step: true)
        style = opts.slice("margin", "ratio", "align")
        unless %w[narrow standard].include?(style.fetch("margin", "narrow"))
          raise Error.new(head.line, "margin は narrow または standard を指定してください")
        end
        unless %w[left center right].include?(style.fetch("align", "left"))
          raise Error.new(head.line, "align は left / center / right を指定してください")
        end
        variant = @settings.fetch("variant", "default")
        steps = parts.map do |s|
          first = s == head
          key = first ? "step" : "id"
          sid = s.options[key] || generate("s", s.body, step_ids)
          s.options["id"] = pid if first
          s.options[key] = sid
          @edits[s.first - 1] = header(s)
          blocks, timeline = s.content(parsed, consoles)
          motion = defaults.merge(opts.slice(*Motion::KEYS)).merge(s.options.slice(*Motion::KEYS))
          motion["transition"] ||= first ? defaults["slide"] : defaults["step"]
          if s.action == "replace" && blocks.size != 1
            raise Error.new(s.line, "replace は置換するブロックを1つ指定してください")
          end
          if s.action == "remove" && !blocks.empty?
            raise Error.new(s.line, "remove の後に本文は指定できません")
          end
          variant = s.options.fetch("variant", variant)
          raise Error.new(s.line, "未知の variant: #{variant}") unless VARIANTS.include?(variant)
          Motion.validate(motion, s.line)
          style_opts = s.options.slice("zoom", "scheme")
          Design.validate(style_opts, s.line)
          motion.merge!(style_opts)
          motion["scheme"] ||= opts["scheme"] if opts["scheme"]
          Step.new(sid, s.line, s.action, s.target, blocks, motion, timeline, variant)
        end
        scope = opts.fetch("scope", @settings.fetch("scope", "page"))
        raise Error.new(head.line, "scope は page または step を指定してください") unless %w[page step].include?(scope)
        unless %w[true false].include?(opts.fetch("reserve", "false"))
          raise Error.new(head.line, "reserve は true または false を指定してください")
        end
        reserve = opts.fetch("reserve", scope == "page" ? "true" : "false") == "true"
        raise Error.new(head.line, "reserve=true は scope=page 専用です") if reserve && scope != "page"
        Page.new(pid, head.line, opts["layout"], scope, reserve, steps, pdf_steps(head, steps), style)
      end
      Deck.new(@settings, result)
    end

    def with_ids
      parse unless @edits
      lines = @lines.dup
      @edits.each { |index, text| lines[index] = text unless index < @start }
      lines.insert(@start, @edits.fetch(@start-1)) if @edits.key?(@start-1)
      lines.join(@eol) + (@terminated ? @eol : "")
    end

    private

    def pdf_steps(head, steps)
      value = head.options["pdf"]
      return nil if !value || value == "last"
      ids = steps.map(&:id)
      return ids if value == "all"
      selected = value.split(",", -1)
      unknown = selected - ids
      unless unknown.empty?
        raise Error.new(head.line, "PDF のステップが見つかりません: #{unknown.join(', ')}（候補: #{ids.join(', ')}）")
      end
      raise Error.new(head.line, "PDF のステップが重複しています") unless selected.uniq == selected
      selected
    end

    def frontmatter
      return unless @lines.first == "---" && @lines[1]&.match?(/\A[a-z_]+:/)
      stop = (1...@lines.size).find { |i| @lines[i] == "---" }
      raise Error.new(1, "メタデータの終端 --- がありません") unless stop
      text = @lines[1...stop].join("\n")
      parsed = Native.convert([["yaml", text]]).first if defined?(Native)
      @settings = parsed || Settings.load(text, 1)
      raise Error.new(1, "メタデータはマッピングを指定してください") unless Hash === @settings
      @start = stop + 1
    end

    def split
      parts = []
      component = nil
      first = @start
      scanner = defined?(Native) ? Native : UzumeBoundaries
      tags = scanner.scan(@lines.drop(first))
      (first...@lines.size).each do |index|
        text = @lines[index]
        case tags[index-first]
        when "C"
          component = [index, text.split.last]
        when "E"
          parts.last.components << [component.first, index, component.last]
          component = nil
        when "D"
          segment = delimiter(text.rstrip, index + 1)
          if segment.kind == :step && parts.empty?
            raise Error.new(index + 1, "最初のページより前にステップがあります")
          end
          parts << segment
          next
        end
        if parts.empty? && text.strip.empty?
          @start = index + 1
          next
        end
        parts << Segment.new(:page, index+1, @start, {}, "append", nil, +"") if parts.empty?
        parts.last.body << text << "\n"
      end
      raise Error.new(component.first + 1, "部品を ::: で閉じてください") if component
      raise Error.new(1, "原稿が空です") if parts.empty?
      parts
    end

    def delimiter(text, line)
      match = text.match(/\A(---|\+\+\+)(?:\s+(reset|(?:remove|replace)\([\w-]+\)))?(?:\s+\{([^{}]*)\})?\z/)
      raise Error.new(line, "不正な区切り: #{text}") unless match
      page = match[1] == "---"
      raise Error.new(line, "ページにステップ操作は指定できません") if page && match[2]
      action, target = (match[2] || "append").split(/[()]/)
      opts = {}
      match[3].to_s.split.each do |token|
        k, v = token.start_with?("#") ? ["id", token[1..]] : token.split("=",2)
        values = k == "pdf" ? v.to_s.split(",", -1) : [v.to_s]
        valid = !values.empty? && values.all? { |value| ID.match?(value) }
        if k == "ratio" && page
          raise Error.new(line, "ratio は 3:9 〜 9:3 の計12列で指定してください") unless %w[3:9 4:8 5:7 6:6 7:5 8:4 9:3].include?(v)
          valid = true
        end
        unless (page ? PAGE_KEYS : %w[id variant zoom scheme] + Motion::KEYS).include?(k) && valid && !opts.key?(k)
          raise Error.new(line, "無効なオプション: #{token}")
        end
        opts[k] = v
      end
      Segment.new(page ? :page : :step, line, line, opts, action, target, +"")
    end

    def reserve(parts, first_step: false)
      ids = {}
      parts.each_with_index do |s,i|
        id = s.options[first_step && i.zero? ? "step" : "id"]
        next unless id
        raise Error.new(s.line, "IDの重複: #{id}") if ids[id]
        ids[id] = true
      end
      ids
    end

    def generate(prefix, body, ids)
      base = "#{prefix}-#{Digest::SHA256.hexdigest(body.strip)[0,10]}"
      id = base
      counter = 1
      while ids[id]
        counter += 1
        id = "#{base}-#{counter}"
      end
      ids[id] = true
      id
    end

    def header(s)
      command = s.kind == :page ? "---" : "+++"
      command += " #{s.action}" unless s.action == "append"
      command += "(#{s.target})" if s.target
      opts = s.options.map { |key,v| key == "id" ? "##{v}" : "#{key}=#{v}" }
      "#{command} {#{opts.join(' ')}}"
    end
  end
end
