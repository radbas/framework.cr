require "../../spec_helper"

describe Radbas::Framework::ServerSentEvents do
  describe Radbas::Framework::ServerSentEvents::Message do
    it "sends each line as data line" do
      message = Radbas::Framework::ServerSentEvents::Message.new("a\nb\nc\r\nd\re\n", event: "update", id: "1", retry: 1.second)
      message.to_s.should eq "event: update\nid: 1\nretry: 1000\ndata: a\ndata: b\ndata: c\ndata: d\ndata: e\ndata: \n\n"
    end

    it "rejects line breaks in event and id" do
      expect_raises(ArgumentError) { Radbas::Framework::ServerSentEvents::Message.new("", event: "a\nb").to_s }
      expect_raises(ArgumentError) { Radbas::Framework::ServerSentEvents::Message.new("", id: "a\rb").to_s }
    end
  end

  describe Radbas::Framework::ServerSentEvents::Stream do
    it "closes once and rejects sending afterwards" do
      stream = Radbas::Framework::ServerSentEvents::Stream.new(IO::Memory.new)
      closed = 0
      stream.on_close { closed += 1 }
      stream.close
      stream.close
      closed.should eq 1
      expect_raises(IO::Error) { stream.send("a") }
    end

    it "closes and raises when the client went away" do
      io = IO::Memory.new
      stream = Radbas::Framework::ServerSentEvents::Stream.new(io)
      closed = 0
      stream.on_close { closed += 1 }
      io.close
      expect_raises(IO::Error) { stream.send("a") }
      stream.closed?.should be_true
      closed.should eq 1
      stream.comment
    end

    it "sends heartbeats only while idle" do
      io = IO::Memory.new
      stream = Radbas::Framework::ServerSentEvents::Stream.new(io, 20.milliseconds)
      done = Channel(Nil).new
      spawn { stream.run; done.send(nil) }
      10.times do
        stream.send("a")
        sleep 5.milliseconds
      end
      io.to_s.should_not contain ": \n"
      sleep 60.milliseconds
      stream.close
      done.receive
      io.to_s.should contain ": \n\n"
    end

    it "sends no heartbeats when disabled" do
      io = IO::Memory.new
      stream = Radbas::Framework::ServerSentEvents::Stream.new(io, nil)
      spawn { sleep 30.milliseconds; stream.close }
      stream.run
      io.to_s.should be_empty
    end
  end

  it "ends quietly when the handler sends after the client went away" do
    log = ::Log::MemoryBackend.new
    ::Log.setup(:debug, log)
    finished = Channel(Nil).new(1)
    app = build_app do |builder|
      builder.sse "/events", heartbeat: nil do |stream, _context|
        loop { stream.send("x" * 1024); sleep 1.millisecond }
      ensure
        finished.send(nil)
      end
    end
    with_server(app) do |address|
      socket = TCPSocket.new(address.address, address.port)
      socket << "GET /events HTTP/1.1\r\nHost: localhost\r\n\r\n"
      socket.flush
      socket.gets
      socket.close
      finished.receive
      sleep 10.milliseconds
    end
    log.entries.map(&.severity).should_not contain ::Log::Severity::Error
    log.entries.map(&.message).should contain "Event stream closed"
  ensure
    ::Log.setup(:none)
  end

  it "streams events" do
    app = build_app do |builder|
      builder.sse "/events" do |stream, _context|
        spawn do
          stream.send("hello", event: "greeting")
          stream.close
        end
      end
    end
    with_server(app) do |address|
      response = HTTP::Client.get("http://#{address}/events")
      response.status.should eq HTTP::Status::OK
      response.content_type.should eq "text/event-stream"
      response.headers["Cache-Control"].should eq "no-cache"
      response.body.should eq ": \n\nevent: greeting\ndata: hello\n\n"

      head = HTTP::Client.head("http://#{address}/events")
      head.status.should eq HTTP::Status::OK
      head.content_type.should eq "text/event-stream"
    end
  end
end
