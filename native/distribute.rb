# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "tmpdir"
require_relative "signing"

abort "Usage: ruby native/distribute.rb [--notarize]" unless [[], ["--notarize"]].include?(ARGV)
notarize = ARGV == ["--notarize"]
signing = Signing.new
profile = ENV["UZUME_NOTARY_PROFILE"]
if notarize && (!signing.developer? || profile.to_s.empty?)
  abort "Notarization requires UZUME_SIGN_IDENTITY and UZUME_NOTARY_PROFILE"
end

def run(*args)
  system(*args, exception: true)
end

def checksum(file)
  "#{Digest::SHA256.file(file).hexdigest}  #{File.basename(file)}\n"
end

Dir.chdir(File.expand_path("../release", __dir__)) do
  signing.verify("uzume")
  name = signing.developer? ? "Uzume-arm64" : "Uzume-arm64-local"
  image = "#{name}.dmg"
  if notarize
    # Only submit the already prepared and reviewed image, never a fresh build.
    signing.verify(image, image: true)
    abort "DMG checksum mismatch" unless File.read("#{image}.sha256") == checksum(image)
    result = IO.popen(["xcrun","notarytool","submit",image,"--keychain-profile",profile,
                       "--wait","--output-format","json"], &:read)
    File.write("#{name}-notary.json", result)
    abort "Notary service did not accept the image. Inspect #{name}-notary.json" unless
      $?.success? && JSON.parse(result)["status"] == "Accepted"
    run("xcrun","stapler","staple",image)
    run("xcrun","stapler","validate",image)
    run("spctl","--assess","--type","open","--context","context:primary-signature","--verbose",image)
  else
    Dir.mktmpdir("image-",Dir.pwd) do |tmp|
      folder = File.join(tmp,"Uzume")
      FileUtils.mkdir(folder)
      FileUtils.cp(["uzume",File.join(__dir__,"verify-mac.sh")], folder)
      Dir.chdir(folder) { File.write("SHA256SUMS", checksum("uzume")+checksum("verify-mac.sh")) }
      path = File.join(tmp,image)
      run("hdiutil","create","-volname","Uzume","-srcfolder",folder,
          "-format","UDZO","-fs","HFS+",path)
      signing.sign(path, image: true)
      run("hdiutil","verify","-quiet",path)
      FileUtils.mv(path,image)
    end
  end
  File.write("#{image}.sha256", checksum(image))
  puts checksum(image)
end
