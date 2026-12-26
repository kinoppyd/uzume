# frozen_string_literal: true

# One ASCII tag per source line. Both the CRuby parser and Spinel use this
# state machine, after the front matter has been stripped.
module UzumeBoundaries
  def self.scan(lines)
    fence = ""
    component = false
    tags = +""
    lines.each do |line|
      tag = "."
      if component
        if line.rstrip == ":::"
          tag = "E"
          component = false
        end
      elsif !fence.empty?
        close = line.rstrip.sub(/\A {0,3}/, "")
        if close.start_with?(fence) && close.match?(/\A(`+|~+)\z/)
          fence = ""
        end
      elsif line.match?(/\A:::\s+(irb|picoruby-irb|spectrogram|timeline)\s*\z/)
        tag = "C"
        component = true
      elsif line.match?(/\A {0,3}(`{3,}|~{3,})/)
        fence = line.lstrip[/\A(`+|~+)/]
      elsif line.match?(/\A---(?:\s*\{|\s*\z)|\A\+\+\+(?:\s|\z)/)
        tag = "D"
      end
      tags << tag
    end
    tags
  end
end
