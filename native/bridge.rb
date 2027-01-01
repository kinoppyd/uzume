# frozen_string_literal: true

require "open3"

module Uzume
  module Native
    class << self
      attr_accessor :executable
    end

    def self.batch(command, requests, count)
      output, err, status = Open3.capture3(executable, command, stdin_data: JSON.generate(requests))
      raise Error.new(1, "Spinel #{command} の処理に失敗しました #{err}") unless status.success?
      result = JSON.parse(output)
      return result if result.is_a?(Array) && result.size == count
      raise Error.new(1, "Spinel #{command} の処理結果が不正です")
    rescue JSON::ParserError
      raise Error.new(1, "Spinel #{command} の処理結果が不正です")
    end

    def self.convert(requests)
      batch("--internal-source", requests, requests.size)
    end

    def self.nodes(source)
      out, err, status = Open3.capture3(executable, "--internal-nodes", stdin_data: source)
      raise Error.new(1, "Prismの解析に失敗しました #{err}") unless status.success?
      JSON.parse(out)
    end

    def self.qr(url)
      out, err, status = Open3.capture3(executable, "--internal-qr", stdin_data: url, binmode: true)
      terminal, png = out.split("\x00", 2)
      raise Error.new(1, "QRコードを生成できません #{err}") unless status.success? && png
      [terminal.force_encoding("UTF-8"), png]
    end

    def self.templates(texts)
      batch("--internal-templates", texts, texts.size)
    end

    def self.assemble(request)
      batch("--internal-assemble", request, request.fetch("frames").size)
    end

    def self.html(data)
      output, err, status = Open3.capture3(executable, "--internal-html", stdin_data: JSON.generate(data))
      raise Error.new(1, "SpinelのHTML生成に失敗しました #{err}") unless status.success?
      output
    end

    def self.plan(input)
      output, err, status = Open3.capture3(executable, "--internal-plan", stdin_data: JSON.generate(input))
      raise Error.new(1, "Spinelのレイアウト計算に失敗しました #{err}") unless status.success?
      JSON.parse(output)
    rescue JSON::ParserError
      raise Error.new(1, "Spinelのレイアウト計算結果が不正です")
    end

    def self.scan(lines)
      text = lines.empty? ? "" : lines.join("\n") + "\n"
      tags, err, status = Open3.capture3(executable, "--internal-boundaries", stdin_data: text)
      unless status.success? && tags.bytesize == lines.size
        raise Error.new(1, "Spinelの原稿解析に失敗しました #{err}")
      end
      tags
    end
  end
end
