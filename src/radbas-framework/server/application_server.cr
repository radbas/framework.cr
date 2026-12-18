# Serves an application with `HTTP::Server` and closes it gracefully on interrupt or termination.
#
# *log_requests* logs each request with `HTTP::LogHandler`.
#
# `HTTP::Server` waits for a client forever, so one that stalls holds its connection open. *read_timeout* and
# *write_timeout* limit how long a single read or write of a TCP or UNIX socket may take, then the connection
# closes. Both are off by default:
#
# - *read_timeout* also closes kept-alive connections that idle longer, and must exceed the heartbeat of
#   `WebSockets::Socket` (30 seconds by default), otherwise idle websockets are dropped.
# - A request body that stalls raises `IO::TimeoutError` in the action, `BodyParsingMiddleware` answers it with `408`.
# - TLS connections (`ssl://`) are not covered, terminate TLS at a reverse proxy.
#
# ```
# Radbas::Framework::ApplicationServer.new(app, read_timeout: 60.seconds, write_timeout: 30.seconds)
# ```
class Radbas::Framework::ApplicationServer
  def initialize(
    @application : HTTP::Handler,
    *,
    @logger : ::Log = Log,
    @log_requests = false,
    @read_timeout : Time::Span? = nil,
    @write_timeout : Time::Span? = nil,
  )
  end

  private getter server : HTTP::Server do
    handlers = [] of HTTP::Handler
    handlers << HTTP::LogHandler.new(@logger) if @log_requests
    handlers << @application
    SocketServer.new(handlers).tap do |server|
      server.read_timeout = @read_timeout
      server.write_timeout = @write_timeout
    end
  end

  # Sets the options of each accepted socket: the timeouts, and `TCP_NODELAY`.
  #
  # `TCP_NODELAY` sends each write of a TCP connection at once, as Go's and Node's servers do.
  # With Nagle's algorithm, a response written in several parts held back its last segment until
  # the client acknowledged the ones before, and clients delay that ACK for up to 40 ms: a client
  # on a kept-alive connection got a 60 kB response every 44 ms, though the server took 1 ms.
  private class SocketServer < HTTP::Server
    property read_timeout : Time::Span?
    property write_timeout : Time::Span?

    private def handle_client(io : IO)
      if io.is_a?(Socket)
        io.tcp_nodelay = true if io.is_a?(TCPSocket)
        @read_timeout.try { |timeout| io.read_timeout = timeout }
        @write_timeout.try { |timeout| io.write_timeout = timeout }
      end
      super
    end
  end

  def bind(uri : String) : self
    server.bind(uri)
    self
  end

  def bind(host : String, port : Int32, *, reuse_port = false) : self
    server.bind_tcp(host, port, reuse_port)
    self
  end

  # Starts serving, binding `0.0.0.0:8080` if nothing was bound. Blocks until `#close` is called.
  def listen : Nil
    return if server.listening?
    if server.addresses.empty?
      default = server.bind_tcp("0.0.0.0", 8080)
      @logger.warn { "no socket bound, using default #{default}" }
    end
    server.each_address do |address|
      protocol = address.family.unix? ? "unix" : "http"
      @logger.info { "server listening on #{protocol}://#{address}" }
    end
    Process.on_terminate do |reason|
      @logger.info { "server shutdown (#{reason.to_s.underscore})" }
      close
    end
    server.listen
  end

  def close : Nil
    server.close unless server.closed?
  end
end
