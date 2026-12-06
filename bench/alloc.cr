# In-process cost of a request through the application, without sockets.
#
# cd bench && shards install && crystal run --release alloc.cr
require "benchmark"
require "./app"

app = bench_app

io = IO::Memory.new(4096)
requests = {
  "plaintext" => HTTP::Request.new("GET", "/plaintext"),
  "json"      => HTTP::Request.new("GET", "/json"),
  "params"    => HTTP::Request.new("GET", "/users/42"),
  "chain"     => HTTP::Request.new("GET", "/chain"),
  "not found" => HTTP::Request.new("GET", "/missing"),
}

# a bare handler, the cost of context and response alone
class Bare
  include HTTP::Handler

  def call(context : HTTP::Server::Context) : Nil
    context.response.content_type = "text/plain"
    context.response.print "Hello, World!"
  end
end

bare = Bare.new

serve = ->(handler : HTTP::Handler, request : HTTP::Request) do
  io.clear
  response = HTTP::Server::Response.new(io)
  handler.call(HTTP::Server::Context.new(request, response))
  response.close
end
run = ->(request : HTTP::Request) { serve.call(app, request) }
baseline = HTTP::Request.new("GET", "/plaintext")

# the error handler logs nothing for 404, but keep the output clean anyway
Log.setup(:none)

def bytes_per_call(&) : Int64
  100.times { yield }
  before = GC.stats.total_bytes
  10_000.times { yield }
  ((GC.stats.total_bytes - before) // 10_000).to_i64
end

base = bytes_per_call { serve.call(bare, baseline) }
puts "bytes allocated per request, beyond a bare handler (#{base} bytes):"
requests.each do |name, request|
  puts "  #{name.ljust(10)} #{bytes_per_call { run.call(request) } - base}"
end
puts

Benchmark.ips do |x|
  x.report("bare handler") { serve.call(bare, baseline) }
  requests.each do |name, request|
    x.report(name) { run.call(request) }
  end
end
