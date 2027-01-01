module LibC
  ffi_func :strlen, [:str], :size_t

  def self.length(text)
    strlen(text)
  end
end

puts LibC.strlen("ruby")
puts LibC.length("ruby")
