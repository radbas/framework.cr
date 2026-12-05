# :nodoc:
# Accepts a websocket handshake (RFC 6455, 4.2) and hands the connection to the socket handler.
#
# Requests without `Upgrade: websocket` get `426 Upgrade Required`.
class Radbas::Framework::WebSocketAction
  include Action

  private alias WebSocket = HTTP::WebSocket

  def initialize(@socket_handler : SocketHandlerLike)
  end

  def call(context : Context) : Nil
    request = context.request
    response = context.response

    version = request.headers["Sec-WebSocket-Version"]?
    unless upgrade_request?(request) && version == WebSocket::Protocol::VERSION
      raise HTTPError.new(:upgrade_required, headers: HTTP::Headers{
        "Upgrade"               => "websocket",
        "Connection"            => "Upgrade",
        "Sec-WebSocket-Version" => WebSocket::Protocol::VERSION,
      })
    end

    key = request.headers["Sec-WebSocket-Key"]?
    unless key && valid_handshake?(request, key)
      raise HTTPError.new(:bad_request, "Invalid websocket handshake")
    end

    response.status = :switching_protocols
    response.headers["Upgrade"] = "websocket"
    response.headers["Connection"] = "Upgrade"
    response.headers["Sec-WebSocket-Accept"] = WebSocket::Protocol.key_challenge(key)
    response.upgrade do |io|
      socket = WebSocket.new(io, sync_close: false)
      @socket_handler.call(socket, context)
      socket.run
    end
  end

  private def upgrade_request?(request : Request) : Bool
    return false unless upgrade = request.headers["Upgrade"]?
    return false unless upgrade.compare("websocket", case_insensitive: true) == 0

    request.headers.includes_word?("Connection", "Upgrade")
  end

  # The key is a base64 encoded 16 byte nonce.
  private def valid_handshake?(request : Request, key : String) : Bool
    request.method == "GET" && request.version == "HTTP/1.1" && request.headers.has_key?("Host") &&
      Base64.decode(key).size == 16
  rescue Base64::Error
    false
  end
end
