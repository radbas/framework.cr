require "../spec_helper"

describe Radbas::Application do
  it "calls the next handler without action" do
    response = run(Radbas::Application.new, "GET", "/")
    response.status.should eq HTTP::Status::NOT_FOUND
  end

  it "calls the action" do
    app = Radbas::Application.new([] of Radbas::MiddlewareLike, text("Hello World"))
    response = run(app, "GET", "/")
    response.status.should eq HTTP::Status::OK
    response.body.should eq "Hello World"
  end

  it "runs middleware in order around the action" do
    middleware = [
      ->(context : Context, delegate : Radbas::Next) {
        context.response.print "1 "
        delegate.call(context)
        context.response.print "4"
      },
      ->(context : Context, delegate : Radbas::Next) {
        context.response.print "2 "
        delegate.call(context)
        context.response.print "3 "
      },
    ] of Radbas::MiddlewareLike
    app = Radbas::Application.new(middleware, text("A "))
    run(app, "GET", "/").body.should eq "1 2 A 3 4"
  end

  it "runs HTTP::Handler middleware" do
    handler = HTTP::CompressHandler.new
    app = build_app do |builder|
      builder.add handler
      builder.get "/", text("Hello World")
    end
    headers = HTTP::Headers{"Accept-Encoding" => "gzip"}
    run_raw(app, "GET", "/", headers).should contain "Content-Encoding: gzip\r\n"
    run(app, "GET", "/", headers).body.should eq "Hello World"
    # every request runs its own copy
    handler.next.should be_nil
  end
end
