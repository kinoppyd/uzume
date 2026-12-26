require "webrick/httpserver"
require "net/http"
require "optparse"
port = 3000
OptionParser.new { |o| o.on("--port N") { |n| port = Integer(n) } }.parse!(ARGV)
if ARGV.first == "connect"
  Net::HTTP.start("127.0.0.1", port) { |http| puts http.request(Net::HTTP::Get.new("/")).code }
end
puts port
server = WEBrick::HTTPServer.new(BindAddress: "127.0.0.1", Port: 0, AccessLog: [])
server.mount_proc("/") { |req,res| res.body = "OK" }
puts server.config[:Port]
$stdout.flush
server.start
