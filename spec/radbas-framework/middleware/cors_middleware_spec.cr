require "../../spec_helper"

private ORIGIN = "https://example.com"

describe Radbas::Framework::CORSMiddleware do
  app = build_app do |builder|
    builder.add Radbas::Framework::CORSMiddleware.new(
      origins: ["HTTPS://Example.com", "https://other.example.com"],
      credentials: true,
      expose_headers: ["X-Total", "X-Page"],
    )
    builder.get "/", &text("ok")
  end

  it "adds CORS headers for allowed origins" do
    response = run(app, "GET", "/", HTTP::Headers{"Origin" => ORIGIN})
    response.body.should eq "ok"
    response.headers["Access-Control-Allow-Origin"].should eq ORIGIN
    response.headers["Access-Control-Allow-Credentials"].should eq "true"
    response.headers["Access-Control-Expose-Headers"].should eq "X-Total, X-Page"
    response.headers["Vary"].should eq "Origin"
  end

  it "adds no CORS headers for other origins" do
    response = run(app, "GET", "/", HTTP::Headers{"Origin" => "https://evil.example.com"})
    response.body.should eq "ok"
    response.headers["Access-Control-Allow-Origin"]?.should be_nil
    response.headers["Vary"].should eq "Origin"
  end

  it "allows any origin" do
    any = build_app do |builder|
      builder.add Radbas::Framework::CORSMiddleware.new
      builder.get "/", &text("ok")
    end
    response = run(any, "GET", "/")
    response.headers["Access-Control-Allow-Origin"].should eq "*"
    response.headers["Vary"]?.should be_nil
  end

  it "rejects credentials for any origin" do
    expect_raises(ArgumentError) { Radbas::Framework::CORSMiddleware.new(credentials: true) }
  end

  it "answers preflight requests" do
    headers = HTTP::Headers{"Origin" => ORIGIN, "Access-Control-Request-Method" => "PUT"}
    response = run(app, "OPTIONS", "/", headers)
    response.status.should eq HTTP::Status::NO_CONTENT
    response.headers["Access-Control-Allow-Methods"].should eq "GET, HEAD, POST, PUT, PATCH, DELETE"
    response.headers["Access-Control-Max-Age"].should eq "86400"
  end

  it "sends back the requested headers for *" do
    headers = HTTP::Headers{
      "Origin"                         => ORIGIN,
      "Access-Control-Request-Method"  => "POST",
      "Access-Control-Request-Headers" => "authorization, content-type",
    }
    response = run(app, "OPTIONS", "/", headers)
    response.headers["Access-Control-Allow-Headers"].should eq "authorization, content-type"
    response.headers.get("Vary").should eq ["Origin", "Access-Control-Request-Headers"]
  end

  it "sends listed headers as given" do
    listed = build_app do |builder|
      builder.add Radbas::Framework::CORSMiddleware.new(headers: ["Content-Type"], methods: ["*"])
      builder.get "/", &text("ok")
    end
    headers = HTTP::Headers{"Origin" => ORIGIN, "Access-Control-Request-Method" => "PURGE", "Access-Control-Request-Headers" => "x-other"}
    response = run(listed, "OPTIONS", "/", headers)
    response.headers["Access-Control-Allow-Headers"].should eq "Content-Type"
    response.headers["Access-Control-Allow-Methods"].should eq "PURGE"
  end

  it "rejects configurations browsers would refuse" do
    expect_raises(ArgumentError) { Radbas::Framework::CORSMiddleware.new(origins: [ORIGIN], credentials: true, expose_headers: ["*"]) }
    ["https://example.com/", "null", "example.com", "https://example.com?a", ""].each do |origin|
      expect_raises(ArgumentError) { Radbas::Framework::CORSMiddleware.new(origins: [origin]) }
    end
  end

  it "keeps CORS headers on errors" do
    response = run(app, "GET", "/missing", HTTP::Headers{"Origin" => ORIGIN})
    response.status.should eq HTTP::Status::NOT_FOUND
    response.headers["Access-Control-Allow-Origin"].should eq ORIGIN
  end
end
