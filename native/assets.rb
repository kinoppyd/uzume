# frozen_string_literal: true

require "open3"
require "erb"
require_relative "webrick"

# Use the CLI itself as the source of truth for help text. The required
# library allows Spinel to embed the starter deck at compile time.
module NativeAssets
  def self.prepare(work, root)
    NativeWEBrick.prepare(work)
    deck = File.join(root, "examples/demo/deck.md")
    help, status = Open3.capture2(File.join(root, "bin/uzume"), "help")
    abort "Cannot generate help" unless status.success?
    template = ERB.new(File.read(File.join(root, "runtime/index.html.erb")))
    File.write(File.join(work, "uzume_assets.rb"), <<~RUBY)
      module UzumeAssets
        def self.html(data)
          #{template.src}
        end
        HELP = #{help.dump}
        DECK = File.binread(#{deck.dump})
      end
    RUBY
    ["-I",work,"--embed-file=#{deck}"]
  end
end
