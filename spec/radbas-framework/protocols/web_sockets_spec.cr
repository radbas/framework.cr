require "../../spec_helper"

private def handshake(key = "dGhlIHNhbXBsZSBub25jZQ==") : HTTP::Headers
  HTTP::Headers{
    "Host"                  => "localhost",
    "Upgrade"               => "websocket",
    "Connection"            => "keep-alive, Upgrade",
    "Sec-WebSocket-Version" => "13",
    "Sec-WebSocket-Key"     => key,
  }
end

describe Radbas::Framework::WebSockets do
  app = build_app do |builder|
    builder.ws "/socket" do |socket, _context|
      socket.on_message { |message| socket.send("echo #{message}") }
    end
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

  it "sends from multiple fibers without interleaving frames" do
    count = 50
    payload = "x" * 10_000
    app = build_app do |builder|
      builder.ws "/socket" do |socket, _context|
        count.times { spawn socket.send(payload) }
      end
    end
    with_server(app) do |address|
      socket = HTTP::WebSocket.new(address.address, "/socket", address.port)
      received = Channel(String).new(count)
      socket.on_message { |message| received.send(message) }
      spawn socket.run
      count.times { received.receive.should eq payload }
      socket.close
    end
  end

  it "keeps answering clients open" do
    pongs = Channel(Nil).new(10)
    app = build_app do |builder|
      builder.ws "/socket", heartbeat: 100.milliseconds do |socket, _context|
        socket.on_pong { pongs.send(nil) }
        socket.on_message { |message| socket.send(message) }
      end
    end
    with_server(app) do |address|
      socket = HTTP::WebSocket.new(address.address, "/socket", address.port)
      received = Channel(String).new(1)
      socket.on_message { |message| received.send(message) }
      spawn socket.run
      2.times { pongs.receive }
      socket.send("still open")
      received.receive.should eq "still open"
      socket.close
    end
  end

  it "drops clients that do not answer pings" do
    closed = Channel(HTTP::WebSocket::CloseCode).new(1)
    app = build_app do |builder|
      builder.ws "/socket", heartbeat: 100.milliseconds do |socket, _context|
        socket.on_close { |code| closed.send(code) }
      end
    end
    with_server(app) do |address|
      # handshake only, never reads, so pings stay unanswered
      client = TCPSocket.new(address.address, address.port)
      client << "GET /socket HTTP/1.1\r\n"
      handshake.each { |name, values| client << name << ": " << values.join(", ") << "\r\n" }
      client << "\r\n"
      client.flush
      select
      when code = closed.receive
        code.should eq HTTP::WebSocket::CloseCode::AbnormalClosure
      when timeout(2.seconds)
        fail "connection was not dropped"
      end
      client.close
    end
  end
end
