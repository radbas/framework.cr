require "../../spec_helper"

private record Greeting, name : String do
  def to_s(io : IO) : Nil
    io << "hello " << name
  end
end

# A body larger than the 32 KB response buffer.
private LARGE = "a" * 40_000

describe HTTP::Server::Response do
  describe "#json" do
    it "writes the value as JSON" do
      app = build_app(&.get("/", &.response.json({id: 1, name: "a"})))
      response = run(app, "GET", "/")
      response.status.should eq HTTP::Status::OK
      response.content_type.should eq "application/json"
      response.body.should eq %({"id":1,"name":"a"})
    end

    it "sends the content length" do
      app = build_app(&.get("/", &.response.json({id: 1})))
      response = run(app, "GET", "/")
      response.headers["Content-Length"]?.should eq %({"id":1}).bytesize.to_s
      response.headers["Transfer-Encoding"]?.should be_nil
    end

    it "sets the status" do
      app = build_app(&.post("/") { |context| context.response.json({id: 1}, status: :created) })
      run(app, "POST", "/").status.should eq HTTP::Status::CREATED
    end

    it "writes the JSON built in the block" do
      app = build_app(&.get("/") { |context| context.response.json { |json| json.object { json.field "id", 1 } } })
      response = run(app, "GET", "/")
      response.status.should eq HTTP::Status::OK
      response.content_type.should eq "application/json"
      response.body.should eq %({"id":1})
    end

    it "sends the content length for a built body" do
      app = build_app(&.get("/") { |context| context.response.json { |json| json.object { json.field "id", 1 } } })
      response = run(app, "GET", "/")
      response.headers["Content-Length"]?.should eq %({"id":1}).bytesize.to_s
      response.headers["Transfer-Encoding"]?.should be_nil
    end

    it "sets the status for a built body" do
      app = build_app(&.post("/") { |context| context.response.json(status: :created, &.object { }) })
      run(app, "POST", "/").status.should eq HTTP::Status::CREATED
    end

    it "streams a body larger than the buffer chunked" do
      app = build_app(&.get("/", &.response.json([LARGE])))
      response = run(app, "GET", "/")
      response.headers["Transfer-Encoding"]?.should eq "chunked"
      response.headers["Content-Length"]?.should be_nil
      response.body.should eq [LARGE].to_json
    end

    it "streams chunked when the response is flushed while building" do
      app = build_app do |builder|
        builder.get "/" do |context|
          context.response.json do |json|
            json.array do
              json.scalar 1
              context.response.flush
              json.scalar 2
            end
          end
        end
      end
      response = run(app, "GET", "/")
      response.headers["Transfer-Encoding"]?.should eq "chunked"
      response.headers["Content-Length"]?.should be_nil
      response.body.should eq "[1,2]"
    end
  end

  describe "#text" do
    it "writes plain text with the status" do
      app = build_app(&.get("/", &.response.text("gone", status: :gone)))
      response = run(app, "GET", "/")
      response.status.should eq HTTP::Status::GONE
      response.headers["Content-Type"].should eq "text/plain; charset=utf-8"
      response.body.should eq "gone"
    end

    it "sends the content length" do
      app = build_app(&.get("/", &.response.text("gone")))
      response = run(app, "GET", "/")
      response.headers["Content-Length"]?.should eq "4"
      response.headers["Transfer-Encoding"]?.should be_nil
    end

    it "writes any object with to_s(io)" do
      app = build_app(&.get("/", &.response.text(Greeting.new("bob"))))
      run(app, "GET", "/").body.should eq "hello bob"
    end

    it "writes the text written in the block with the status" do
      app = build_app(&.get("/") { |context| context.response.text(status: :accepted) { |io| io << "a" << "b" } })
      response = run(app, "GET", "/")
      response.status.should eq HTTP::Status::ACCEPTED
      response.headers["Content-Type"].should eq "text/plain; charset=utf-8"
      response.headers["Content-Length"]?.should eq "2"
      response.body.should eq "ab"
    end

    it "streams chunked when the block flushes" do
      app = build_app do |builder|
        builder.get "/" do |context|
          context.response.text do |io|
            io << "a"
            io.flush
            io << "b"
          end
        end
      end
      response = run(app, "GET", "/")
      response.headers["Transfer-Encoding"]?.should eq "chunked"
      response.headers["Content-Length"]?.should be_nil
      response.body.should eq "ab"
    end
  end

  describe "#html" do
    it "writes HTML" do
      app = build_app(&.get("/", &.response.html("<p>hi</p>")))
      response = run(app, "GET", "/")
      response.headers["Content-Type"].should eq "text/html; charset=utf-8"
      response.body.should eq "<p>hi</p>"
    end

    it "sends the content length" do
      app = build_app(&.get("/", &.response.html("<p>hi</p>")))
      response = run(app, "GET", "/")
      response.headers["Content-Length"]?.should eq "<p>hi</p>".bytesize.to_s
      response.headers["Transfer-Encoding"]?.should be_nil
    end

    it "writes any object with to_s(io)" do
      app = build_app(&.get("/", &.response.html(Greeting.new("bob"))))
      response = run(app, "GET", "/")
      response.headers["Content-Type"].should eq "text/html; charset=utf-8"
      response.body.should eq "hello bob"
    end

    it "writes the HTML written in the block with the status" do
      app = build_app(&.get("/") { |context| context.response.html(status: :accepted) { |io| io << "<p>" << "hi</p>" } })
      response = run(app, "GET", "/")
      response.status.should eq HTTP::Status::ACCEPTED
      response.headers["Content-Type"].should eq "text/html; charset=utf-8"
      response.headers["Content-Length"]?.should eq "<p>hi</p>".bytesize.to_s
      response.body.should eq "<p>hi</p>"
    end
  end

  it "drops the body of HEAD requests, but keeps the length" do
    app = build_app(&.get("/", &.response.json({id: 1})))
    response = run(app, "HEAD", "/")
    response.headers["Content-Type"].should eq "application/json"
    response.headers["Content-Length"].should eq %({"id":1}).bytesize.to_s
    response.body.should be_empty
  end
end
