# Run with the development CRuby, outside Bundler. Neither IRB nor Reline is
# a runtime dependency. Compare byte coverage, independent of the palette.
require "irb"
require "irb/color"
require "prism"
require_relative "../runtime/highlighter"

def reference(source, locals)
  ansi = IRB::Color.colorize_code(source, colorable: true, complete: false, local_variables: locals)
  colored = false
  bytes = []
  ansi.split(/(\e\[[\d;]*m)/).each do |piece|
    if piece.start_with?("\e[")
      colored = piece != "\e[0m"
    else
      bytes.concat([colored] * piece.bytesize)
    end
  end
  bytes
end

cases = [
  ["foo", []], ["foo", [:foo]], ["foo(42)", []],
  ['def hello(name)', []], ['puts "こんにちは、#{name}"', [:name]],
  ['{a: 1, b: true}', []], ["# コメント", []], ['"unfinished', []],
  ["[1, 2, 3].map { |n| n * 2 }", []]
]
cases.each do |source, locals|
  bytes = [false] * source.bytesize
  UzumeHighlight.analyze(source, locals)[:spans].each { |a,b,_| bytes.fill(true, a...b) }
  expected = reference(source, locals)
  abort "Color mismatch: #{source} #{bytes.zip(expected).each_index.select { |i| bytes[i] != expected[i] }}" unless bytes == expected
end
puts "PASS IRB #{IRB::VERSION} coverage for #{cases.size} inputs"
