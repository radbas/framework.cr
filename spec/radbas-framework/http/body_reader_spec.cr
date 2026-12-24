require "../../spec_helper"

private alias BodyReader = Radbas::Framework::BodyReader

private struct Input
  include JSON::Serializable

  getter name : String
end

private def request(body : String | IO?, headers = HTTP::Headers.new) : HTTP::Request
  HTTP::Request.new("POST", "/", headers, body)
end

private def read_input(body : String | IO?, max_size = 32_i64, headers = HTTP::Headers.new) : Input
  BodyReader.read(request(body, headers), max_size: max_size) { |io| Input.new(JSON::PullParser.new(io)) }
end

private def status_of(&) : HTTP::Status
  yield
  raise "expected an HTTPError"
rescue ex : Radbas::Framework::HTTPError
  ex.status
end

# A request body whose client stalls past the read timeout.
private class StalledIO < IO
  def read(slice : Bytes) : Int32
    raise IO::TimeoutError.new("Read timed out")
  end

  def write(slice : Bytes) : Nil
    raise NotImplementedError.new("write")
  end
end

describe Radbas::Framework::BodyReader do
  it "parses a body straight into a type" do
    read_input(%({"name":"John"})).name.should eq "John"
  end

  it "accepts a body of exactly max_size" do
    body = %({"name":"John"})
    read_input(body, max_size: body.bytesize.to_i64).name.should eq "John"
  end

  it "rejects malformed bodies and missing attributes with 400" do
    status_of { read_input(%({"name":)) }.should eq HTTP::Status::BAD_REQUEST
    status_of { read_input(%({"name":"John"} x)) }.should eq HTTP::Status::BAD_REQUEST
    status_of { read_input(%({"title":"x"})) }.should eq HTTP::Status::BAD_REQUEST
    status_of { read_input(%({"name":1})) }.should eq HTTP::Status::BAD_REQUEST
  end

  it "rejects a missing body with 400" do
    status_of { read_input(nil) }.should eq HTTP::Status::BAD_REQUEST
  end

  it "rejects bodies larger than max_size with 413" do
    status_of { read_input(%({"name":"#{"x" * 64}"})) }.should eq HTTP::Status::PAYLOAD_TOO_LARGE
    # the document is complete before the limit, the body is not
    status_of { read_input(%({"name":"John"}#{" " * 64})) }.should eq HTTP::Status::PAYLOAD_TOO_LARGE
  end

  it "rejects a Content-Length over max_size without reading" do
    headers = HTTP::Headers{"Content-Length" => "64"}
    status_of { read_input(StalledIO.new, headers: headers) }.should eq HTTP::Status::PAYLOAD_TOO_LARGE
  end

  it "answers a stalled body with 408 and closes the connection" do
    error = expect_raises(Radbas::Framework::HTTPError) { read_input(StalledIO.new) }
    error.status.should eq HTTP::Status::REQUEST_TIMEOUT
    error.headers["Connection"].should eq "close"
  end

  it "passes other exceptions through" do
    expect_raises(ArgumentError, "custom") do
      BodyReader.read(request("x")) { raise ArgumentError.new("custom") }
    end
  end
end
