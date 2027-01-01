# frozen_string_literal: true

require "open3"
require "net/http"
require "timeout"
require "tmpdir"
require "json"

exe = File.expand_path(ARGV.fetch(0, "release/uzume"))

def serve(exe, dir, command, strict: true)
  env = {"PATH"=>"/no-host-tools", "TMPDIR"=>dir, "UZUME_REQUIRE_AOT"=>strict ? "1" : nil,
         "HOME"=>dir, "LANG"=>"en_US.UTF-8"}
  Open3.popen2(env, exe, command, "deck.md", "--port", "0", chdir: dir, unsetenv_others: true) do |_, out, child|
    line = Timeout.timeout(30) { out.gets }
    abort "Missing loopback URL: #{line}" unless line && line.match?(%r{\AUzume  http://127\.0\.0\.1:\d+/\s*\z})
    url = URI(line.split.last)
    get = lambda do |path, status = 200|
      response = Net::HTTP.get_response(url + path)
      abort "#{path}: #{response.code}" unless response.code.to_i == status
      abort "Cached #{path}" unless response["cache-control"] == "no-store"
      response.body.force_encoding("UTF-8")
    end
    yield get
  ensure
    if child.alive?
      Process.kill("TERM", child.pid)
      unless child.join(8)
        Process.kill("KILL", child.pid)
        abort "Server did not shut down"
      end
    end
    abort "Bad server exit: #{child.value}" unless child.value.success?
  end
  abort "Runtime leaked" unless Dir.glob("#{dir}/uzume.*").empty?
end

Dir.mktmpdir do |dir|
  deck = File.join(dir, "deck.md")
  File.write(deck, "# Fixed")
  serve(exe, dir, "present") do |get|
    original = get.call("/")
    File.write(deck, "# Other")
    abort unless original.include?("Fixed") && get.call("/") == original
    %w[/_preview /_live /deck.md /preview.js].each { |name| get.call(name, 404) }
  end
  puts "PASS immutable presentation and private endpoints"

  File.write(deck, "# Invalid\n+++ remove(missing)")
  serve(exe, dir, "preview") do |get|
    state = -> { JSON.parse(get.call("/_preview")) }
    abort unless state.call["error"]&.include?("2行") && get.call("/").include?("diagnostic")
    File.write(deck, "# Valid")
    initial = state.call
    abort unless initial["content"] && get.call("/").include?("Valid")
    File.write(deck, "# Edit!")
    abort unless initial["content"] != state.call["content"] && get.call("/").include?("Edit!")
    design = File.join(dir, "design.yml")
    old = state.call
    File.write(design, "tokens:\n  irb-radius: 18px\n")
    updated = state.call
    abort "Missed design.yml" unless old["css"] != updated["css"] && get.call("/theme.css").include?("--irb-radius:18px")
    abort "Token edits reloaded the document" unless old["content"] == updated["content"]
    File.delete(design)
    abort "Missed design.yml removal" unless state.call["css"] == old["css"]
    File.write(deck, "> Quoted\n> line")
    abort if state.call["error"] || !get.call("/").include?("<blockquote>")
    File.write(deck, "~~Markdown fallback~~")
    abort unless state.call["error"] && get.call("/").include?("Quoted")
    File.write(deck, "# Again")
    abort if state.call["error"]
  end
  puts "PASS initial error, same-size edit and recovery without CRuby"

  serve(exe, dir, "preview", strict: false) do |get|
    state = -> { JSON.parse(get.call("/_preview")) }
    File.write(deck, "~~First~~")
    first = state.call
    abort first.inspect unless get.call("/").include?("<del>First</del>")
    File.write(deck, "~~Next~~\n+++ remove(missing)")
    abort unless state.call["error"] && get.call("/").include?("First")
    File.write(deck, "> Back")
    abort unless !state.call["error"] && get.call("/").include?("<p>Back</p>")
  end
  puts "PASS on-demand CRuby during edit, same URL, last good frame and recovery"
end
