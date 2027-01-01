# frozen_string_literal: true
require "json"
require "cgi/escape"
require_relative "../lib/uzume/source"
require_relative "../lib/uzume/qr"
require_relative "../lib/uzume/dom"
require_relative "prism"
require "uzume_assets"
require_relative "../lib/uzume/boundaries"
require_relative "../lib/uzume/planner"

module Package
  ffi_func :uzume_prepare, [], :int
  ffi_func :uzume_compat, [], :int
  ffi_func :uzume_run, [], :int
end

require_relative "controller"

command = ARGV[0]
if command == "--internal-qr"
  qr = Uzume::QR.new(STDIN.read)
  STDOUT.write(qr.terminal, "\x00", qr.png)
elsif command == "--internal-nodes"
  puts JSON.generate(Uzume::Native.nodes(STDIN.read))
elsif command == "--internal-boundaries"
  print UzumeBoundaries.scan(STDIN.read.lines(chomp: true))
elsif command == "--internal-source"
  puts JSON.generate(UzumeSource.convert(JSON.parse(STDIN.read)))
elsif command == "--internal-templates"
  puts JSON.generate(JSON.parse(STDIN.read).map { |text| UzumeDOM.template(text) })
elsif command == "--internal-assemble"
  puts JSON.generate(UzumeDOM.assemble(JSON.parse(STDIN.read)))
elsif command == "--internal-html"
  print UzumeAssets.html(JSON.parse(STDIN.read))
elsif command == "--internal-plan"
  puts JSON.generate(UzumePlanner.plan(JSON.parse(STDIN.read)))
elsif ARGV.empty? || (ARGV.size == 1 && %w[help --help -h].include?(command))
  print UzumeAssets::HELP
elsif command == "new" && ARGV.size == 2 && !ARGV[1].start_with?("-")
  dir = ARGV[1]
  begin
    Dir.mkdir(dir)
    Dir.mkdir(File.join(dir, "assets"))
    File.binwrite(File.join(dir, "deck.md"), UzumeAssets::DECK)
    puts "作成しました: #{dir}/deck.md"
  rescue SystemCallError => e
    warn "#{dir}: #{e.message}"
    exit 1
  end
elsif %w[build export lint layouts assign-ids preview present].include?(command)
  exit Uzume::Controller.run(ARGV.dup)
else
  exit Package.uzume_run
end
