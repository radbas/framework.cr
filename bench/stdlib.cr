# Plain `HTTP::Server` with hand-written dispatch, the floor for any framework.
require "http/server"
require "json"

class Noop
  include HTTP::Handler

  def call(context)
    call_next(context)
  end
end

class Endpoint
  include HTTP::Handler

  def call(context)
    context.response.content_type = "text/plain; charset=utf-8"
    context.response.print "Hello, World!"
  end
end

chain = Array(Noop).new(5) { Noop.new }
chain.each_cons_pair { |a, b| a.next = b }
chain.last.next = Endpoint.new

server = HTTP::Server.new do |context|
  path = context.request.path
  response = context.response
  case path
  when "/plaintext"
    response.content_type = "text/plain; charset=utf-8"
    response.print "Hello, World!"
  when "/json"
    response.content_type = "application/json"
    # to_json(response) flushes, which sends a chunked response
    response.print({message: "Hello, World!"}.to_json)
  when "/chain"
    chain.first.call(context)
  else
    if id = path.lchop?("/users/")
      response.content_type = "text/plain; charset=utf-8"
      response.print id
    else
      response.status = :not_found
    end
  end
end
server.bind_tcp("127.0.0.1", ARGV[0].to_i)
server.listen
