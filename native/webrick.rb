# frozen_string_literal: true

require "fileutils"

# Build a local copy for Spinel. Uzume only mounts a proc serving in-memory
# files. The gem shipped in the compatibility archive is left intact.
module NativeWEBrick
  def self.prepare(work)
    source = Gem::Specification.find_by_name("webrick").full_gem_path
    path = File.join(work, "webrick")
    FileUtils.mkdir_p(path)
    FileUtils.cp_r(File.join(source, "lib/webrick/."), path)
    File.write(File.join(path, "httpservlet.rb"), <<~RUBY)
      require_relative 'httpservlet/abstract'
      require_relative 'httpservlet/prochandler'
    RUBY
    utils = File.join(path, "utils.rb")
    text = File.read(utils)
    # Process.initgroups is unavailable and this server never changes uid.
    abort "Review WEBrick::Utils.su for Spinel" unless text.sub!(/^    def su\(user\).*?^    module_function :su$/m, "")
    File.write(utils, text)
    # The two call sites in HTTPRequest use only gets(LF, limit) and read(n).
    # Specialize dispatch to avoid generating wrappers for unrelated methods.
    request = File.join(path, "httprequest.rb")
    text = File.read(request)
    abort "Review WEBrick request IO" unless text.sub!("return io.__send__(method, *arg)", <<~'CODE')
      case method
      when :gets then return io.gets(arg[0], arg[1])
      when :read then return io.read(arg[0])
      else raise ArgumentError, "unexpected request IO"
      end
    CODE
    File.write(request, text)
    server = File.join(path, "httpserver.rb")
    text = File.read(server)
    abort "Review WEBrick document root" unless text.sub!(/^      if @config\[:DocumentRoot\].*?^      end$/m,
      '      raise ArgumentError, "DocumentRoot unavailable" if @config[:DocumentRoot]')
    File.write(server, text)
  end
end
