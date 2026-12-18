require "../../spec_helper"

private def parsing_app(max_size = 1024_i64, &action : Context ->) : Radbas::Framework::Application
  build_app do |builder|
    builder.use Radbas::Framework::BodyParsingMiddleware.new(max_size: max_size)
    builder.use { |context, _delegate| action.call(context) }
  end
end

private def content_type(type = "application/json") : HTTP::Headers
  HTTP::Headers{"Content-Type" => type}
end

# A request body whose connection breaks after *size* bytes.
private class BrokenIO < IO
  def initialize(data : String, @size : Int32)
    @io = IO::Memory.new(data)
  end

  def read(slice : Bytes) : Int32
    raise IO::Error.new("Connection reset") if @io.pos >= @size
    @io.read(slice[0, Math.min(slice.size, @size - @io.pos)])
  end

  def write(slice : Bytes) : Nil
    raise NotImplementedError.new("write")
  end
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

private def tempfile_count : Int32
  Dir.children(Dir.tempdir).count(&.starts_with?("upload-"))
end

describe Radbas::Framework::BodyParsingMiddleware do
  it "parses JSON" do
    app = parsing_app { |context| context.response.print context.json.try(&.["a"]) }
    run(app, "POST", "/", content_type, %({"a":1})).body.should eq "1"
    run(app, "POST", "/", content_type("application/merge-patch+json; charset=utf-8"), %({"a":2})).body.should eq "2"
  end

  it "parses URL encoded forms" do
    app = parsing_app { |context| context.response.print context.form.try(&.["a"]) }
    run(app, "POST", "/", content_type("application/x-www-form-urlencoded"), "a=b+c").body.should eq "b c"
  end

  it "parses multipart forms and deletes uploads afterwards" do
    path = ""
    app = parsing_app do |context|
      file = context.files["file"]
      path = file.path
      context.response.print "#{context.form.try(&.["name"])} #{File.read(path)}"
      context.response.print " #{file.filename} #{file.content_type} #{file.size}"
    end
    io = IO::Memory.new
    HTTP::FormData.build(io, "boundary") do |form|
      form.field("name", "value")
      metadata = HTTP::FormData::FileMetadata.new(filename: "a.txt")
      form.file("file", IO::Memory.new("content"), metadata, HTTP::Headers{"Content-Type" => "text/plain"})
    end
    response = run(app, "POST", "/", content_type(%(multipart/form-data; boundary="boundary")), io.to_s)
    response.body.should eq "value content a.txt text/plain 7"
    File.exists?(path).should be_false
  end

  it "keeps several files of a field" do
    names = [] of String
    paths = [] of String
    app = parsing_app do |context|
      files = context.files.fetch_all("photos")
      names = files.map(&.filename)
      paths = files.map(&.path)
      context.response.print context.files["photos"].filename
    end
    io = IO::Memory.new
    HTTP::FormData.build(io, "boundary") do |form|
      %w[a.jpg b.jpg].each do |filename|
        form.file("photos", IO::Memory.new(filename), HTTP::FormData::FileMetadata.new(filename: filename))
      end
    end
    run(app, "POST", "/", content_type(%(multipart/form-data; boundary="boundary")), io.to_s).body.should eq "a.jpg"
    names.should eq ["a.jpg", "b.jpg"]
    paths.none? { |path| File.exists?(path) }.should be_true
  end

  it "deletes the uploads of a rejected body" do
    before = tempfile_count
    app = parsing_app(512) { }
    io = IO::Memory.new
    HTTP::FormData.build(io, "boundary") do |form|
      form.file("file", IO::Memory.new("x" * 4096), HTTP::FormData::FileMetadata.new(filename: "big.bin"))
    end
    response = run(app, "POST", "/", content_type(%(multipart/form-data; boundary="boundary")), io.to_s)
    response.status.should eq HTTP::Status::PAYLOAD_TOO_LARGE
    tempfile_count.should eq before
  end

  it "deletes the uploads of a broken connection" do
    before = tempfile_count
    io = IO::Memory.new
    HTTP::FormData.build(io, "boundary") do |form|
      form.file("file", IO::Memory.new("x" * 4096), HTTP::FormData::FileMetadata.new(filename: "big.bin"))
    end
    headers = content_type(%(multipart/form-data; boundary="boundary"))
    request = HTTP::Request.new("POST", "/", headers, BrokenIO.new(io.to_s, 1024))
    context = Context.new(request, HTTP::Server::Response.new(IO::Memory.new))
    expect_raises(IO::Error) do
      Radbas::Framework::BodyParsingMiddleware.new.call(context, ->(_context : Context) { })
    end
    tempfile_count.should eq before
  end

  it "answers a stalled body with 408 and closes the connection" do
    app = parsing_app { }
    request = HTTP::Request.new("POST", "/", content_type, StalledIO.new)
    io = IO::Memory.new
    response = HTTP::Server::Response.new(io)
    app.call(Context.new(request, response))
    response.close
    client = HTTP::Client::Response.from_io(io.rewind)
    client.status.should eq HTTP::Status::REQUEST_TIMEOUT
    client.headers["Connection"].should eq "close"
  end

  it "rejects malformed bodies" do
    app = parsing_app { }
    run(app, "POST", "/", content_type, "{").status.should eq HTTP::Status::BAD_REQUEST
    run(app, "POST", "/", content_type("multipart/form-data"), "x").status.should eq HTTP::Status::BAD_REQUEST
    run(app, "POST", "/", content_type("application/json; charset"), "{}").status.should eq HTTP::Status::BAD_REQUEST
  end

  it "leaves other bodies to the action" do
    app = parsing_app { |context| context.response.print context.request.body.try(&.gets_to_end) }
    run(app, "POST", "/", content_type("text/plain"), "text").body.should eq "text"
  end

  it "rejects bodies larger than max_size" do
    app = parsing_app(4) { }
    run(app, "POST", "/", content_type, "[1,2]").status.should eq HTTP::Status::PAYLOAD_TOO_LARGE
    headers = content_type.tap(&.["Content-Length"] = "5")
    run(app, "POST", "/", headers, "[1,2]").status.should eq HTTP::Status::PAYLOAD_TOO_LARGE
    run(app, "POST", "/", content_type, "[12]").status.should eq HTTP::Status::OK
  end
end
