# frozen_string_literal: true

require "open3"

class Signing
  def initialize(identity = ENV["UZUME_SIGN_IDENTITY"])
    @identity = identity
    return if identity.nil?
    ids, status = Open3.capture2("security", "find-identity", "-v", "-p", "codesigning")
    valid = ids.scan(/\b([0-9A-F]{40}) "(Developer ID Application: [^"]+)"/)
    matches = valid.select { |pair| pair.include?(identity) }
    abort "Specify exactly one valid Developer ID Application identity via UZUME_SIGN_IDENTITY" unless status.success? && matches.one?
    @identity, @name = matches.first
  end

  def developer?
    !@identity.nil?
  end

  def verify(path, image: false, ruby: false)
    system("codesign", "--verify", "--strict", path, exception: true)
    info, status = Open3.capture2e("codesign", "-dvvv", path)
    abort "Missing hardened runtime: #{path}" unless status.success? && (image || (ruby && !developer?) || info.match?(/flags=.*\bruntime\b/))
    if developer?
      abort "Unexpected signing identity: #{path}" unless info.lines.map(&:strip).include?("Authority=#{@name}")
      abort "Missing signing timestamp: #{path}" unless info.include?("Timestamp=")
    end
  end

  def sign(path, node: false, image: false, ruby: false)
    args = ["codesign", "--force", "--sign", @identity || "-"]
    args << (developer? ? "--timestamp" : "--timestamp=none")
    args += ["--options","runtime"] unless image || (ruby && !developer?)
    args += ["--entitlements",File.join(__dir__,"node-entitlements.plist")] if node
    log, status = Open3.capture2e(*args, path)
    abort log unless status.success?
    verify(path, image: image, ruby: ruby)
  end
end
