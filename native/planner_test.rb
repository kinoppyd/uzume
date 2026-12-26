# frozen_string_literal: true

require "open3"
require "tmpdir"
require "fileutils"
require_relative "../lib/uzume"

binary = File.expand_path(ARGV.fetch(0, "release/uzume"))
root = File.expand_path("..", __dir__)
layouts = Dir["#{root}/themes/default/layouts/*.html"].sort.map { |p| Uzume::Layout.new(p) }
request = ->(text) { Uzume::Planning.request(Uzume::Parser.new(text).parse.pages, layouts) }

def compare(binary, input, name)
  expected = UzumePlanner.plan(input)
  output, err, status = Open3.capture3(binary, "--internal-plan", stdin_data: JSON.generate(input))
  abort "#{name}: #{status} #{err}" unless status.success?
  actual = JSON.parse(output)
  return if actual == expected
  abort "#{name}: expected #{expected.inspect[0,500]}, got #{actual.inspect[0,500]}"
end

Dir["#{root}/examples/*/deck.md"].sort.each do |path|
  input = request.call(File.read(path))
  compare(binary, input, path)
  compare(binary, input.merge("states_only"=>true,"templates"=>[]), path)
end
puts "PASS all example decks, layouts and states-only plans"

cases = [
  "# T\n\n+++ remove(missing)",
  "A\n{: #a}\n\nB\n{: #a}",
  "--- {layout=missing}\nA",
  "--- {layout=title}\nA",
  "--- {layout=split}\n# A\n\nB",
  "--- {scope=step layout=title}\n# A\n+++\nB",
  "# A\n\n::: timeline\n0ms absent fade 300ms\n:::",
  "# A {#a}\n\n::: timeline\n0ms a zoom 300ms unit=line stagger=50ms\n:::",
  "# A {#a}\n\n::: timeline\n0ms a chars 300ms\n0ms a fade 300ms unit=word stagger=10ms\n:::"
]
cases.each_with_index do |text,i|
  input = request.call(text)
  abort "Expected diagnostic #{i}" unless UzumePlanner.plan(input)["error"]
  compare(binary, input, "error #{i}")
end
conflict = request.call("# A")
title = conflict["templates"].find { |t| t["name"]=="title" }
conflict["templates"] << title.merge("name"=>"別の表紙")
compare(binary, conflict, "ambiguous priority")
puts "PASS missing targets, duplicates, ambiguity, slot constraints and cue errors"

# Use the same compiled process for an entire deck, including empty states,
# explicit slots, slot inheritance through replacement and negative priorities.
rng = Random.new(410)
pages = Array.new(120) do |i|
  scope = rng.rand(2).zero? ? "page" : "step"
  md = "--- {scope=#{scope}}\n# Page #{i} {#head}\n\n"
  ids = []
  10.times do |j|
    id = "p#{j}"
    slot = i.even? ? %w[left right].sample(random:rng) : "body"
    action = %w[replace remove append reset append].sample(random:rng)
    if ids.empty? || action == "append"
      md << "+++\n\nText #{j}\n{: ##{id} slot=\"#{slot}\"}\n\n"
      ids << id
    elsif action == "reset"
      ids.clear
      md << "+++ reset\n\n"
    else
      target = ids.sample(random:rng)
      md << "+++ #{action}(#{target})\n\n"
      md << "Replacement #{j}\n\n" if action == "replace"
      ids.delete(target) if action == "remove"
    end
  end
  request.call(md)["pages"].first
end
input = request.call("# T").merge("pages"=>pages)
abort "Invalid stress fixture" if UzumePlanner.plan(input)["error"]
compare(binary, input, "mixed deck")
puts "PASS #{pages.size} pages / #{pages.sum { |p| p['steps'].size }} steps"

Dir.mktmpdir("uzume-fast-") do |dir|
  # No usable extraction directory. A CRuby fallback would fail here.
  env = {"TMPDIR"=>File.join(dir, "absent"), "PATH"=>"/no-tools"}
  expected = IO.popen([File.join(root,"bin/uzume"),"help"], &:read)
  [[],["-h"],["help"],["--help"]].each do |args|
    actual, err, status = Open3.capture3(env, binary, *args, chdir:dir)
    abort "help: #{err}" unless status.success? && actual == expected
  end
  args = [env,binary,"new","新しい 資料"]
  _, err, status = Open3.capture3(*args, chdir:dir)
  abort "new: #{err}" unless status.success?
  deck = File.join(dir,"新しい 資料/deck.md")
  abort unless FileUtils.compare_file(deck,File.join(root,"examples/demo/deck.md"))
  abort unless File.directory?(File.join(dir,"新しい 資料/assets"))
  File.write(deck, "keep")
  _, _, status = Open3.capture3(*args, chdir:dir)
  abort "new overwrote an existing directory" unless status.exitstatus == 1 && File.read(deck) == "keep"
end
puts "PASS help and new without extraction"
