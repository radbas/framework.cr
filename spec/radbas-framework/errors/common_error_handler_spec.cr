require "../../spec_helper"

private def error_app(exception : Exception, show_details = false, &before : Context ->) : Radbas::Framework::Application
  build_app(spec_error_handler(show_details)) do |builder|
    builder.use do |context, _delegate|
      before.call(context)
      raise exception
    end
  end
end

private def error_app(exception : Exception, show_details = false) : Radbas::Framework::Application
  error_app(exception, show_details) { }
end

private class ExtendedError < Radbas::Framework::HTTPError
  def initialize
    super(:unprocessable_entity, "invalid input")
  end

  def write_extensions(json : JSON::Builder) : Nil
    json.field("errors") { [{pointer: "#/total"}].to_json(json) }
  end
end

describe Radbas::Framework::CommonErrorHandler do
  it "responds with the HTTP error" do
    error = Radbas::Framework::HTTPError.new(:unauthorized, headers: HTTP::Headers{"WWW-Authenticate" => "Bearer"})
    response = run(error_app(error), "GET", "/")
    response.status.should eq HTTP::Status::UNAUTHORIZED
    response.headers["WWW-Authenticate"].should eq "Bearer"
    JSON.parse(response.body).should eq JSON.parse(%({"type":"about:blank","title":"Unauthorized","status":401,"instance":"/"}))
  end

  it "responds as application/problem+json" do
    response = run(error_app(Radbas::Framework::HTTPError.new(:not_found)), "GET", "/")
    response.content_type.should eq "application/problem+json"
  end

  it "writes a given message as detail" do
    body = JSON.parse(run(error_app(Radbas::Framework::HTTPError.new(:not_found, "no collection named orders")), "GET", "/").body)
    body["title"].should eq "Not Found"
    body["detail"].should eq "no collection named orders"
  end

  it "writes a custom type and title" do
    error = Radbas::Framework::HTTPError.new(:forbidden, type: "https://example.com/probs/out-of-credit", title: "Out of credit")
    body = JSON.parse(run(error_app(error), "GET", "/").body)
    body["type"].should eq "https://example.com/probs/out-of-credit"
    body["title"].should eq "Out of credit"
    body["status"].should eq 403
  end

  it "requires a type for a title" do
    expect_raises(ArgumentError) { Radbas::Framework::HTTPError.new(:forbidden, title: "Out of credit") }
  end

  it "writes extension members next to the standard members" do
    body = JSON.parse(run(error_app(ExtendedError.new), "GET", "/").body)
    body.should eq JSON.parse(<<-JSON)
      {
        "type": "about:blank",
        "title": "Unprocessable Entity",
        "status": 422,
        "detail": "invalid input",
        "instance": "/",
        "errors": [{"pointer": "#/total"}]
      }
      JSON
  end

  it "leaves the query string out of instance" do
    body = JSON.parse(run(error_app(Radbas::Framework::HTTPError.new(:not_found)), "GET", "/a?token=x").body)
    body["instance"].should eq "/a"
  end

  it "hides the message of other errors" do
    response = run(error_app(Exception.new("secret")), "GET", "/")
    response.status.should eq HTTP::Status::INTERNAL_SERVER_ERROR
    body = JSON.parse(response.body)
    body["title"].should eq "Internal Server Error"
    body["detail"]?.should be_nil
    body["exception"]?.should be_nil
    body["backtrace"]?.should be_nil
  end

  it "shows details if enabled" do
    body = JSON.parse(run(error_app(Exception.new("secret"), true), "GET", "/").body)
    body["detail"].should eq "secret"
    body["exception"].should eq "Exception"
    body["backtrace"].as_a.should_not be_empty
  end

  it "replaces the partial response, but keeps CORS headers" do
    app = error_app(Radbas::Framework::HTTPError.new(:conflict)) do |context|
      context.response.headers["Access-Control-Allow-Origin"] = "*"
      context.response.headers["X-Partial"] = "1"
      context.response.print "partial"
    end
    response = run(app, "GET", "/")
    response.status.should eq HTTP::Status::CONFLICT
    response.headers["Access-Control-Allow-Origin"].should eq "*"
    response.headers["X-Partial"]?.should be_nil
    response.body.should_not contain "partial"
  end

  it "forbids caching server errors" do
    cache_control = ->(error : Exception) { run(error_app(error), "GET", "/").headers["Cache-Control"]? }
    cache_control.call(Exception.new).should eq "no-store"
    cache_control.call(Radbas::Framework::HTTPError.new(:service_unavailable)).should eq "no-store"
    cache_control.call(Radbas::Framework::HTTPError.new(:not_found)).should be_nil
  end

  it "sends no body for HEAD, but its length" do
    app = error_app(Radbas::Framework::HTTPError.new(:not_found))
    head = run_raw(app, "HEAD", "/")
    head.should end_with "\r\n\r\n"
    head.should contain "Content-Length: #{run(app, "GET", "/").body.bytesize}\r\n"
  end

  it "leaves responses alone that were already sent" do
    app = error_app(Exception.new) do |context|
      context.response.print "streamed"
      context.response.flush
    end
    response = run(app, "GET", "/")
    response.status.should eq HTTP::Status::OK
    response.body.should eq "streamed"
  end
end
