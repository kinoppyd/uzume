# frozen_string_literal: true

module Uzume
  module Native
    ffi_func :uzume_nodes, [:str, :size_t], :str

    def self.nodes(source)
      JSON.parse(Native.uzume_nodes(source, source.bytesize))
    end
  end
end
