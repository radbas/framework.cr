require "http/client"
require "spec"
require "../src/radbas-framework"

alias Context = Radbas::Framework::Context

# Runs a request through *handler* and returns the raw response.
def run_raw(handler : HTTP::Handler, method : String, path : String, headers = HTTP::Headers.new, body : String? = nil) : String
  io = IO::Memory.new
  response = HTTP::Server::Response.new(io)
  context = HTTP::Server::Context.new(HTTP::Request.new(method, path, headers, body), response)
  handler.call(context)
  response.close
  io.to_s
end

def run(handler : HTTP::Handler, method : String, path : String, headers = HTTP::Headers.new, body : String? = nil) : HTTP::Client::Response
  raw = run_raw(handler, method, path, headers, body)
  HTTP::Client::Response.from_io(IO::Memory.new(raw), ignore_body: method == "HEAD")
end

# Builds an application from the routes and middleware configured in the block.
def build_app(error_handler : Radbas::Framework::ErrorHandler = spec_error_handler, & : Radbas::Framework::ApplicationBuilder ->) : Radbas::Framework::Application
  builder = Radbas::Framework::ApplicationBuilder.new(error_handler: error_handler)
  yield builder
  builder.build
end

def spec_error_handler(show_details = false) : Radbas::Framework::CommonErrorHandler
  Radbas::Framework::CommonErrorHandler.new(logger: Log.for("spec"), show_details: show_details)
end

def text(body : String) : Radbas::Framework::Next
  ->(context : Context) { context.response.print(body) }
end

# Serves *handler* on a free local port while the block runs.
def with_server(handler : HTTP::Handler, & : Socket::IPAddress ->) : Nil
  server = HTTP::Server.new(handler)
  address = server.bind_unused_port
  spawn server.listen
  begin
    yield address
  ensure
    server.close
  end
end
