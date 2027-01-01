# frozen_string_literal: true

module Uzume
  # Parsers supply UTF-8 byte ranges. Translate once per source, including
  # surrogate pairs, because the player indexes strings in UTF-16 code units.
  module CodeDiff
    def self.nodes(source)
      return Native.nodes(source) if defined?(Native)
      ruby_nodes(source)
    end

    def self.index(source, nodes)
      offsets = {}
      byte = 0
      units = 0
      offsets[0] = 0
      source.each_char do |char|
        byte += char.bytesize
        units += char.bytesize == 4 ? 2 : 1
        offsets[byte] = units
      end
      unless nodes
        nodes = []
        byte = 0
        source.each_line do |line|
          nodes << ["line", byte, byte + line.delete_suffix("\n").bytesize]
          byte += line.bytesize
        end
      end
      unique = {}
      nodes.each do |kind, first, last|
        text = source.byteslice(first, last - first)
        next if text.strip.empty?
        key = [kind, text]
        unique[key] = unique.key?(key) ? nil : [offsets.fetch(first), offsets.fetch(last) - offsets.fetch(first)]
      end
      unique
    end

    def self.match(before, after)
      left = nodes(before)
      right = nodes(after)
      ast = left && right
      source = index(before, ast && left)
      target = index(after, ast && right)
      candidates = []
      source.each do |key, range|
        other = target[key]
        next unless range && other
        candidates << [-range[1], candidates.size, range[0], other[0], key]
      end
      used = {}
      occupied = {}
      moves = []
      candidates.sort.each do |negative, _, from, to, key|
        next if used[from] || occupied[to]
        (-negative).times do |i|
          used[from+i] = true
          occupied[to+i] = true
        end
        shift = 0
        key.last.each_line do |line|
          part = line.delete_suffix("\n")
          length = 0
          part.each_char { |char| length += char.bytesize == 4 ? 2 : 1 }
          unless part.strip.empty?
            moves << {"from"=>from+shift, "to"=>to+shift, "length"=>length, "kind"=>key.first}
          end
          shift += length + 1
        end
      end
      {"mode"=>ast ? "ast" : "lines", "language"=>"ruby", "moves"=>moves}
    end
  end
end
