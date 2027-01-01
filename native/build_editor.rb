# frozen_string_literal: true

# Run after building Spinel and its wasm-rt target. The resulting module
# never contains a deck, a local file tree or the CRuby compatibility VM.
require "erb"
require "tmpdir"
require_relative "../lib/uzume/site_editor"

Dir.chdir(Uzume::SiteEditor::ROOT) do
  spinel = File.realpath(ENV.fetch("SPINEL", "phase0/tmp/spinel/bin/spinel"))
  root = File.expand_path("../..", spinel)
  sdk = ENV["WASI_SDK"] || ENV["WASI_SDK_PATH"] || "/opt/wasi-sdk"
  prism = "#{root}/vendor/prism"
  target = Uzume::SiteEditor::WASM
  dest = File.dirname(target)
  FileUtils.mkdir_p(dest)
  Dir.mktmpdir("editor-", dest) do |work|
    template = ERB.new(File.read("runtime/index.html.erb"))
    File.write("#{work}/uzume_assets.rb", "module UzumeAssets\n def self.html(data)\n#{template.src}\n end\nend\n")
    system("#{sdk}/bin/clang", "-Oz", "-DPRISM_EXCLUDE_SERIALIZATION", "-DPRISM_EXCLUDE_JSON",
           "-DPRISM_EXCLUDE_PRETTYPRINT", "-I#{prism}/include", "-I#{prism}/src", "-Wl,-r", "-nostdlib",
           *Dir["#{prism}/src/{,util/}*.c"].sort, "native/prism.c", "-o", "#{work}/prism.o", exception: true)
    system(spinel, "--target=wasm32-wasi", "native/editor.rb", "-I", work, "--link", "#{work}/prism.o",
           "--strict-require", "-o", "#{work}/compiler.wasm", exception: true)
    FileUtils.cp("#{root}/LICENSE", "#{dest}/Spinel-LICENSE")
    FileUtils.cp("#{prism}/LICENSE.md", "#{dest}/Prism-LICENSE")
    FileUtils.mv("#{work}/compiler.wasm", target)
    File.write("#{target}.sha256", Uzume::SiteEditor.signature)
  end
  puts "#{target} (#{File.size(target)} bytes)"
end
