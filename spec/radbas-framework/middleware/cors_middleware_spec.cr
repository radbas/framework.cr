require "../../spec_helper"

describe Radbas::CORSMiddleware do
  app = build_app do |builder|
    builder.add Radbas::CORSMiddleware.new(origin: "https://example.com", credentials: true, expose_headers: "X-Total")
    builder.get "/", text("ok")
  end

  it "adds CORS headers" do
    response = run(app, "GET", "/", HTTP::Headers{"Origin" => "https://example.com"})
    response.body.should eq "ok"
    response.headers["Access-Control-Allow-Origin"].should eq "https://example.com"
    response.headers["Access-Control-Allow-Credentials"].should eq "true"
    response.headers["Access-Control-Expose-Headers"].should eq "X-Total"
  end

  it "answers preflight requests" do
    headers = HTTP::Headers{"Origin" => "https://example.com", "Access-Control-Request-Method" => "PUT"}
    response = run(app, "OPTIONS", "/", headers)
    response.status.should eq HTTP::Status::NO_CONTENT
    response.headers["Access-Control-Allow-Methods"].should contain "PUT"
    response.headers["Access-Control-Max-Age"].should eq "86400"
  end

  it "keeps CORS headers on errors" do
    response = run(app, "GET", "/missing")
    response.status.should eq HTTP::Status::NOT_FOUND
    response.headers["Access-Control-Allow-Origin"].should eq "https://example.com"
  end
end
