# The editor never passes arbitrary receiver expressions to eval. Reflection
# accepts only literal prototypes, a known constant or a session variable.
module ConsoleTools
  def self.complete(session, receiver, prefix)
    object = case receiver
    when "" then session.receiver
    when ":string" then ""
    when ":array" then []
    when ":hash" then {}
    when ":integer" then 1
    when ":float" then 1.0
    when "String" then String
    when "Array" then Array
    when "Integer" then Integer
    when "Hash" then Hash
    when "Math" then Math
    when "JS" then JS
    when "Symbol" then Symbol
    when "Object" then Object
    when "Float" then Float
    when "Time" then Time
    when "Range" then Range
    else
      return [] unless session.local_variables.include?(receiver.to_sym)
      session.local_variable_get(receiver.to_sym)
    end
    owner = object.is_a?(Module) ? "#{object}." : "#{object.class}#"
    names = object.methods
    names += object.private_methods if receiver.empty?
    rows = []
    names.map(&:to_s).uniq.sort.each do |name|
      next unless name.start_with?(prefix) && name != prefix && name[0].match?(/[A-Za-z_]/)
      signature = nil
      begin
        fn = object.method(name)
        if fn.source_location || fn.arity >= 0
          args = fn.parameters.map do |param|
            marker = {opt: "?", rest: "*", block: "&", keyrest: "**"}[param[0]]
            "#{marker}#{param[1] || 'arg'}"
          end
          signature = "(" + args.join(", ") + ")"
        end
      rescue Exception
        # Some native methods have no parameter information.
      end
      rows << [name, owner + name, signature]
    end
    if receiver.empty?
      %w[Array Class Float Hash Integer JS Math Module Object Range String Symbol Time begin break case class def do else elsif end ensure false for if module next nil raise rescue return self super then true unless until when while yield].each do |name|
        rows << [name, name, nil] if name.start_with?(prefix) && name != prefix
      end
      session.local_variables.each do |id|
        name = id.to_s
        rows.unshift([name, name, nil]) if name.start_with?(prefix) && name != prefix
      end
    end
    rows
  end

  def self.width(text)
    n = 0
    text.each_char { |ch| n += ch.ord >= 0x2e80 ? 2 : 1 }
    n
  end

  def self.pretty(value, limit, depth = 0)
    text = value.inspect
    return text unless value.is_a?(Array) || value.is_a?(Hash)
    return text if depth >= 8 || width(text) <= limit || value.empty?
    pad = "  " * (depth + 1)
    rows = []
    if value.is_a?(Array)
      line_width = 0
      value.each do |item|
        part = pretty(item, limit - 2, depth + 1)
        size = width(part)
        if line_width > 0 && line_width + size + 4 < limit && !part.include?("\n")
          rows[-1] += ", " + part
          line_width += size + 2
        else
          rows << part
          line_width = part.include?("\n") ? 0 : size
        end
      end
      left, right = "[", "]"
    else
      value.each do |key, item|
        label = key.inspect + " => "
        rows << label + pretty(item, limit - width(label) - 2, depth + 1)
      end
      left, right = "{", "}"
    end
    left + "\n" + pad + rows.join(",\n" + pad) + "\n" + "  " * depth + right
  end
end

@session = binding
JS.global.booted
loop do
  query = JS.global.nextQuery.to_s
  unless query.empty?
    begin
      receiver, prefix = JSON.parse(query)
      rows = ConsoleTools.complete(@session, receiver, prefix)
      JS.global.candidates(JSON.generate(rows))
    rescue Exception => e
      JS.global.candidates("[]", e.message)
    end
  end
  source = JS.global.readInput.to_s
  if source.empty?
    sleep_ms 12
    next
  end
  begin
    value = @session.eval(source)
    begin
      printed = ConsoleTools.pretty(value, JS.global[:columns].to_i)
    rescue Exception => e
      JS.global.unavailable("整形")
      printed = value.inspect
    end
    JS.global[:consoleOutput] = printed
    JS.global.reply("result", "", JSON.generate(@session.local_variables))
  rescue Exception => e
    trace = (e.backtrace || []).join("\n")
    JS.global[:consoleOutput] = "#{e.class}: #{e.message}\n#{trace}"
    JS.global.reply("exception", "", JSON.generate(@session.local_variables))
  end
end
