# frozen_string_literal: true

abort "Use the packaged CLI" unless /\Auzume\.[A-Za-z0-9]{6}\z/.match?(File.basename(__dir__))
stdlib = Dir[File.join(__dir__, "lib/ruby/*")].fetch(0)
arch = File.dirname(Dir[File.join(stdlib, "*/rbconfig.rb")].fetch(0))
$LOAD_PATH.replace([stdlib, arch])
require "rbconfig"
# Only executed from the private, per-process extraction directory.
abort "Run the packaged uzume executable" unless File.file?(File.join(__dir__, "bin/ruby")) &&
                                              File.identical?(RbConfig.ruby, File.join(__dir__, "bin/ruby"))
require "fileutils"
worker = ARGV.first == "--preview-worker"
ARGV.shift if worker
at_exit { FileUtils.remove_entry_secure(__dir__) } unless worker
ENV.delete("RUBYLIB")
ENV["PATH"] = "#{__dir__}/bin:/usr/bin:/bin"
ENV["SSL_CERT_FILE"] ||= "/etc/ssl/cert.pem"
$LOAD_PATH.unshift(File.join(__dir__, "gems"))
ENV["GEM_PATH"] = ENV["GEM_HOME"] = File.join(__dir__, "empty-gems")
ENV.delete("BUNDLER_SETUP")
ENV.delete("RUBYGEMS_GEMDEPS")
require "rubygems"
require_relative "bridge"
Uzume::Native.executable = ARGV.shift.freeze

if worker
  require_relative "lib/uzume"
  begin
    build = Uzume::Build.new(ARGV.fetch(0)).render(preview: true)
    build.write(ARGV.fetch(1))
    puts JSON.generate(inputs: build.inputs, files: build.files.keys)
  rescue Uzume::Error, SystemCallError => e
    puts JSON.generate(line: e.is_a?(Uzume::Error) ? e.line : 1, error: e.message)
  end
else
  load File.join(__dir__, "bin/uzume")
end
