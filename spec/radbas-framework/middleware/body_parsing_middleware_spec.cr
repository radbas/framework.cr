require "../../spec_helper"

private def parsing_app(max_size = 1024_i64, &action : Context ->) : Radbas::Application
  middleware = [
    Radbas::ErrorHandlerMiddleware.new(Radbas::CommonErrorHandler.new(Log.for("spec"))),
    Radbas::BodyParsingMiddleware.new(max_size),
  ] of Radbas::MiddlewareLike
  Radbas::Application.new(middleware, ->(context : Context) { action.call(context) })
end

private def content_type(type = "application/json") : HTTP::Headers
  HTTP::Headers{"Content-Type" => type}
end

describe Radbas::BodyParsingMiddleware do
  it "parses JSON" do
    app = parsing_app { |context| context.response.print context.body.as(JSON::Any)["a"] }
    run(app, "POST", "/", content_type, %({"a":1})).body.should eq "1"
    run(app, "POST", "/", content_type("application/merge-patch+json; charset=utf-8"), %({"a":2})).body.should eq "2"
  end

  it "parses URL encoded forms" do
    app = parsing_app { |context| context.response.print context.body.as(URI::Params)["a"] }
    run(app, "POST", "/", content_type("application/x-www-form-urlencoded"), "a=b+c").body.should eq "b c"
  end

  it "parses multipart forms and deletes uploads afterwards" do
    path = ""
    app = parsing_app do |context|
      file = context.files["file"]
      path = file.path
      context.response.print "#{context.body.as(URI::Params)["name"]} #{File.read(path)}"
    end
    io = IO::Memory.new
    HTTP::FormData.build(io, "boundary") do |form|
      form.field("name", "value")
      form.file("file", IO::Memory.new("content"), HTTP::FormData::FileMetadata.new(filename: "a.txt"))
    end
    response = run(app, "POST", "/", content_type(%(multipart/form-data; boundary="boundary")), io.to_s)
    response.body.should eq "value content"
    File.exists?(path).should be_false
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
