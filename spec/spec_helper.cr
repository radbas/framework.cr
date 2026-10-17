require "http/client"
require "spec"
require "../src/radbas-framework"

alias Context = Radbas::Context

# Runs a request through *handler* behind a `Radbas::HeadHandler`, like `Radbas::ApplicationServer` does,
# and returns the raw response.
def run_raw(handler : HTTP::Handler, method : String, path : String, headers = HTTP::Headers.new, body : String? = nil) : String
  io = IO::Memory.new
  response = HTTP::Server::Response.new(io)
  context = HTTP::Server::Context.new(HTTP::Request.new(method, path, headers, body), response)
  Radbas::HeadHandler.new.tap(&.next = handler).call(context)
  response.close
  io.to_s
end

def run(handler : HTTP::Handler, method : String, path : String, headers = HTTP::Headers.new, body : String? = nil) : HTTP::Client::Response
  raw = run_raw(handler, method, path, headers, body)
  HTTP::Client::Response.from_io(IO::Memory.new(raw), ignore_body: method == "HEAD")
end

# Builds an application from the routes and middleware configured in the block.
def build_app(& : Radbas::ApplicationBuilder ->) : Radbas::Application
  builder = Radbas::ApplicationBuilder.new(Log.for("spec"))
  yield builder
  builder.build
end

def text(body : String) : Radbas::Next
  ->(context : Context) { context.response.print(body) }
end

# Serves *handler* on a free local port while the block runs.
def with_server(handler : HTTP::Handler, & : Socket::IPAddress ->) : Nil
  server = HTTP::Server.new([Radbas::HeadHandler.new, handler])
  address = server.bind_unused_port
  spawn server.listen
  begin
    yield address
  ensure
    server.close
  end
end
