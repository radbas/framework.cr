require "http/client"
require "../radbas-framework"

# Sends requests to a handler in memory, without a server, e.g. in specs.
#
# Not required by `radbas-framework`, add `require "radbas-framework/spec"` to your spec helper.
# Server-sent events and websockets need a real connection, use `HTTP::Server` for them.
#
# ```
# client = Radbas::Framework::TestClient.new(app)
# response = client.post("/users", HTTP::Headers{"Content-Type" => "application/json"}, %({"name":"John"}))
# response.status # => HTTP::Status::CREATED
# response.body   # => "{\"id\":1}"
# ```
class Radbas::Framework::TestClient
  def initialize(@handler : HTTP::Handler)
  end

  # Runs a request through the handler and returns the response as a client would receive it.
  def request(method : String, path : String, headers : HTTP::Headers? = nil, body : (String | Bytes | IO)? = nil) : HTTP::Client::Response
    io = IO::Memory.new
    response = HTTP::Server::Response.new(io)
    @handler.call(Context.new(HTTP::Request.new(method, path, headers, body), response))
    response.close
    io.rewind
    HTTP::Client::Response.from_io(io, ignore_body: method == "HEAD")
  end

  {% for method in %w[GET HEAD POST PUT PATCH DELETE OPTIONS] %}
    # Sends a `{{ method.id }}` request, see `#request`.
    def {{ method.downcase.id }}(
      path : String,
      headers : HTTP::Headers? = nil,
      body : (String | Bytes | IO)? = nil,
    ) : HTTP::Client::Response
      request({{ method }}, path, headers, body)
    end
  {% end %}
end
