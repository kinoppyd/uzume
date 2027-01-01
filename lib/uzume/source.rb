# frozen_string_literal: true

# Each request covers a complete Markdown document as seen by Kramdown,
# or one YAML document. nil delegates that whole document to the reference
# parser. Development Ruby uses the Markdown pass and Psych directly.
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
    require "yaml"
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

  # Only consume complete spans. Delegate ambiguous delimiters and raw HTML
  # with attributes instead of trying to repair them like an HTML5 parser.
  def self.inline(text, depth = 0)
    return nil if depth > 3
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
      elsif rest.start_with?("<")
        span = rest.match(%r{\A<(kbd|b|i|sub|sup)>([^<>]+)</\1>})
        return nil unless span && plain(span[2]) && !span[2].match?(/[`*]/)
        token = span[0]
        output << token
      elsif rest.start_with?("[")
        link = rest.match(%r{\A\[([^\[\]]+)\]\(((?:https?://)?[A-Za-z0-9_./#?=-]+)\)})
        return nil unless link && !output.end_with?("!")
        token = link[0]
        label = inline(link[1], depth + 1)
        return nil unless label
        output << %(<a href="#{link[2]}">#{label}</a>)
      elsif rest.start_with?("*")
        strong = rest.start_with?("**")
        token = strong ? rest[/\A\*\*.+?\*\*/] : rest[/\A\*[^*]+\*/]
        return nil unless token
        return nil if rest[token.size] == "*"
        inner = inline(strong ? token[2..-3] : token[1..-2], depth + 1)
        return nil unless inner
        output << (strong ? "<strong>#{inner}</strong>" : "<em>#{inner}</em>")
      elsif rest.start_with?("\\|")
        token = "\\|"
        output << "|"
      else
        token = rest[/\A[^`*<\[\\]+/]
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

  def self.paragraph(lines, quote)
    parts = []
    lines.each_with_index do |line, index|
      if quote
        return nil unless line.start_with?("> ")
        line = line[2..]
      end
      # A continuation may start another block, including a setext heading.
      return nil if line.match?(/\A(?:[-+]|[0-9]+\. |\* |!\[)/)
      hard = index + 1 < lines.size && line.end_with?("  ", "\\")
      line = line.end_with?("\\") ? line[0...-1] : line[0...-2] if hard
      part = inline(line)
      return nil unless part
      parts << (hard ? "#{part}<br>" : part)
    end
    body = parts.join("\n")
    quote ? "\n  <p>#{body}</p>\n" : body
  end

  # Rectangular tables only. Mixed outer pipes and ragged rows require
  # Kramdown's column inference and padding rules.
  def self.table(lines)
    return nil if lines.size < 3
    framed = lines.first.start_with?("|")
    rows = []
    lines.each_with_index do |line, index|
      return nil if line.include?("\\\\") || line.match?(/[\x00-\x1f]/)
      # Kramdown treats additional separator rows as table boundaries.
      return nil if index != 1 && line.include?("-") && line.match?(/\A[ |:-]+\z/)
      return nil unless line.start_with?("|") == framed && line.end_with?("|") == framed
      return nil if line.end_with?("\\|")
      line = line[1..-2] if framed
      cells = line.split(/(?<!\\)\|/, -1).map(&:strip)
      return nil if cells.size < 2 || (!rows.empty? && cells.size != rows.first.size)
      rows << cells
    end
    styles = rows.delete_at(1).map do |rule|
      return nil unless rule.match?(/\A:?-{3,}:?\z/)
      align = if rule.start_with?(":")
                rule.end_with?(":") ? "center" : "left"
              elsif rule.end_with?(":")
                "right"
              end
      align ? %( style="text-align: #{align}") : ""
    end
    body = +"\n  <thead>\n"
    rows.each_with_index do |row, index|
      tag = index.zero? ? "th" : "td"
      body << "  </thead>\n  <tbody>\n" if index == 1
      body << "    <tr>\n"
      row.each_with_index do |cell, column|
        value = cell.empty? ? "&nbsp;" : inline(cell)
        return nil unless value
        body << "      <#{tag}#{styles[column]}>#{value}</#{tag}>\n"
      end
      body << "    </tr>\n"
    end
    body << "  </tbody>\n"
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
        first = i - 1
        i += 1 while i < lines.size && !lines[i].empty? && !lines[i].start_with?("{:")
        content = lines[first...i]
        if content.size >= 3 && line.include?("|") && content[1].include?("|") && content[1].match?(/\A[ |:-]+\z/)
          tag = "table"
          body = table(content)
        else
          tag = line.start_with?("> ") ? "blockquote" : "p"
          body = paragraph(content, tag == "blockquote")
        end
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
          elsif part.match?(/\A(transition|duration|easing|enter|exit|backward|slot|match|fit|min-size|irb|irb-lines)="[a-zA-Z0-9_-]+"\z/) ||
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
             when "blockquote" then "quote"
             when "table" then "table"
             when "p" then image ? "image" : "text"
             else "heading"
             end
      data = +""
      %w[transition duration easing enter exit backward match fit min-size irb irb-lines file filename caption title header start numbers highlight focus wrap decorate crop position width zoom copy].each do |key|
        data << %( data-#{key}="#{properties[key]}") if properties[key]
      end
      html = "<#{tag}#{data}>#{body}</#{tag}>".gsub("\u00a0", "&nbsp;")
      blocks << {"location"=>location, "type"=>type, "html"=>html, "attrs"=>properties,
                 "code"=>code, "language"=>language, "image"=>image}
    end
    blocks
  end
end
