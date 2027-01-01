# frozen_string_literal: true

# Strict subset of already canonical HTML. Anything needing the HTML5
# tokenizer, error recovery or implicit elements uses the HTML5 adapter.
module UzumeDOM
  def self.templates(texts)
    texts.map { |text| template(text) }
  end

  def self.attributes(text)
    attrs = {}
    until text.empty?
      pair = text[/\A [a-z][a-z0-9-]*="[A-Za-z0-9 ._*-]*"/]
      return nil unless pair
      key, value = pair[1..-2].split('="', 2)
      return nil if attrs.key?(key)
      attrs[key] = value
      text = text[pair.size..]
    end
    attrs
  end

  # Alternating literal HTML and slot names. Never substitute into block text.
  def self.template(text)
    stack = []
    slots = []
    parts = [+""]
    root = nil
    return nil if text.include?("\r")
    until text.empty?
      space = text[/\A[ \t\n]+/]
      if space
        parts.last << space
        text = text[space.size..]
        next
      end
      token = text[/\A<\/?[a-z][^<>]*>/]
      return nil unless token
      text = text[token.size..]
      if token.start_with?("</")
        return nil unless stack.pop == token[2..-2]
        parts.last << token
        next
      end
      tag = token[1..-2][/\A[a-z]+/]
      attrs = attributes(token[(tag.size + 1)..-2])
      return nil unless attrs
      if tag == "slot"
        return nil if stack.empty? || !text.start_with?("</slot>")
        slots << attrs
        parts << attrs["name"] << +""
        text = text[7..]
      else
        return nil unless %w[section article div aside header footer main].include?(tag)
        return nil if attrs["class"].to_s.split.include?("block") || stack.size >= 64
        if stack.empty?
          return nil if root
          root = attrs
        end
        stack << tag
        parts.last << token
      end
    end
    return nil unless root && stack.empty?
    {"root"=>root, "slots"=>slots, "parts"=>parts}
  end

  def self.assemble(request)
    templates = request["templates"]
    blocks = request["blocks"]
    request["frames"].map do |frame|
      parts = templates[frame["layout"]]
      html = +""
      images = []
      code = []
      parts.each_with_index do |part, i|
        if i.even?
          html << part
        else
          frame["slots"][part].each do |item|
            block = blocks[item[0]]
            code << block["code"] if block["code"]
            images << block["image"] if block["image"]
            html << %(<div class="block #{block["type"]}" data-key="#{block["id"]}" data-line="#{block["line"]}")
            html << ' inert="" aria-hidden="true" style="visibility:hidden"' if item[1]
            html << ">" << block["html"] << "</div>"
          end
        end
      end
      [html, images, code]
    end
  end
end
