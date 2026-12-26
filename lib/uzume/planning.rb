# frozen_string_literal: true

require_relative "planner" unless defined?(Uzume::Native)

module Uzume
  # Exchange metadata once per deck, never the Markdown, HTML or asset bytes.
  module Planning
    def self.request(pages, layouts)
      specs = pages.map do |page|
        steps = page.steps.map do |step|
          blocks = step.blocks.map do |b|
            {"id"=>b.id, "slot"=>b.slot.to_s, "type"=>b.type, "line"=>b.line}
          end
          cues = step.timeline.map { |cue| cue.slice(:line,:target,:name,:unit).transform_keys(&:to_s) }
          {"action"=>step.action, "line"=>step.line, "target"=>step.target.to_s, "blocks"=>blocks, "cues"=>cues}
        end
        {"line"=>page.line, "scope"=>page.scope, "layout"=>page.layout.to_s, "steps"=>steps}
      end
      {"pages"=>specs, "states_only"=>layouts.nil?, "templates"=>Array(layouts).map(&:spec)}
    end

    def self.run(pages, layouts = nil)
      engine = defined?(Native) ? Native : UzumePlanner
      result = engine.plan(request(pages, layouts))
      if result["error"]
        line, message = result["error"].split(":",2)
        raise Error.new(line.to_i, message)
      end
      result.fetch("pages")
    end

    # Preserve identity for unchanged blocks. A replacement keeps its own HTML.
    def self.restore(page, frames)
      blocks = page.steps.flat_map(&:blocks)
      frames.map do |frame|
        frame.fetch("blocks").map do |number, id, slot|
          block = blocks.fetch(number)
          if block.id != id || block.slot.to_s != slot
            block = blocks[number] = block.with(id: id, slot: slot.empty? ? nil : slot)
          end
          block
        end.freeze
      end
    end
  end

  module States
    def self.for(page)
      Planning.restore(page, Planning.run([page]).first)
    end
  end
end
