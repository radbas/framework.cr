require "../../spec_helper"

# Serves an app with a hello route on a UNIX socket while the block runs.
private def with_app_server(read_timeout : Time::Span?, & : String ->) : Nil
  path = File.tempname("radbas-", ".sock")
  app = build_app { |builder| builder.get("/", &.response.print("hello")) }
  server = Radbas::Framework::ApplicationServer.new(app, logger: Log.for("spec"), read_timeout: read_timeout)
  server.bind("unix://#{path}")
  spawn server.listen
  begin
    yield path
  ensure
    server.close
    File.delete?(path)
  end
end

describe Radbas::Framework::ApplicationServer do
  it "closes a connection that stalls longer than the read timeout" do
    with_app_server(100.milliseconds) do |path|
      UNIXSocket.open(path) do |socket|
        socket.read_timeout = 2.seconds
        socket << "GET / HTTP/1.1\r\n"
        socket.flush
        started = Time.instant
        socket.gets.should be_nil
        (Time.instant - started).should be < 1.second
      end
    end
  end

  it "serves clients that don't stall" do
    with_app_server(100.milliseconds) do |path|
      UNIXSocket.open(path) do |socket|
        socket << "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"
        socket.flush
        socket.gets_to_end.should end_with "hello"
      end
    end
  end

  it "waits for a stalled client without a read timeout" do
    with_app_server(nil) do |path|
      UNIXSocket.open(path) do |socket|
        socket.read_timeout = 300.milliseconds
        socket << "GET / HTTP/1.1\r\n"
        socket.flush
        expect_raises(IO::TimeoutError) { socket.gets }
        socket << "Host: localhost\r\nConnection: close\r\n\r\n"
        socket.flush
        socket.gets_to_end.should end_with "hello"
      end
    end
  end
end
