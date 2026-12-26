class Render
  def value
    binding.class
  end
end
puts Render.new.value
