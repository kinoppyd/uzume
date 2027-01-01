# frozen_string_literal: true

require "open3"
require_relative "uzume/core"
require_relative "uzume/html"

# These adapters are only loaded by development Ruby or the compatibility CLI.
module Uzume
  ROOT = File.expand_path("..", __dir__)

  def self.root
    ROOT
  end

  module CodeDiff
    def self.ruby_nodes(source)
      require "prism"
      tree = Prism.parse(source)
      return nil unless tree.success?
      nodes = []
      stack = [tree.value]
      until stack.empty?
        node = stack.pop
        kind = node.class.name.split("::").last
        if /^(Call|Def|If|Unless|Case|While|Until|Array|Hash|Block|Lambda|Return|Yield|String|InterpolatedString|.*VariableWrite|ConstantWrite)Node$/.match?(kind)
          nodes << [kind, node.location.start_offset, node.location.end_offset]
        end
        stack.concat(node.compact_child_nodes.reverse)
      end
      nodes
    end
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
