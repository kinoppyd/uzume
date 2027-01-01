# frozen_string_literal: true

# Keep the S1 baseline fixed so a renamed or missing deck cannot silently
# shrink the comparison. Run new examples separately from this cohort.
module Corpus
  ROOT = File.expand_path("..", __dir__)
  BASELINE = %w[advanced demo design layouts live motion].map { |name| "examples/#{name}/deck.md" } +
             %w[examples/design/images.md site/intro/deck.md site/intro-terminal/deck.md talks/uzume/deck.md] +
             %w[binary breaks cli code comments components globals hosting insert irb layout lifecycle limits
                microphone-footer microphone morph motion overview pdf present publish replace replay settings
                site spacing stagger start syntax theme transition].map { |name| "site/demos/#{name}.md" }
  PATTERNS = %w[examples/*/deck.md talks/*/deck.md site/intro*/deck.md site/demos/*.md examples/design/images.md]

  def self.groups
    paths = Dir.glob(PATTERNS, base: ROOT)
    missing = BASELINE - paths
    abort "Missing S1 fixtures: #{missing.join(', ')}" unless missing.empty?
    {"S1" => BASELINE, "Additional" => paths - BASELINE}.reject { |_, files| files.empty? }
  end
end
