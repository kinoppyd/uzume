# frozen_string_literal: true

require "fileutils"
require "json"
require "zlib"
require "stringio"
require "yaml"
require "digest"

module Uzume
  # Build once for a site, or before packing the standalone executable.
  module SiteEditor
    ROOT = File.expand_path("../..", __dir__)
    SOURCES = %w[lib/uzume.rb lib/uzume/{core,components,parser,source,boundaries,planner,planning,layout,dom,build,html,design,motion,code_diff,comments,commands}.rb
                 runtime/index.html.erb site/editor/{preview,compiler}.rb].freeze
    WASM = File.join(ROOT, "tmp/editor/compiler.wasm")

    def self.signature
      paths = Dir["lib/uzume/*.rb", "native/{editor,passes,prism,build_editor}.{rb,c}", "site/editor/compiler.rb"]
      Digest::SHA256.hexdigest((paths.sort + ["runtime/index.html.erb"]).map { |path| File.binread(path) }.join)
    end

    def self.resources
      %w[themes/default themes/ruby-terminal site/intro site/intro-terminal examples/advanced].to_h do |dir|
        design = "#{dir}/design.yml"
        [dir, {"design"=>File.file?(design) ? YAML.safe_load_file(design) : {},
               "css"=>Dir["#{dir}/styles/*.css"].sort.map { |path| File.read(path) },
               "layouts"=>Dir["#{dir}/layouts/*.html"].sort.map { |path| [path, File.read(path)] }}]
      end
    end

    def self.gzip(data)
      buffer = StringIO.new("".b)
      Zlib::GzipWriter.wrap(buffer) do |writer|
        writer.mtime = 0
        writer.write(data)
      end
      buffer.string
    end

    def self.pack(out)
      FileUtils.mkdir_p(out)
      Dir.chdir(ROOT) do
        enabled = File.file?(WASM) && File.file?("#{WASM}.sha256") &&
                  File.read("#{WASM}.sha256").strip == signature
        abort "Run bundle exec ruby native/build_editor.rb" if ENV["UZUME_REQUIRE_EDITOR_WASM"] && !enabled
        if enabled
          File.binwrite("#{out}/compiler.gz", gzip(File.binread(WASM)))
          %w[Spinel Prism].each { |name| FileUtils.cp("#{File.dirname(WASM)}/#{name}-LICENSE", out) }
        end
        File.binwrite("#{out}/resources.gz", gzip(JSON.generate(resources)))
        files = SOURCES.flat_map { |pattern| Dir[pattern] }.to_h { |path| [path, File.read(path)] }
        %w[kramdown kramdown-parser-gfm rexml].each do |name|
          root = Gem.loaded_specs.fetch(name).full_gem_path
          Dir.glob("lib/**/*.rb", base: root).each { |path| files[path] = File.read(File.join(root, path)) }
          Dir["#{root}/{COPYING*,LICENSE*,BSDL*,LEGAL*}"].each do |notice|
            FileUtils.cp(notice, File.join(out, "#{name}-#{File.basename(notice, ".txt")}.txt"))
          end
        end
        %w[parse5 entities @ruby/wasm-wasi @bjorn3/browser_wasi_shim web-tree-sitter tree-sitter-javascript
           shiki @shikijs/core @shikijs/langs @shikijs/themes @shikijs/engine-oniguruma @shikijs/vscode-textmate].each do |pkg|
          Dir["node_modules/#{pkg}/LICENSE*"].each do |path|
            FileUtils.cp(path, File.join(out, "#{pkg.tr('/', '-')}-#{File.basename(path)}"))
          end
        end
        File.binwrite(File.join(out, "sources.gz"), gzip(JSON.generate(files)))
        ruby = "node_modules/@ruby/4.0-wasm-wasi/dist"
        %w[LICENSE NOTICE].each { |name| FileUtils.cp("#{ruby}/#{name}", File.join(out, "ruby-#{name}.txt")) }
        File.binwrite(File.join(out, "ruby.gz"), gzip(File.binread("#{ruby}/ruby+stdlib.wasm")))
        %w[web-tree-sitter/tree-sitter.js web-tree-sitter/tree-sitter.wasm
           tree-sitter-javascript/tree-sitter-javascript.wasm].each { |name| FileUtils.cp("node_modules/#{name}", out) }
        system("node_modules/.bin/esbuild", "site/editor/worker.mjs",
               "--bundle", "--format=esm", "--splitting", "--minify", "--legal-comments=external", "--define:SPINEL_EDITOR=#{enabled}",
               "--outdir=#{out}", "--log-level=warning", exception: true)
      end
    end
  end
end
