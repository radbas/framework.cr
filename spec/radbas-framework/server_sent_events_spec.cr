require "../spec_helper"

describe Radbas::ServerSentEvents do
  describe Radbas::ServerSentEvents::Message do
    it "sends each line as data line" do
      message = Radbas::ServerSentEvents::Message.new(["a\nb", "c\r\nd\re", ""], event: "update", id: "1", retry: 1000)
      message.to_s.should eq "event: update\nid: 1\nretry: 1000\ndata: a\ndata: b\ndata: c\ndata: d\ndata: e\ndata: \n\n"
    end

    it "rejects line breaks in event and id" do
      expect_raises(ArgumentError) { Radbas::ServerSentEvents::Message.new([""], event: "a\nb").to_s }
      expect_raises(ArgumentError) { Radbas::ServerSentEvents::Message.new([""], id: "a\rb").to_s }
    end
  end

  describe Radbas::ServerSentEvents::Stream do
    it "closes once and rejects sending afterwards" do
      stream = Radbas::ServerSentEvents::Stream.new(IO::Memory.new)
      closed = 0
      stream.on_close { closed += 1 }
      stream.close
      stream.close
      closed.should eq 1
      expect_raises(IO::Error) { stream.send(["a"]) }
    end
  end

  it "streams events" do
    app = build_app do |builder|
      builder.sse "/events", ->(stream : Radbas::ServerSentEvents::Stream, _context : Context) {
        spawn do
          stream.send(["hello"], event: "greeting")
          stream.close
        end
      }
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
