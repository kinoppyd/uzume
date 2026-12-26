require "kramdown"
require "kramdown-parser-gfm"
puts Kramdown::Document.new(STDIN.read, input: "GFM").to_html
