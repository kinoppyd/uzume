require "yaml"
puts YAML.safe_load("n: 1_000_000_000_000_000_000_000")["n"]
