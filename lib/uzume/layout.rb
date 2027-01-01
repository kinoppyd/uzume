# frozen_string_literal: true

require_relative "dom" unless defined?(Uzume::Native)

module Uzume
  class Layout
    Slot = Data.define(:name, :types, :min, :max)
    attr_reader :name, :priority, :parts, :text

    def initialize(path, text = File.read(path), compiled = nil)
      @name = File.basename(path, ".html")
      @text = text
      compiled ||= HTML.convert("templates", [text]).first
      @parts = compiled["parts"]
      root = compiled.fetch("root")
      invalid("ルート要素は1つ必要です") unless root
      slots = compiled.fetch("slots")
      @manual = root["data-manual"] == "true"
      @priority = Integer(root["data-priority"] || "0", exception: false)
      invalid("data-priority は整数です") unless @priority
      @slots = slots.map do |el|
        key = el["name"]
        range = /\A(\d+)(?:\.\.(\d+|\*))?\z/.match(el["arity"].to_s)
        types = el["accepts"].to_s.split
        invalid("slot の name / accepts / arity を確認してください") unless ID.match?(key.to_s) && range && !types.empty?
        min = range[1].to_i
        max = range[2] == "*" ? Float::INFINITY : (range[2] || min.to_s).to_i
        invalid("arity の範囲が逆です") if min > max
        Slot.new(key, types, min, max)
      end
      invalid("slot がないか名前が重複しています") if @slots.empty? || @slots.map(&:name).uniq.size != @slots.size
    end

    def spec
      slots = @slots.map do |s|
        {"name"=>s.name, "types"=>s.types, "min"=>s.min, "max"=>s.max.finite? ? s.max : -1}
      end
      {"name"=>name, "manual"=>@manual, "priority"=>priority, "slots"=>slots}
    end

    def allocate(blocks, names)
      result = @slots.to_h { |slot| [slot.name, []] }
      blocks.each_with_index { |block,i| result.fetch(names.fetch(i)) << block }
      result
    end

    def slot_html(allocation, reserve)
      allocation.to_h do |key, visible|
        items = reserve ? reserve.fetch(key) : visible
        html = items.map do |b|
          hidden = ' inert aria-hidden="true" style="visibility:hidden"' unless visible.include?(b)
          %(<div class="block #{b.type}" data-key="#{b.id}" data-line="#{b.line}"#{hidden}>#{b.html}</div>)
        end.join
        [key, html]
      end
    end

    private

    def invalid(message)
      raise Error.new(1, "#{@name}.html: #{message}")
    end
  end

  class Layouts
    attr_reader :frame_blocks, :frame_images, :frame_code

    def initialize(paths, fragments: {}, texts: nil)
      @fragments = fragments
      texts ||= paths.map { |path| File.read(path) }
      @engine = defined?(Native) ? Native : UzumeDOM
      templates = @engine.templates(texts)
      missing = texts.each_index.select { |i| !templates[i] }
      rows = HTML.convert("templates", missing.map { |i| texts[i] })
      missing.each_with_index { |pos, i| templates[pos] = rows.fetch(i) }
      @all = paths.each_with_index.to_h do |path, i|
        layout = Layout.new(path, texts[i], templates[i])
        [layout.name, layout]
      end
    end

    def frames(page)
      render_pages([page])
    end

    def render_pages(pages)
      plans = Planning.run(pages, @all.values)
      pending = pages.each_with_index.flat_map do |page,p|
        frames = plans.fetch(p)
        states = Planning.restore(page, frames)
        placements = frames.each_with_index.map do |frame,i|
          layout = @all.fetch(frame.fetch("layout"))
          layout.allocate(states.fetch(i), frame.fetch("destinations"))
        end
        groups = []
        page.steps.each_with_index do |step,i|
          groups << [] if i.zero? || step.action == "reset"
          groups.last << i
        end
        reserved = {}
        if page.reserve
          groups.each do |indices|
            next if indices.size == 1
            # Keep a slot's insertion order even when an item is removed.
            pools = placements[indices.first].keys.to_h do |key|
              [key, indices.flat_map { |i| placements[i][key] }.uniq(&:id)]
            end
            indices.each do |i|
              reserved[i] = pools.to_h do |key, items|
                active = placements[i][key].to_h { |b| [b.id, b] }
                [key, items.map { |b| active[b.id] || b }]
              end
            end
          end
        end
        ratio = page.style["ratio"]
        if ratio && frames.any? { |f| !%w[split columns compare].include?(f["layout"]) }
          raise Error.new(page.line, "ratio は split / columns / compare で指定してください")
        end
        media = placements.flat_map { |slots| slots.fetch("media", []) }
        split_ratio = media.any? { |b| b.type == "component" } ? "4:8" : "5:7"
        group = 0
        page.steps.each_with_index.map do |step,i|
          group += 1 if step.action == "reset"
          frame = frames.fetch(i)
          layout = @all.fetch(frame.fetch("layout"))
          allocation = placements.fetch(i)
          zoom = step.motion["zoom"]
          if zoom && zoom != "none" && !allocation.values.flatten.any? { |item| item.id == zoom && item.type == "image" }
            raise Error.new(step.line, "zoom の対象となる画像がありません: #{zoom}")
          end
          info = {page: page.id, step: step.id, line: step.line, layout: layout.name,
                  motion: step.motion, timeline: step.timeline,
                  reason: frame.fetch("reason"), slots: allocation.transform_values { |items| items.map(&:id) }}
          info[:margin] = page.style.fetch("margin", "narrow")
          info[:align] = page.style.fetch("align", "auto")
          info[:variant] = step.variant
          info[:ratio] = ratio || (layout.name == "split" ? split_ratio : "6:6")
          info[:group] = page.reserve ? group.to_s : ""
          info[:pdf] = page.pdf_steps.include?(step.id) if page.pdf_steps
          [info, layout, allocation, reserved[i]]
        end
      end
      assemble(pending)
    end

    private

    def assemble(pending)
      @frame_blocks = []
      @frame_images = []
      @frame_code = Array.new(pending.size)
      templates = {}
      indices = {}
      jobs = []
      custom = {}
      frames = pending.map.with_index do |(info, layout, visible, reserve), index|
        slots = reserve || visible
        unless layout.parts && slots.values.all? { |items| items.all? { |b| b.type == "component" || @fragments.key?(b.html) } }
          custom[index] = [layout.text, layout.slot_html(visible, reserve)]
          next [info, nil]
        end

        templates[layout.name] = layout.parts
        blocks = {}
        payload = slots.to_h do |name, items|
          shown = visible.fetch(name).to_h { |b| [b.id, true] }
          refs = items.map do |b|
            if shown[b.id]
              node = @fragments[b.html]
              blocks[b.id] = Motion::Element.new("block #{b.type}", b.html, node&.dig("attrs", "match"),
                                                  node&.fetch("code"), node&.fetch("language"))
            end
            [indices[b] ||= indices.size, !shown[b.id]]
          end
          [name, refs]
        end
        @frame_blocks[index] = blocks
        jobs << {"layout"=>layout.name, "slots"=>payload}
        [info, nil]
      end
      rendered = HTML.convert("frames", custom.values)
      custom.keys.each_with_index do |index, i|
        row = rendered.fetch(i)
        frames[index][1] = row.fetch("html")
        @frame_images[index] = row.fetch("images")
        @frame_blocks[index] = row.fetch("blocks").to_h do |entry|
          [entry[0], Motion::Element.new(entry[1], entry[2], entry[3], entry[4], entry[5])]
        end
      end
      unless jobs.empty?
        data = indices.keys.map do |b|
          node = @fragments[b.html]
          snippet = if node && node["code"]
                      [b.html, node["code"], node["attrs"], node["language"]]
                    end
          {"id"=>b.id, "type"=>b.type, "line"=>b.line, "html"=>b.html, "image"=>node&.dig("image"), "code"=>snippet}
        end
        output = @engine.assemble("templates"=>templates, "blocks"=>data, "frames"=>jobs).each
        frames.each_with_index do |frame, index|
          frame[1], @frame_images[index], @frame_code[index] = output.next unless frame[1]
        end
      end
      frames
    end
  end
end
