require "../../spec_helper"

private def slash_app(trailing_slash = false) : Radbas::Framework::Application
  build_app do |builder|
    builder.add Radbas::Framework::TrailingSlashMiddleware.new(trailing_slash: trailing_slash)
    builder.add { |context, _delegate| context.response.print "ok" }
  end
end

describe Radbas::Framework::TrailingSlashMiddleware do
  it "removes the trailing slash, keeping query and encoding" do
    response = run(slash_app, "POST", "/caf%C3%A9//?a=1&b=%20")
    response.status.should eq HTTP::Status::PERMANENT_REDIRECT
    response.headers["Location"].should eq "/caf%C3%A9?a=1&b=%20"
  end

  it "adds a trailing slash" do
    run(slash_app(true), "GET", "/a").headers["Location"].should eq "/a/"
  end

  it "passes matching paths" do
    run(slash_app, "GET", "/a").body.should eq "ok"
    run(slash_app, "GET", "/").body.should eq "ok"
    run(slash_app(true), "GET", "/a/").body.should eq "ok"
  end

  it "redirects slashes only to the root" do
    run(slash_app, "GET", "///").headers["Location"].should eq "/"
  end
end
