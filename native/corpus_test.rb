# frozen_string_literal: true

require "tmpdir"
require_relative "../lib/uzume"
require_relative "corpus"

binary = File.expand_path(ARGV.fetch(0, "release/uzume"))
strict = {"UZUME_REQUIRE_AOT"=>"1", "PATH"=>"/no-host-tools"}

def run_cli(env, binary, *argv, expected: 0)
  out, err, status = Open3.capture3(env, binary, *argv)
  abort "#{argv.inspect} (#{status}): #{out} #{err}" unless status.exitstatus == expected
  [out, err]
end

Dir.chdir(Corpus::ROOT) do
  Corpus.groups.each do |group, paths|
    paths.each do |path|
      reference = Uzume::Build.new(path, target: "presentation")
      lint, errors = run_cli(strict, binary, "lint", path, "--json")
      abort "lint differs: #{path} #{errors}" unless errors.empty? && JSON.parse(lint) == JSON.parse(JSON.generate(reference.manifest))
      reference.render
      Dir.mktmpdir do |dir|
        _, errors = run_cli(strict, binary, "build", path, "--target", "presentation", "-o", dir)
        abort "build diagnostics: #{path} #{errors}" unless errors.empty?
        %w[index.html manifest.json].each do |name|
          abort "#{name} differs: #{path}" unless File.binread(File.join(dir, name)) == reference.files.fetch(name).b
        end
      end
    end
    puts "PASS #{group}: #{paths.size} strict lint and presentation builds, HTML and manifests"
  end

  Dir.mktmpdir do |dir|
    path = File.join(dir, "bad.md")
    ["> 引用\n\n説明\n次の行\n{: duration=\"wrong\"}", "|a|b|\n|---|---|\n|1|2|\n+++ remove(missing)"].each do |input|
      File.write(path, input)
      args = ["lint", path, "--json"]
      reference = run_cli({}, "bin/uzume", *args, expected: 1)
      actual = run_cli(strict, binary, *args, expected: 1)
      abort "Diagnostic differs: #{actual.inspect} vs #{reference.inspect}" unless actual == reference
    end
  end
  puts "PASS matching line numbers and error messages for invalid motion and step targets"
end
