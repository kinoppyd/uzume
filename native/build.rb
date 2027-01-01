# frozen_string_literal: true

require "bundler/setup"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "tmpdir"
require_relative "signing"
require_relative "assets"
require_relative "../lib/uzume/site_editor"
require_relative "../lib/uzume/build"

# Build-time only. Never modify the installed Ruby, gems or Homebrew files.
class Distribution
  include FileUtils
  ROOT = File.expand_path("..", __dir__)
  SPINEL = File.expand_path(ENV.fetch("SPINEL", "phase0/tmp/spinel/bin/spinel"))
  SPINEL_ROOT = File.expand_path("../..", File.realpath(SPINEL))
  CONFIG = RbConfig::CONFIG

  def initialize(work)
    @signing = Signing.new
    @work = work
    @root = File.join(work, "payload")
    @lib = File.join(@root, "lib")
    @exe = File.join(@root, "bin")
    mkdir_p([@lib, @exe, "#{@root}/licenses", "#{@root}/gems"])
  end

  def run(*args)
    system(*args, exception: true)
  end

  def copy(source, dest)
    mkdir_p(File.dirname(dest))
    cp_r(source, dest)
  end

  def stage
    %w[lib/uzume lib/uzume.rb bin/uzume runtime themes/default themes/ruby-terminal tools
       site README.md live/README.md examples/demo examples/advanced examples/design
       examples/layouts examples/live examples/motion examples/comments/reviewed.json].each do |name|
      copy(name, "#{@root}/#{name}")
    end
    Uzume::SiteEditor.pack("#{@root}/site/packed-editor")
    run("node", "tools/site-ogp.mjs", "#{@root}/site/ogp.png")
    copy("native/bridge.rb", "#{@root}/bridge.rb")
    copy("native/boot.rb", "#{@root}/boot.rb")
    copy(RbConfig.ruby, "#{@exe}/ruby")
    version = CONFIG.fetch("ruby_version")
    copy(CONFIG.fetch("rubylibdir"), "#{@lib}/ruby/#{version}")
    %w[webrick rexml kramdown kramdown-parser-gfm].each do |name|
      gem = Gem.loaded_specs.fetch(name)
      cp_r("#{gem.full_gem_path}/lib/.", "#{@root}/gems")
      Dir["#{gem.extension_dir}/**/*.bundle"].each do |path|
        copy(path, "#{@root}/gems/#{path.delete_prefix(gem.extension_dir + '/')}")
      end
      Dir["#{gem.full_gem_path}/{LICENSE*,COPYING*,BSDL*,LEGAL*}"].each do |path|
        copy(path, "#{@root}/licenses/#{name}/#{File.basename(path)}")
      end
    end
    node = File.realpath(IO.popen(%w[node -p process.execPath], &:read).strip)
    copy(node, "#{@exe}/node")
    copy(File.expand_path("../../LICENSE", node), "#{@root}/licenses/Node-LICENSE")
    copy(File.expand_path("../../LICENSE", File.realpath(SPINEL)), "#{@root}/licenses/Spinel-LICENSE")
    copy("#{SPINEL_ROOT}/vendor/prism/LICENSE.md", "#{@root}/licenses/Prism-LICENSE.md")
    Bundler.with_unbundled_env do
      %w[COPYING LEGAL].each do |name|
        notice, status = Open3.capture2(File.join(CONFIG["bindir"], "ri"), "-T", "ruby:#{name}")
        abort "Ruby #{name} not found in ri" unless status.success?
        File.write("#{@root}/licenses/Ruby-#{name}", notice.gsub(/.\x08/, ""))
      end
    end
    JSON.parse(File.read("package-lock.json")).fetch("packages").each do |name, pkg|
      next if name.empty? || pkg["dev"] || name.count("/") > (name.start_with?("node_modules/@") ? 2 : 1)
      abort "Missing #{name}, run npm ci" unless File.directory?(name)
      copy(name, "#{@root}/#{name}")
    end
    # Keep only Prism's Ruby files for the editor in the standalone CLI.
    parser_gems = "#{@root}/node_modules/uzume-prism-vm/dist/irb-gems.json"
    bindings = Uzume::Build.prism_files(File.dirname(parser_gems))
    File.write(parser_gems, JSON.generate(bindings))
    # The JavaScript adapter loads the WASM grammar, never a native addon.
    rm_rf("#{@root}/node_modules/tree-sitter-javascript/prebuilds")
    Dir["#{@root}/**/*"].each do |path|
      next unless File.symlink?(path)
      abort "External symlink: #{path}" unless File.realpath(path).start_with?(@root + "/")
    end
    Dir["#{@root}/**/*.dSYM"].each { |dir| rm_rf(dir) }
    relocate
    stdlib = "#{@lib}/ruby/#{version}"
    env = {"BUNDLER_SETUP"=>nil, "RUBYOPT"=>nil, "BUNDLE_GEMFILE"=>nil, "RUBYLIB"=>"#{stdlib}:#{stdlib}/#{CONFIG['arch']}", "GEM_PATH"=>"", "GEM_HOME"=>"#{@root}/empty"}
    run(env,"#{@exe}/ruby","--disable=gems,rubyopt","-I#{@root}/gems","-rrubygems","-e", <<~'RUBY',@root)
      root = ARGV.fetch(0)
      require "#{root}/lib/uzume"
      require "#{root}/lib/uzume/preview"
      require "#{root}/lib/uzume/live"
      Uzume::Build.new("#{root}/examples/demo/deck.md")
      external = $LOADED_FEATURES.select { |f| f.start_with?("/") && !f.start_with?(root + "/") }
      abort "Host libraries loaded: #{external.join(', ')}" unless external.empty?
    RUBY
  end

  def relocate
    queue = ["#{@exe}/ruby", "#{@exe}/node", *Dir["#{@root}/**/*.{bundle,node}"]]
    until queue.empty?
      file = queue.shift
      paths = IO.popen(["otool","-L",file], &:read).lines.drop(1).map { |s| s.strip.split(" (compatibility").first }
      flags = []
      if file.end_with?(".dylib")
        paths.shift
        flags += ["-id", "@loader_path/#{File.basename(file)}"]
      end
      paths.uniq.each do |path|
        next if path.start_with?("/usr/lib/", "/System/Library/")
        abort "Unknown dependency: #{path}" unless path.start_with?("/") && File.file?(path)
        dest = "#{@lib}/#{File.basename(path)}"
        unless File.exist?(dest)
          copy(path, dest)
          queue << dest
          Dir["#{File.dirname(path)}/../{LICENSE*,COPYING*,License*}"].each do |license|
            copy(license, "#{@root}/licenses/#{File.basename(path)}/#{File.basename(license)}")
          end
        end
        relative = Pathname(dest).relative_path_from(Pathname(File.dirname(file)))
        flags += ["-change", path, "@loader_path/#{relative}"]
      end
      chmod(0o755,file)
      unless flags.empty?
        out, status = Open3.capture2e("install_name_tool", *flags, file)
        abort out unless status.success?
      end
      @signing.sign(file, node: file == "#{@exe}/node", ruby: file == "#{@exe}/ruby")
    end
  end

  def package(output)
    # Production calls the compiled passes. Do not ship interpreted copies.
    %w[boundaries planner source qr dom].each { |pass| rm(File.join(@lib, "uzume", "#{pass}.rb")) }
    rm(File.join(@root, "runtime/index.html.erb"))
    # Keep the original relative paths for the relocated executables. The
    # compatibility archive overlays the same private tree only on demand.
    compat = "#{@work}/compat"
    paths = %w[bin/ruby bin/uzume boot.rb bridge.rb examples gems lib/ruby lib/uzume lib/uzume.rb site README.md live]
    paths.concat(Dir.glob("lib/libruby*.dylib", base: @root))
    paths.each do |path|
      mkdir_p(File.dirname("#{compat}/#{path}"))
      mv("#{@root}/#{path}", "#{compat}/#{path}")
    end
    {"payload"=>@root, "compat"=>compat}.each do |name, dir|
      run({"COPYFILE_DISABLE"=>"1"}, "/usr/bin/tar", "-czf", "#{@work}/#{name}.tgz", "-C", dir, ".")
    end
    Dir.chdir(@work) do
      File.write("payload.s", <<~ASM)
        .section __TEXT,__const
        .globl _uzume_start, _uzume_end
        _uzume_start:
        .incbin "payload.tgz"
        _uzume_end:
        .globl _compat_start, _compat_end
        _compat_start:
        .incbin "compat.tgz"
        _compat_end:
      ASM
      run("cc","-c","payload.s","-o","payload.o")
      run("cc","-Wall","-O2", %Q(-DRUBY_STDLIB="lib/ruby/#{CONFIG.fetch('ruby_version')}"),
          %Q(-DRUBY_ARCH="#{CONFIG.fetch('arch')}"),"-c","#{ROOT}/native/launcher.c","-o","launcher.o")
      run("cc", "-O2", "-I#{SPINEL_ROOT}/vendor/prism/include", "-c", "#{ROOT}/native/prism.c", "-o", "prism.o")
      run(SPINEL,"#{ROOT}/native/main.rb",*NativeAssets.prepare(@work,ROOT),"--strict-require",
          "--link","launcher.o","--link","payload.o","--link","prism.o","--link","#{SPINEL_ROOT}/build/libprism.a","-o","uzume")
      @signing.sign(File.expand_path("uzume"))
      mkdir_p(File.dirname(output))
      mv("uzume",output)
    end
  end
end

abort "Requires macOS arm64" unless RUBY_PLATFORM.start_with?("arm64-darwin")
abort "Run phase0/bootstrap.sh from phase0/ or set SPINEL" unless File.executable?(Distribution::SPINEL)
output = File.expand_path(ARGV.fetch(0, "release/uzume"))
Dir.chdir(Distribution::ROOT) do
  FileUtils.mkdir_p("tmp")
  Dir.mktmpdir("package-",File.expand_path("tmp")) do |dir|
    build = Distribution.new(dir)
    build.stage
    build.package(output)
  end
end
puts "#{output} (#{File.size(output)} bytes)"
