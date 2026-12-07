require "../../spec_helper"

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
  end

  it "drops the body of HEAD requests, but keeps the length" do
    app = build_app(&.get("/", &.response.json({id: 1})))
    response = run(app, "HEAD", "/")
    response.headers["Content-Type"].should eq "application/json"
    response.headers["Content-Length"].should eq %({"id":1}).bytesize.to_s
    response.body.should be_empty
  end
end
