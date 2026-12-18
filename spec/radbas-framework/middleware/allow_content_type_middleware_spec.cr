require "../../spec_helper"

private def allow_app : Radbas::Framework::Application
  build_app do |builder|
    builder.use Radbas::Framework::AllowContentTypeMiddleware.new("application/json", " Application/Merge-Patch+JSON ")
    builder.use { |context, _delegate| context.response.print "ok" }
  end
end

private def post(headers : HTTP::Headers, body : String? = "{}") : HTTP::Client::Response
  run(allow_app, "POST", "/", headers, body)
end

describe Radbas::Framework::AllowContentTypeMiddleware do
  it "passes listed media types, with parameters and in any case" do
    post(HTTP::Headers{"Content-Type" => "application/json"}).body.should eq "ok"
    post(HTTP::Headers{"Content-Type" => "APPLICATION/JSON; charset=utf-8"}).body.should eq "ok"
    post(HTTP::Headers{"Content-Type" => "application/merge-patch+json"}).body.should eq "ok"
  end

  it "rejects other, missing and malformed media types with 415 and Accept" do
    [
      HTTP::Headers{"Content-Type" => "text/plain"},
      HTTP::Headers{"Content-Type" => "application/problem+json"},
      HTTP::Headers.new,
      HTTP::Headers{"Content-Type" => "application/json; charset"},
    ].each do |headers|
      response = post(headers)
      response.status.should eq HTTP::Status::UNSUPPORTED_MEDIA_TYPE
      response.headers["Accept"].should eq "application/json, application/merge-patch+json"
      response.content_type.should eq "application/problem+json"
    end
  end

  it "passes requests without a body" do
    post(HTTP::Headers.new, nil).body.should eq "ok"
    post(HTTP::Headers{"Content-Type" => "text/plain", "Content-Length" => "0"}, "").body.should eq "ok"
  end
end
