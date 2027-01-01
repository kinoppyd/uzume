# frozen_string_literal: true

# This file runs only in a dedicated browser worker. User input is data, never Ruby source.
require "js"
require "uzume"
require "erb"
require "cgi/escape"

module Uzume
  module HTML
    def self.convert(operation, items)
      return [] if items.empty?
      keys = Motion::KEYS + %w[fit min-size irb irb-lines] + Design::ATTRS
      JSON.parse(JS.global.convertBlocks(JSON.generate(operation: operation, items: items, keys: keys)).to_s)
    end
  end

  module Design
    # Shiki runs asynchronously after the Ruby pass.
    def self.highlight(frames, _config, _code)
      frames
    end
  end

  module Motion
    def self.external_diff(pairs)
      pairs.map { |pair| JSON.parse(JS.global.matchBlocks(JSON.generate(pair)).to_s) }
    end
  end

end

require_relative "compiler"
