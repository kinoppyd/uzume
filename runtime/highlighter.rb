# Frozen source in, UTF-8 byte ranges out. Also loaded by the CRuby reference
# tests. Neither analyzing nor completing input should run the user's code.
module UzumeHighlight
  OPEN = %w[KEYWORD_DEF KEYWORD_CLASS KEYWORD_MODULE KEYWORD_IF KEYWORD_UNLESS KEYWORD_WHILE KEYWORD_UNTIL KEYWORD_CASE KEYWORD_FOR KEYWORD_BEGIN KEYWORD_DO BRACE_LEFT BRACKET_LEFT BRACKET_LEFT_ARRAY PARENTHESIS_LEFT PARENTHESIS_LEFT_PARENTHESES]
  CLOSE = %w[KEYWORD_END BRACE_RIGHT BRACKET_RIGHT PARENTHESIS_RIGHT]
  BRANCH = %w[KEYWORD_ELSE KEYWORD_ELSIF KEYWORD_WHEN KEYWORD_IN KEYWORD_RESCUE KEYWORD_ENSURE]
  def self.category(type)
    case type
    when "COMMENT", "EMBDOC_LINE", "EMBDOC_BEGIN", "EMBDOC_END" then "comment"
    when "KEYWORD_TRUE", "KEYWORD_FALSE", "KEYWORD_SELF", "KEYWORD_NIL", "CONSTANT", "LABEL", "LABEL_END" then "literal"
    else
      return "keyword" if type.start_with?("KEYWORD_")
      return "literal" if type.start_with?("FLOAT", "INTEGER") || type.end_with?("_VARIABLE")
      return "string" if type.start_with?("STRING_", "REGEXP_", "HEREDOC_", "EMBEXPR_", "SYMBOL_", "PERCENT_")
    end
  end

  def self.analyze(source, locals)
    result = Prism.parse_lex(source, scopes: [locals.map(&:to_sym)])
    root, tokens = result.value
    ranges = []
    add = lambda do |loc, kind, priority|
      if loc && kind && loc.end_offset > loc.start_offset
        ranges << [loc.start_offset, priority, loc.end_offset, kind]
      end
    end
    depth = 0
    lines = {}
    stack = [root]
    until stack.empty?
      n = stack.pop
      case n
      when Prism::DefNode
        add.call(n.name_loc, "call", 1)
      when Prism::CallNode
        m = n.message_loc
        if m && (n.call_operator_loc || (m.slice[0] && m.slice[0].downcase == m.slice[0] && !%w[+ - / * % ** > < <= >= == != === & | ^ << >> ! ~ [] []= =~ !~ <=>].include?(m.slice)))
          add.call(m, "call", 1)
        end
      when Prism::SymbolNode
        add.call(n.location, "literal", 1)
      end
      n.child_nodes.each { |child| stack << child if child }
    end
    in_literal = false
    tokens.each do |pair|
      t = pair[0]
      type = t.type.to_s
      next if type == "EOF" || type == "NEWLINE" || type == "IGNORED_NEWLINE"
      add.call(t.location, category(type), 2)
      line = t.location.start_line
      depth -= 1 if CLOSE.include?(type) && depth > 0
      lines[line] ||= [depth - (BRANCH.include?(type) ? 1 : 0), 0].max
      depth += 1 if OPEN.include?(type)
      in_literal = true if type == "HEREDOC_START" || type == "STRING_BEGIN"
      in_literal = false if type == "HEREDOC_END" || type == "STRING_END"
    end
    unfinished = false
    result.errors.each do |err|
      type = err.type.to_s
      in_literal = true if type == "heredoc_term" || type == "string_literal_eof" || type.start_with?("list_")
      unfinished = true if %w[expect_expression_after_operator expect_message expect_expression_after_equal].include?(type)
      next if err.message.start_with?("expected a") || err.message.include?("unexpected end-of-input") || err.message.include?("unterminated")
      add.call(err.location, "error", 0)
    end
    stop = 0
    spans = []
    ranges.sort.each do |a, _, b, kind|
      next if a < stop
      spans << [a, b, kind]
      stop = b
    end
    {spans: spans, indent: in_literal ? nil : depth * 2, lines: lines,
     open: !result.errors.empty? && (depth > 0 || in_literal || unfinished)}
  end
end

if defined?(JS)
  $LOAD_PATH.unshift("/gems/prism-2.1.0/lib")
  loop do
    json = JS.global[:rubyAnalysis].to_s
    if json.empty?
      sleep_ms 1
      next
    end
    JS.global[:rubyAnalysis] = ""
    begin
      source, locals = JSON.parse(json)
      JS.global.analysisResult(JSON.generate(UzumeHighlight.analyze(source, locals)))
    rescue Exception => e
      JS.global.analysisResult(JSON.generate({error: "#{e.class}: #{e.message}"}))
    end
  end
end
