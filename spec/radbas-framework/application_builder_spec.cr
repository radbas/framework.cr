require "../spec_helper"

describe Radbas::ApplicationBuilder do
  app = build_app do |builder|
    builder.get "/", text("index")
    builder.post "/items/:id:d", ->(context : Context) { context.response.print context.params["id"] }
    builder.put "/items/:id:d", text("put")
  end

  it "routes requests" do
    run(app, "GET", "/").body.should eq "index"
    run(app, "POST", "/items/42").body.should eq "42"
  end

  it "responds 404 for unknown paths" do
    run(app, "GET", "/missing").status.should eq HTTP::Status::NOT_FOUND
    run(app, "GET", "/items/abc").status.should eq HTTP::Status::NOT_FOUND
  end

  it "responds 405 with allowed methods" do
    response = run(app, "GET", "/items/1")
    response.status.should eq HTTP::Status::METHOD_NOT_ALLOWED
    response.headers["Allow"].should eq "POST, PUT, OPTIONS"
  end

  it "answers OPTIONS with allowed methods" do
    response = run(app, "OPTIONS", "/")
    response.status.should eq HTTP::Status::NO_CONTENT
    response.headers["Allow"].should eq "GET, HEAD, OPTIONS"
  end

  it "answers HEAD with the GET headers but no body" do
    raw = run_raw(app, "HEAD", "/")
    raw.should contain "Content-Length: 5\r\n"
    raw.should end_with "\r\n\r\n"
  end

  it "applies group middleware to all routes of the group" do
    group_app = build_app do |builder|
      builder.get "/", text("root")
      builder.group "/api" do |api|
        api.get "/a", text("a")
        api.add ->(context : Context, delegate : Radbas::Next) {
          context.response.headers["X-Group"] = "api"
          delegate.call(context)
        }
        api.group "/v1", &.get("/b", text("b"))
      end
    end
    run(group_app, "GET", "/api/a").headers["X-Group"].should eq "api"
    run(group_app, "GET", "/api/v1/b").headers["X-Group"].should eq "api"
    run(group_app, "GET", "/").headers["X-Group"]?.should be_nil
  end

  it "handles errors of global middleware" do
    error_app = build_app do |builder|
      builder.add ->(context : Context, delegate : Radbas::Next) {
        raise Radbas::HTTPError.new(:unauthorized) unless context.request.headers.has_key?("Authorization")
        delegate.call(context)
      }
      builder.get "/", text("index")
    end
    response = run(error_app, "GET", "/")
    response.status.should eq HTTP::Status::UNAUTHORIZED
    response.content_type.should eq "application/problem+json"
  end

  it "can be built multiple times" do
    builder = Radbas::ApplicationBuilder.new
    builder.get "/", text("index")
    builder.build
    run(builder.build, "GET", "/").body.should eq "index"
  end
end
