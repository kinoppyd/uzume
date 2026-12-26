# frozen_string_literal: true

require "yaml"

# Each request covers a complete Markdown document as seen by Kramdown,
# or one YAML document. nil delegates that whole document to CRuby.
module UzumeSource
  def self.convert(requests)
    requests.map do |request|
      text = request[1]
      request[0] == "markdown" ? markdown(text) : mapping(text)
    end
  end

  def self.portable(value, depth)
    return false if depth > 80
    case value
    when Hash
      value.each do |key, child|
        return false unless key.is_a?(String) && portable(child, depth + 1)
      end
    when Array
      value.each { |child| return false unless portable(child, depth + 1) }
    when Integer
      return value.between?(-2147483647, 2147483647)
    when String, TrueClass, FalseClass, NilClass
      return true
    else
      return false
    end
    true
  end

  def self.mapping(text)
    # Explicit tags can produce binary strings that JSON cannot represent.
    return nil if text.match?(/(?:\A|[\s\[{},:])!/)
    value = YAML.safe_load(text)
    value.is_a?(Hash) && portable(value, 0) ? value : nil
  rescue Psych::Exception, RangeError
    nil
  end

  def self.escape_text(text)
    text.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
  end

  # Allow only plain text, line breaks, simple strong emphasis and single backtick spans.
  def self.inline(text)
    return nil if text.empty? || text.strip != text || text.match?(/\x00|\t|``|\*{3}/)
    output = +""
    rest = text
    until rest.empty?
      if rest.start_with?("`")
        token = rest[/\A`[^`]+`/]
        return nil unless token && token[1..-2].strip == token[1..-2]
        output << "<code>" << escape_text(token[1..-2]) << "</code>"
      elsif rest.start_with?("<br>", "<br/>", "<br />")
        token = rest[/\A<br ?\/?>/]
        output << "<br>"
      elsif rest.start_with?("**")
        token = rest[/\A\*\*[^*]+\*\*/]
        return nil unless token && !token.include?("`") && plain(token[2..-3]) && token[2..-3].strip == token[2..-3]
        output << "<strong>" << token[2..-3] << "</strong>"
      else
        token = rest[/\A[^`*<]+/]
        return nil unless token && plain(token)
        output << token
      end
      rest = rest[token.size..]
    end
    output
  end

  def self.plain(text)
    !text.match?(/[\x00-\x1f&<>\\_~\[\]{}|$"'@#:^=]|--|\.\.\.|\([cCrR]\)|\(tm\)|www\./)
  end

  def self.markdown(text)
    return nil if text.include?("\uFEFF") || text.include?("\r")
    lines = text.lines(chomp: true)
    blocks = []
    i = 0
    while i < lines.size
      line = lines[i]
      i += 1
      next if line.empty?
      location = i
      properties = {}
      image = nil
      code = nil
      language = nil
      if line.match?(/\A`{3}[a-zA-Z0-9_-]*\z/)
        tag = "pre"
        language = line[3..]
        code = +""
        while i < lines.size && lines[i] != "```"
          return nil if lines[i].match?(/\A\s*`{3}|\t|\x00/)
          code << lines[i] << "\n"
          i += 1
        end
        return nil if i == lines.size || code.empty?
        i += 1
        klass = language.empty? ? "" : %( class="language-#{language}")
        body = "<code#{klass}>#{escape_text(code)}</code>"
      elsif line.start_with?("- ")
        tag = "ul"
        body = +"\n"
        i -= 1
        while i < lines.size && lines[i].start_with?("- ")
          item = inline(lines[i][2..])
          return nil unless item && !item.match?(/\A(?:[-+]|[0-9]+\. )/)
          body << "  <li>#{item}</li>\n"
          i += 1
        end
        following = i
        following += 1 while following < lines.size && lines[following].empty?
        return nil if following < lines.size && lines[following].start_with?("- ")
      elsif line.match?(/\A[#]{1,6} /)
        prefix = line[/\A[#]+ /]
        tag = "h#{prefix.size - 1}"
        title = line[prefix.size..]
        suffix = title[/ \{#[a-zA-Z][a-zA-Z0-9_-]*\}\z/]
        if suffix
          properties["id"] = suffix[3..-2]
          title = title.delete_suffix(suffix)
        end
        body = inline(title)
      elsif line.start_with?("![")
        match = line.match(%r{\A!\[([^\[\]]*)\]\(([A-Za-z0-9_./:#?=-]+)\)\z})
        return nil unless match && plain(match[1]) && !match[1].match?(/[`*]/)
        image = match[2]
        tag = "p"
        body = %(<img src="#{image}" alt="#{match[1]}">)
      else
        return nil if line.match?(/\A(?:[-+]|[0-9]+\. )/)
        tag = "p"
        body = inline(line)
      end
      return nil unless body
      if i < lines.size && lines[i].start_with?("{:")
        spec = lines[i]
        return nil unless spec.match?(/\A\{: [^{}]+\}\z/)
        rest = spec[3..-2]
        until rest.empty?
          part = rest[%r{\A(?:#[a-zA-Z][a-zA-Z0-9_-]*|[a-z-]+="[^"<>\x00-\x1f&\\]+")}]
          return nil unless part
          rest = rest[part.size..]
          return nil unless rest.empty? || rest.start_with?(" ")
          rest = rest.lstrip
          if part.match?(/\A#[a-zA-Z][a-zA-Z0-9_-]*\z/)
            key = "id"
            value = part[1..]
          elsif part.match?(/\A(enter|exit|slot|match|fit|min-size|irb|irb-lines)="[a-zA-Z0-9_-]+"\z/) ||
                part.match?(/\A(file|filename|caption|title|header|start|numbers|highlight|focus|wrap|decorate|crop|position|width|zoom|copy)="/)
            key, value = part[0...-1].split('="', 2)
          else
            return nil
          end
          return nil if properties.key?(key)
          properties[key] = value
        end
        i += 1
      end
      return nil if i < lines.size && !lines[i].empty?
      type = case tag
             when "pre" then "code"
             when "ul" then "list"
             when "p" then image ? "image" : "text"
             else "heading"
             end
      data = +""
      %w[enter exit match fit min-size irb irb-lines file filename caption title header start numbers highlight focus wrap decorate crop position width zoom copy].each do |key|
        data << %( data-#{key}="#{properties[key]}") if properties[key]
      end
      html = "<#{tag}#{data}>#{body}</#{tag}>".gsub("\u00a0", "&nbsp;")
      blocks << {"location"=>location, "type"=>type, "html"=>html, "attrs"=>properties,
                 "code"=>code, "language"=>language, "image"=>image}
    end
    blocks
  end
end
