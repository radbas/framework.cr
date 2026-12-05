# An open event stream. Safe to send to from multiple fibers.
class Radbas::Framework::ServerSentEvents::Stream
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

  # :ditto:
  def send(data : String, *, event : String? = nil, id : String? = nil, retry : Time::Span? = nil) : Nil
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
