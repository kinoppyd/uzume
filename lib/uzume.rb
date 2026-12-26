# frozen_string_literal: true

require_relative "uzume/core"

# These adapters are only loaded by development Ruby or the compatibility CLI.
module Uzume
  ROOT = File.expand_path("..", __dir__)

  def self.root
    ROOT
  end

  class Markdown
    def self.fallback(texts)
      HTML.convert("markdown", texts.map { |text| kramdown(text) })
    end

    def self.kramdown(text)
      require "kramdown"
      require "kramdown-parser-gfm"
      doc = Kramdown::Document.new(text, input: "GFM", auto_ids: false,
                                  syntax_highlighter: nil, hard_wrap: false,
                                  math_engine: nil, smart_quotes: %w[apos apos quot quot])
      doc.root.children.filter_map do |node|
        next if node.type == :blank || node.type == :xml_comment
        root = doc.root.dup
        root.children = [node]
        html, = Kramdown::Converter::Html.convert(root, doc.options)
        [node.options[:location] || 1, html]
      end
    end
  end
end
