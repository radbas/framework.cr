# An accepted websocket connection. Safe to send to from multiple fibers.
#
# Pings the client every *heartbeat* while running. If the client does not answer
# until the next ping, the connection is dropped and `#on_close` is called with `CloseCode::AbnormalClosure`.
class Radbas::Framework::WebSockets::Socket < HTTP::WebSocket
  @on_user_pong : (String ->)?

  def initialize(@io : IO, @heartbeat : Time::Span? = 30.seconds)
    super(Protocol.new(@io, sync_close: false))
    @mutex = Mutex.new(:reentrant)
    @awaiting_pong = Atomic(Bool).new(false)
    @done = Channel(Nil).new
    @on_pong = ->(message : String) do
      @awaiting_pong.set(false)
      @on_user_pong.try &.call(message)
      nil
    end
  end

  def on_pong(&@on_user_pong : String ->)
  end

  def send(message) : Nil
    @mutex.synchronize { super }
  end

  def ping(message = nil)
    @mutex.synchronize { super }
  end

  def pong(message = nil) : Nil
    @mutex.synchronize { super }
  end

  def stream(binary = true, frame_size = 1024, &)
    @mutex.synchronize do
      super(binary, frame_size) { |io| yield io }
    end
  end

  def close(code : CloseCode | Int? = nil, message = nil) : Nil
    @mutex.synchronize { super }
  end

  # Receives until the connection is closed, pinging the client meanwhile. Called by the framework after the handler.
  def run : Nil
    if heartbeat = @heartbeat
      spawn keep_alive(heartbeat)
    end
    super
  ensure
    @done.close
  end

  private def keep_alive(heartbeat : Time::Span) : Nil
    loop do
      select
      when @done.receive?
        return
      when timeout(heartbeat)
        # unblocks the receiving fiber, which then reports the abnormal closure
        return @io.close if @awaiting_pong.swap(true)
        begin
          ping
        rescue IO::Error
          return @io.close
        end
      end
    end
  end
end
