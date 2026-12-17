require "../../spec_helper"

private def record_middleware(log : Array(String), name : String) : Radbas::Framework::MiddlewareLike
  ->(context : Context, delegate : Radbas::Framework::Next) {
    log << "#{name} in"
    delegate.call(context)
    log << "#{name} out"
  }
end

private def new_context : Context
  Context.new(HTTP::Request.new("GET", "/"), HTTP::Server::Response.new(IO::Memory.new))
end

describe Radbas::Framework::Pipeline do
  it "runs middleware in order around the action" do
    log = [] of String
    middleware = [record_middleware(log, "1"), record_middleware(log, "2")]
    Radbas::Framework::Pipeline.new(middleware, ->(_context : Context) { log << "action" }).call(new_context)
    log.should eq ["1 in", "2 in", "action", "2 out", "1 out"]
  end

  it "runs the whole rest of the chain on every delegate call" do
    log = [] of String
    retry = ->(context : Context, delegate : Radbas::Framework::Next) { delegate.call(context); delegate.call(context) }
    middleware = [retry, record_middleware(log, "inner")] of Radbas::Framework::MiddlewareLike
    Radbas::Framework::Pipeline.new(middleware, ->(_context : Context) { log << "action" }).call(new_context)
    log.should eq ["inner in", "action", "inner out"] * 2
  end
end

describe Radbas::Framework::Application do
  it "runs HTTP::Handler middleware" do
    handler = HTTP::CompressHandler.new
    app = build_app do |builder|
      builder.use handler
      builder.get "/", &text("Hello World")
    end
    headers = HTTP::Headers{"Accept-Encoding" => "gzip"}
    run_raw(app, "GET", "/", headers).should contain "Content-Encoding: gzip\r\n"
    run(app, "GET", "/", headers).body.should eq "Hello World"
    # the application links its own copy
    handler.next.should be_nil
  end

  it "answers HEAD with the GET headers but no body" do
    app = build_app(&.get("/", &text("index")))
    raw = run_raw(app, "HEAD", "/")
    raw.should contain "Content-Length: 5\r\n"
    raw.should end_with "\r\n\r\n"
  end

  it "uses the given error handler" do
    app = build_app(TeapotHandler.new, &.get("/") { raise "boom" })
    run(app, "GET", "/").status.should eq HTTP::Status::IM_A_TEAPOT
  end

  it "lists the routes of the builder, frozen" do
    builder = Radbas::Framework::ApplicationBuilder.new
    builder.get "/items/:id:d", name: "item", &text("item")
    app = builder.build
    app.routes.should be builder.routes
    app.routes.map(&.to_s).should eq ["GET /items/:id:d (item)"]
    app.routes.generate("item", {id: 42}).should eq "/items/42"
    expect_raises(Radbas::Framework::FrozenError) { app.routes.add_validator("x") { true } }
  end
end

private class TeapotHandler
  include Radbas::Framework::ErrorHandler

  def call(context : Context, exception : Exception) : Nil
    context.response.status = :im_a_teapot
  end
end
