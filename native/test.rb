# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"
require "json"
require "timeout"
require "net/http"
require_relative "../lib/uzume/boundaries"

binary = File.expand_path(ARGV.fetch(0, "release/uzume"))
original = File.expand_path("../bin/uzume", __dir__)
examples = File.expand_path("../examples", __dir__)

Dir.mktmpdir("uzume-native-") do |root|
  exe = File.join(root, "単体 CLI")
  FileUtils.copy_file(binary, exe)
  File.chmod(0o755,exe)
  tmp = File.join(root,"temporary")
  Dir.mkdir(tmp)
  env = {"HOME"=>root, "TMPDIR"=>tmp, "PATH"=>"/no-host-tools", "LANG"=>"en_US.UTF-8"}
  env["UZUME_REQUIRE_AOT"] = "1"
  options = {chdir: root, unsetenv_others: true}
  cli = lambda do |*args|
    out, err, status = Open3.capture3(env, exe, *args, **options)
    abort "#{args}: #{out} #{err}" unless status.success?
    out
  end

  lines = ["", "~~~ruby", "---", "++++", "~~~", "````", "```", "+++", "````",
           "::: irb", "---", ":::", "::: timeline", "0ms t fade 1ms", ":::", "+++ reset", "日本語"]
  random = Random.new(1)
  input = Array.new(20_000) { lines.sample(random: random) }
  tags, err, status = Open3.capture3(env, exe, "--internal-boundaries",
                                    **options, stdin_data: input.join("\r\n"))
  abort "Spinel mismatch: #{err}" unless status.success? && tags == UzumeBoundaries.scan(input)
  puts "PASS Spinel scanner (20,000 lines, CRLF)"

  cli.call("new","手元の 資料")
  cli.call("assign-ids","手元の 資料/deck.md")
  abort unless JSON.parse(cli.call("lint","手元の 資料/deck.md","--json"))["pages"] == 3
  abort unless cli.call("layouts","手元の 資料/deck.md").include?("start/cover")
  puts "PASS new / assign-ids / lint / layouts without CRuby"

  FileUtils.cp_r("#{examples}/advanced","#{root}/talk")
  system(original, "build","#{root}/talk/deck.md","-o","#{root}/reference",exception:true)
  cli.call("build","talk/deck.md","-o","generated")
  system("diff","-qr","#{root}/reference","#{root}/generated",exception:true)
  %w[demo live motion].each do |name|
    deck = "#{examples}/#{name}/deck.md"
    system(original, "build", deck, "-o", "#{root}/ref-#{name}", exception: true)
    cli.call("build", deck, "--output", name)
    system("diff", "-qr", "#{root}/ref-#{name}", "#{root}/#{name}", exception: true)
  end
  puts "PASS identical output for the four AOT examples without CRuby, including WASM, fonts, HTML and AST"

  # A custom template needs HTML5 parsing, but not the compatibility CLI.
  Dir.mkdir("#{root}/custom")
  Dir.mkdir("#{root}/custom/layouts")
  File.write("#{root}/custom/layouts/local.html", <<~HTML)
    <section data-priority='42'><!-- static --><header>タイトル &amp; HTML</header>
    <main><slot name='body' accepts='*' arity='0..*'></slot></main></section>
  HTML
  File.write("#{root}/custom/deck.md", "--- {layout=local}\n# A\n+++\nB")
  cli.call("build", "custom/deck.md", "-o", "custom-out")
  html = File.read("#{root}/custom-out/index.html")
  abort "Custom template lost content" unless html.include?("<!-- static -->") &&
    html.include?("<header>タイトル &amp; HTML</header>") && html.include?("<p>B</p>") && !html.include?("<slot")
  puts "PASS custom HTML5 template without CRuby"

  File.write("#{root}/bad.md","# A\n+++ remove(missing)\n")
  out, _, status = Open3.capture3(env,exe,"lint","bad.md","--json",**options)
  abort unless status.exitstatus==1 && JSON.parse(out)["line"]==2
  puts "PASS line-numbered error"

  unless ENV["NO_BROWSER"]
    File.write("#{root}/comments.json", JSON.generate([
      {slide_id: "cover", step_id: "title", offset_ms: 42, message: "再演"}
    ]))
    cli.call("build","talk/deck.md","--target","web","--base-url","https://example.org/u/",
             "--comments","comments.json","-o","web")
    abort unless File.read("#{root}/web/comments.json").include?("再演")
    abort unless File.binread("#{root}/web/ogp.png",4)=="\x89PNG".b
    cli.call("export","pdf","talk/deck.md")
    abort unless File.binread("#{root}/dist/deck.pdf",4)=="%PDF"
    puts "PASS web / OGP / PDF"
    %w[present preview].each do |command|
      Open3.popen2(env,exe,command,"talk/deck.md","--port","0",**options) do |_,stdout,wait|
        url = URI(Timeout.timeout(20) { stdout.gets.to_s[%r{http://\S+}] })
        abort unless Net::HTTP.get(url).force_encoding("UTF-8").include?("小さな変換をつなぐ")
        puts "PASS #{command} HTTP"
      ensure
        Process.kill("TERM",wait.pid) if wait.alive?
        wait.join
      end
    end
  end
  File.write("#{root}/quote.md", "# 引用\n\n> [link](https://example.org/)\n")
  cli.call("build", "quote.md", "-o", "quote")
  abort "Missing quote" unless File.read("#{root}/quote/index.html").include?('<a href="https://example.org/">link</a>')
  # Force a real fallback after the assets have been extracted. The original
  # source and options must survive the transfer to the compatibility CLI.
  File.write("#{root}/rich.md", "# 互換性\n\n~~old~~\n")
  args = [exe, "build", "rich.md", "--output", "互換用"]
  _, err, status = Open3.capture3(env.merge("UZUME_REQUIRE_AOT"=>"1"), *args, **options)
  abort "Expected compatibility guard" unless status.exitstatus == 78 && err.include?("UZUME_REQUIRE_AOT")
  abort "Partial output before fallback" if File.exist?("#{root}/互換用")
  env.delete("UZUME_REQUIRE_AOT")
  cli.call(*args.drop(1))
  abort "Missing fallback output" unless File.read("#{root}/互換用/index.html").include?("<del>old</del>")
  puts "PASS explicit AOT guard and transparent GFM fallback"

  abort "Extraction directory leaked" unless Dir.glob("#{tmp}/uzume.??????").empty?
  puts "PASS runtime cleanup"
end
