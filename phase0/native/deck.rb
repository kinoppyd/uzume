# Small subset only: one-line fences and cumulative step separators.
page = 1
step = 1
fenced = false
body = ""
File.read(ARGV[0]).split("\n").each do |raw|
  line = raw.chomp
  if !fenced && (line == "---" || line == "+++")
    puts "page=#{page} step=#{step}"
    print body
    if line == "---"
      page += 1
      step = 1
      body = ""
    else
      step += 1
    end
  else
    if line.start_with?("```")
      fenced = !fenced
    end
    body += line + "\n"
  end
end
puts "page=#{page} step=#{step}"
print body
