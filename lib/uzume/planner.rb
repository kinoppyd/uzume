# frozen_string_literal: true

# The planning pass only sees structural data. HTML stays with the renderer.
# A block number refers to its position in the page's flattened source blocks.
module UzumePlanner
  Block = Struct.new(:number, :id, :type, :slot, :line)
  Slot = Struct.new(:name, :types, :min, :max)
  Template = Struct.new(:name, :priority, :slots, :manual)

  def self.plan(input)
    templates = input["templates"].map do |layout|
      slots = layout["slots"].map { |s| Slot.new(s["name"], s["types"], s["min"], s["max"]) }
      Template.new(layout["name"], layout["priority"], slots, layout["manual"])
    end
    pages = input["pages"].map do |page|
      states = transitions(page["steps"])
      if input["states_only"]
        states.map { |state| frame(state, "", "", []) }
      elsif page["scope"] == "page"
        frames = select_layout(page, templates, states, page["line"])
        states.each_with_index { |state,i| validate_cues(page["steps"][i]["cues"], state) }
        frames
      else
        states.each_with_index.map do |state,i|
          step = page["steps"][i]
          selected = select_layout(page, templates, [state], step["line"]).first
          validate_cues(step["cues"], state)
          selected
        end
      end
    end
    {"pages"=>pages}
  rescue ArgumentError => e
    {"error"=>e.message}
  end

  def self.validate_cues(cues, state)
    units = {}
    cues.each do |cue|
      id = cue["target"]
      line = cue["line"]
      target = state.find { |b| b.id == id }
      raise ArgumentError, "#{line}:タイムラインの対象がありません: #{id}" unless target
      unit = cue["name"] == "chars" ? "char" : cue["unit"]
      next unless unit
      if units[id] && units[id] != unit
        raise ArgumentError, "#{line}:同じ対象に複数の分割単位を指定できません"
      end
      units[id] = unit
      next unless cue["unit"]
      valid = case unit
              when "item" then target.type == "list"
              when "line" then target.type == "code"
              else %w[heading text quote list].include?(target.type)
              end
      raise ArgumentError, "#{line}:unit=#{unit} は #{target.type} に使えません" unless valid
    end
  end

  def self.transitions(steps)
    number = 0
    current = []
    steps.map do |step|
      items = step["blocks"].map do |b|
        block = Block.new(number, b["id"], b["type"], b["slot"], b["line"])
        number += 1
        block
      end
      action = step["action"]
      if action == "reset"
        current = items
      elsif action == "append"
        current = current + items
      else
        target = step["target"]
        index = current.index { |b| b.id == target }
        raise ArgumentError, "#{step['line']}:対象が見つかりません: #{target}" unless index
        old = current[index]
        if action == "replace"
          replacement = items.first
          replacement.id = old.id
          replacement.slot = old.slot if replacement.slot.empty?
        end
        current = current.take(index) + items + current.drop(index+1)
      end
      seen = {}
      current.each do |block|
        raise ArgumentError, "#{block.line}:要素IDの重複: #{block.id}" if seen[block.id]
        seen[block.id] = true
      end
      current
    end
  end

  def self.frame(state, name, reason, destinations)
    {"layout"=>name, "reason"=>reason, "destinations"=>destinations,
     "blocks"=>state.map { |block| [block.number, block.id, block.slot] }}
  end

  # Reserve explicitly named slots first, retaining document order in the result.
  def self.allocate(template, states)
    slots = template.slots
    ordered = slots.reject { |s| s.types.include?("*") } + slots.select { |s| s.types.include?("*") }
    peaks = {}
    slots.each { |s| peaks[s.name] = 0 }
    allocations = []
    states.each do |blocks|
      counts = {}
      slots.each { |s| counts[s.name] = 0 }
      names = blocks.map { |_| "" }
      [false,true].each do |unnamed|
        blocks.each_with_index do |block,i|
          next unless block.slot.empty? == unnamed
          slot = ordered.find do |s|
            (unnamed || block.slot == s.name) && (s.types.include?("*") || s.types.include?(block.type)) &&
              (s.max < 0 || counts[s.name] < s.max)
          end
          return "#{block.line}行の#{block.type}を配置できません" unless slot
          names[i] = slot.name
          counts[slot.name] += 1
        end
      end
      slots.each do |s|
        peaks[s.name] = counts[s.name] if counts[s.name] > peaks[s.name]
      end
      allocations << names
    end
    slots.each do |s|
      peak = peaks[s.name]
      return "#{s.name} は#{s.min}件以上必要です（最大#{peak}件）" if peak < s.min
    end
    allocations
  end

  def self.select_layout(page, templates, states, line)
    direct = states.any? { |blocks| blocks.any? { |b| %w[left right third fourth].include?(b.slot) } }
    requested = direct ? "columns" : page["layout"]
    candidates = templates.select { |t| requested.empty? ? !t.manual : requested == t.name }
    if !requested.empty? && candidates.empty?
      raise ArgumentError, "#{line}:未知のレイアウト: #{requested}"
    end
    reasons = []
    winners = []
    priority = 0
    placements = []
    candidates.each do |template|
      result = allocate(template, states)
      if result.is_a?(String)
        reasons << "#{template.name}: #{result}"
      elsif winners.empty? || template.priority > priority
        winners = [template.name]
        priority = template.priority
        placements = result
      elsif template.priority == priority
        winners << template.name
      end
    end
    raise ArgumentError, "#{line}:レイアウト不一致: #{reasons.join(' / ')}" if winners.empty?
    if winners.size > 1
      raise ArgumentError, "#{line}:レイアウトが競合: #{winners.join(', ')}。layout= で指定してください"
    end
    reason = direct ? "columns" : !requested.empty? ? "explicit" : "auto (#{page['scope']}, priority #{priority})"
    states.each_with_index.map { |state,i| frame(state, winners.first, reason, placements[i]) }
  end
end
