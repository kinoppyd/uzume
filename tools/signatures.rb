# frozen_string_literal: true
# Regenerate the offline index with ruby tools/signatures.rb /path/to/picoruby/mrbgems/picoruby-wasm/sig/js.rbs
# The checked-in index uses picoruby/picoruby@0a80e0e6 and rbs 4.1.2.
require "rbs"
require "json"

# Limit core RBS to common overloads. Only methods actually reflected in
# PicoRuby will be offered, even if a declaration exists here.
shared = {
  "string" => %w[upcase upcase! downcase downcase! reverse reverse! length size empty? strip chomp chop capitalize split start_with? end_with? to_s to_i to_f include?],
  "array" => %w[length size empty? reverse reverse! first last push pop shift unshift join include? compact flatten sort],
  "hash" => %w[keys values length size empty? key? to_a],
  "integer" => %w[abs to_s to_f even? odd? succ],
  "symbol" => %w[to_s to_sym]
}
result = {}
def collect(nodes, entries, allowed, prefix = "")
  nodes.each do |node|
    if node.is_a?(RBS::AST::Members::MethodDefinition)
      name = node.name.to_s
      next if allowed && !allowed.include?(name)
      key = prefix + (node.kind == :singleton ? "." : "#") + name
      signature = node.overloads.first&.method_type
      entries[key] ||= signature.to_s if signature
    elsif node.respond_to?(:members)
      collect(node.members, entries, allowed, [prefix, node.name.to_s].reject(&:empty?).join("::"))
    end
  end
end
collect(RBS::Parser.parse_signature(File.read(ARGV.fetch(0))).last, result, nil)
shared.each do |file, allowed|
  text = (RBS::EnvironmentLoader::DEFAULT_CORE_ROOT / "#{file}.rbs").read
  collect(RBS::Parser.parse_signature(text).last, result, allowed)
end
File.write(File.expand_path("../runtime/signatures.json", __dir__), JSON.pretty_generate(result.sort.to_h) + "\n")
