require "../spec_helper"

private def error_app(exception : Exception, show_details = false, &before : Context ->) : Radbas::Application
  handler = Radbas::CommonErrorHandler.new(Log.for("spec"), show_details)
  action = ->(context : Context) do
    before.call(context)
    raise exception
  end
  Radbas::Application.new([Radbas::ErrorHandlerMiddleware.new(handler)] of Radbas::MiddlewareLike, action)
end

private def error_app(exception : Exception, show_details = false) : Radbas::Application
  error_app(exception, show_details) { }
end

describe Radbas::CommonErrorHandler do
  it "responds with the HTTP error" do
    error = Radbas::HTTPError.new(:unauthorized, headers: HTTP::Headers{"WWW-Authenticate" => "Bearer"})
    response = run(error_app(error), "GET", "/")
    response.status.should eq HTTP::Status::UNAUTHORIZED
    response.headers["WWW-Authenticate"].should eq "Bearer"
    JSON.parse(response.body).should eq JSON.parse(%({"status":401,"message":"Unauthorized","details":null}))
  end

  it "hides the message of other errors" do
    response = run(error_app(Exception.new("secret")), "GET", "/")
    response.status.should eq HTTP::Status::INTERNAL_SERVER_ERROR
    JSON.parse(response.body)["message"].should eq "Internal Server Error"
  end

  it "shows details if enabled" do
    body = JSON.parse(run(error_app(Exception.new("secret"), true), "GET", "/").body)
    body["message"].should eq "secret"
    body["details"].as_a.should_not be_empty
  end

  it "replaces the partial response, but keeps CORS headers" do
    app = error_app(Radbas::HTTPError.new(:conflict)) do |context|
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

  it "sends no body for HEAD" do
    run_raw(error_app(Radbas::HTTPError.new(:not_found)), "HEAD", "/").should end_with "\r\n\r\n"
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
