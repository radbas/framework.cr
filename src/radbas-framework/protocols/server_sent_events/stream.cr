# An open event stream. Safe to send to from multiple fibers.
class Radbas::Framework::ServerSentEvents::Stream
  @on_close : (->)?

  # Sends a comment after *heartbeat* without other writes, so proxies keep the connection
  # and disconnected clients are noticed. `nil` disables it.
  def initialize(@io : IO, @heartbeat : Time::Span? = 15.seconds)
    @mutex = Mutex.new
    @closed = Atomic(Bool).new(false)
    @written = Atomic(Bool).new(false)
    @done = Channel(Nil).new
  end

  def closed? : Bool
    @closed.get
  end

  # Called once when the stream closes, including when the client disconnects.
  def on_close(&@on_close : ->) : Nil
  end

  # Sends *message*. Raises `IO::Error` if the stream is closed, or if the write fails
  # because the client went away, which closes it.
  #
  # A disconnect is only noticed on a failed write, which can take a few writes, as the
  # operating system buffers them. Returning does not mean the client received the message.
  # An `IO::Error` raised in the handler of a closed stream ends the request quietly.
  def send(message : Message) : Nil
    raise IO::Error.new("Closed stream") unless write { |io| message.to_s(io) }
  end

  # :ditto:
  def send(data : String, *, event : String? = nil, id : String? = nil, retry : Time::Span? = nil) : Nil
    send Message.new(data, event, id, retry)
  end

  # Sends a comment, which clients ignore. Does nothing if the stream is closed.
  def comment(text : String = "") : Nil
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

  # :nodoc:
  # Blocks until the stream is closed, sending heartbeats meanwhile. Called by the framework after the handler.
  def run : Nil
    unless heartbeat = @heartbeat
      @done.receive?
      return
    end

    until closed?
      select
      when @done.receive?
      when timeout(heartbeat)
        comment unless @written.swap(false)
      end
    end
  end

  # Returns whether it was written. Closes the stream if the client went away.
  private def write(& : IO ->) : Bool
    return false if closed?
    @mutex.synchronize do
      yield @io
      @io.flush
    end
    @written.set(true)
    true
  rescue IO::Error | HTTP::Server::ClientError
    close
    false
  end
end
