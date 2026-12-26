# Pool FFT bins into 32 bands. Leave more room for speech fundamentals.
JS.global.booted
limits = [1,2,3,4,5,6,7,8,9,10,12,14,16,18,21,24,28,33,39,46,54,63,74,86,100,116,134,154,176,200,226,256]
loop do
  input = JS.global.readInput.to_s
  if input.empty?
    sleep_ms 12
    next
  end
  bins = input.split(",")
  levels = []
  start = 0
  limits.each do |limit|
    high = 0
    while start < limit
      sample = bins[start].to_i
      high = sample if sample > high
      start += 1
    end
    levels << high
  end
  JS.global.reply("spectrum", levels.join(","), 0)
end
