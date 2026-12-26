# frozen_string_literal: true

require "digest"
require "json"
require "fileutils"

module Uzume
  ID = /\A[a-zA-Z0-9][a-zA-Z0-9_-]*\z/

  class Error < StandardError
    attr_reader :line

    def initialize(line, message)
      @line = line
      super(message)
    end
  end

  Block = Data.define(:id, :type, :line, :html, :slot)
  Step = Data.define(:id, :line, :action, :target, :blocks, :motion, :timeline, :variant)
  Page = Data.define(:id, :line, :layout, :scope, :reserve, :steps, :pdf_steps, :style)
  Deck = Data.define(:settings, :pages)
end

require_relative "planning"
require_relative "components"
require_relative "design"
require_relative "html"
require_relative "motion"
require_relative "parser"
require_relative "layout"
require_relative "build"
require_relative "comments"
require_relative "commands"
