# frozen_string_literal: true

require "fileutils"
require "json"
require "zlib"
require "stringio"

module Uzume
  # Build once for a site, or before packing the standalone executable.
  module SiteEditor
    ROOT = File.expand_path("../..", __dir__)
    SOURCES = %w[lib/uzume.rb lib/uzume/{core,components,parser,source,boundaries,planner,planning,layout,dom,build,html,design,motion,code_diff,comments,commands}.rb
                 themes/{default,ruby-terminal}/{design.yml,layouts/*.html,styles/*.css}
                 site/{intro,intro-terminal}/{design.yml,styles/*.css} examples/advanced/styles/*.css
                 runtime/index.html.erb site/editor/preview.rb].freeze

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
               "--bundle", "--format=esm", "--splitting", "--minify", "--legal-comments=external",
               "--outdir=#{out}", "--log-level=warning", exception: true)
      end
    end
  end
end
