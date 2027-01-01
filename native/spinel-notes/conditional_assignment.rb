module Native
end

def pair
  left, right = if defined?(Native)
                  Native.missing
                else
                  [1, 2]
                end
  p [left, right]
end

pair
