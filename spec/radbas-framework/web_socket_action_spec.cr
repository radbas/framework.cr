require "../spec_helper"

private def handshake(key = "dGhlIHNhbXBsZSBub25jZQ==") : HTTP::Headers
  HTTP::Headers{
    "Host"                  => "localhost",
    "Upgrade"               => "websocket",
    "Connection"            => "keep-alive, Upgrade",
    "Sec-WebSocket-Version" => "13",
    "Sec-WebSocket-Key"     => key,
  }
end

describe Radbas::WebSocketAction do
  app = build_app do |builder|
    builder.ws "/socket", ->(socket : HTTP::WebSocket, _context : Context) {
      socket.on_message { |message| socket.send("echo #{message}") }
    }
  end

  it "accepts the handshake" do
    response = run(app, "GET", "/socket", handshake)
    response.status.should eq HTTP::Status::SWITCHING_PROTOCOLS
    response.headers["Sec-WebSocket-Accept"].should eq "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="
  end

  it "requires an upgrade" do
    response = run(app, "GET", "/socket")
    response.status.should eq HTTP::Status::UPGRADE_REQUIRED
    response.headers["Upgrade"].should eq "websocket"
    response.headers["Sec-WebSocket-Version"].should eq "13"
  end

  it "rejects invalid handshakes" do
    run(app, "GET", "/socket", handshake("short")).status.should eq HTTP::Status::BAD_REQUEST
    run(app, "HEAD", "/socket", handshake).status.should eq HTTP::Status::BAD_REQUEST
  end

  it "exchanges messages" do
    with_server(app) do |address|
      socket = HTTP::WebSocket.new(address.address, "/socket", address.port)
      received = Channel(String).new(1)
      socket.on_message { |message| received.send(message) }
      spawn socket.run
      socket.send("hi")
      received.receive.should eq "echo hi"
      socket.close
    end
  end
end
