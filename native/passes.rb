# frozen_string_literal: true

module Uzume
  class CompatibilityRequired < StandardError; end

  def self.root
    ENV.fetch("UZUME_RUNTIME")
  end

  class Markdown
    def self.fallback(_text)
      raise CompatibilityRequired, "GFM"
    end
  end

  # Same interface as the CRuby bridge, without spawning or serializing.
  module Native
    def self.scan(lines)
      UzumeBoundaries.scan(lines)
    end

    def self.plan(request)
      UzumePlanner.plan(request)
    end

    def self.templates(texts)
      texts.map { |text| UzumeDOM.template(text) }
    end

    def self.assemble(request)
      UzumeDOM.assemble(request)
    end

    def self.convert(requests)
      results = UzumeSource.convert(requests)
      raise CompatibilityRequired, "Markdown/YAML" if results.include?(nil)
      results
    end

    def self.html(data)
      UzumeAssets.html(data)
    end
  end
end
