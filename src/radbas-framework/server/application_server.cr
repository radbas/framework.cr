# Serves an application with `HTTP::Server` and closes it gracefully on interrupt or termination.
#
# *log_requests* logs each request with `HTTP::LogHandler`.
class Radbas::Framework::ApplicationServer
  def initialize(@application : HTTP::Handler, *, @logger : ::Log = Log, @log_requests = false)
  end

  private getter server : HTTP::Server do
    handlers = [] of HTTP::Handler
    handlers << HTTP::LogHandler.new(@logger) if @log_requests
    handlers << @application
    HTTP::Server.new(handlers)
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
