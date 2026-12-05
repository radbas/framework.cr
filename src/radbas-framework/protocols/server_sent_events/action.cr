# :nodoc:
# Opens a `Stream` for the request and keeps the response open until it closes.
class Radbas::Framework::ServerSentEvents::Action
  include Radbas::Framework::Action

  def initialize(@stream_handler : StreamHandlerLike, @heartbeat : Time::Span? = 15.seconds)
  end

  def call(context : Context) : Nil
    response = context.response
    response.content_type = "text/event-stream"
    response.headers["Cache-Control"] = "no-cache"
    return if context.request.ignore_body?

    stream = Stream.new(response, @heartbeat)
    # sends the headers, so the client knows the stream is open
    stream.comment
    @stream_handler.call(stream, context)
    stream.run
  end
end
