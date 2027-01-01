# frozen_string_literal: true

require "json"
require "cgi/escape"
require "uzume_assets"
require_relative "../lib/uzume/source"
require_relative "../lib/uzume/dom"
require_relative "../lib/uzume/boundaries"
require_relative "../lib/uzume/planner"
require_relative "prism"
require_relative "passes"
require_relative "../lib/uzume/core"
require_relative "../site/editor/compiler"

module Uzume
  module Design
    def self.highlight(frames, _config, _code)
      frames
    end
  end
  module Motion
    def self.external_diff(pairs)
      return $plans if $plans
      $pending = pairs
      raise CompatibilityRequired, "Tree-sitter"
    end
  end
  module HTML
    def self.convert(_operation, items)
      raise CompatibilityRequired, "HTML5" unless items.empty?
      []
    end
  end
end

begin
  request, resources, $plans = JSON.parse(STDIN.read)
  puts JSON.generate(Uzume::EditorPreview.compile(request, resources))
rescue Uzume::CompatibilityRequired
  puts JSON.generate($pending ? {pairs: $pending} : {compatibility: true})
end
