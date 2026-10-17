# Server-sent events, see https://html.spec.whatwg.org/multipage/server-sent-events.html
module Radbas::ServerSentEvents
  # An event. Line breaks in *data* are sent as separate data lines, the client joins them again.
  record Message,
    data : Iterable(String),
    event : String? = nil,
    id : String? = nil,
    retry : Int64? = nil do
    def to_s(io : IO) : Nil
      raise ArgumentError.new("Event must not contain line breaks") if event.try(&.matches?(/[\r\n]/))
      raise ArgumentError.new("Id must not contain line breaks or NUL") if id.try(&.matches?(/[\r\n\0]/))

      io << "event: " << event << '\n' if event
      io << "id: " << id << '\n' if id
      io << "retry: " << retry << '\n' if retry
      data.each do |chunk|
        chunk.split(/\r\n|\r|\n/) { |line| io << "data: " << line << '\n' }
      end
      io << '\n'
    end
  end

  # An open event stream. Safe to send to from multiple fibers.
  class Stream
    # Sent while open, so proxies keep the connection and closed connections are noticed.
    HEARTBEAT = 15.seconds

    @on_close : (->)?

    def initialize(@io : IO)
      @mutex = Mutex.new
      @closed = Atomic(Bool).new(false)
      @done = Channel(Nil).new
    end

    def closed? : Bool
      @closed.get
    end

    # Called once when the stream closes, including when the client disconnects.
    def on_close(&@on_close : ->) : Nil
    end

    # Sends *message*. Raises `IO::Error` if the stream is closed.
    def send(message : Message) : Nil
      raise IO::Error.new("Closed stream") if closed?
      write { |io| message.to_s(io) }
    end

    def send(data : Iterable(String), event : String? = nil, id : String? = nil, retry : Int64? = nil) : Nil
      send Message.new(data, event, id, retry)
    end

    # Sends a comment, which clients ignore. Does nothing if the stream is closed.
    def comment(text : String = "") : Nil
      return if closed?
      write do |io|
        text.split(/\r\n|\r|\n/) { |line| io << ": " << line << '\n' }
        io << '\n'
      end
    end

    def close : Nil
      return if @closed.swap(true)
      @done.close
      @on_close.try &.call
    end

    # Blocks until the stream is closed.
    def start : Nil
      until closed?
        select
        when @done.receive?
        when timeout(HEARTBEAT)
          comment
        end
      end
    end

    private def write(& : IO ->) : Nil
      @mutex.synchronize do
        yield @io
        @io.flush
      end
    rescue IO::Error | HTTP::Server::ClientError
      close
    end
  end

  # Opens a `Stream` for the request and keeps the response open until it closes.
  class Action
    include Radbas::Action

    def initialize(@stream_handler : StreamHandlerLike)
    end

    def call(context : Context) : Nil
      response = context.response
      response.content_type = "text/event-stream"
      response.headers["Cache-Control"] = "no-cache"
      return if context.request.ignore_body?

      stream = Stream.new(response)
      # sends the headers, so the client knows the stream is open
      stream.comment
      @stream_handler.call(stream, context)
      stream.start
    end
  end
end
