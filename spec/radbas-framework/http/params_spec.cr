require "../../spec_helper"
require "uuid"

private def params_app(&action : Context ->) : Radbas::Framework::Application
  build_app do |builder|
    builder.get "/items/:id", &action
    builder.get "/", &action
  end
end

describe Radbas::Framework::Params do
  it "returns params as strings" do
    app = params_app do |context|
      params = context.params
      context.response.print "#{params["id"]} #{params["id"]?} #{params["x"]?.inspect} #{params.has_key?("id")} "
      context.response.print "#{params.size} #{params.to_a} #{params.to_h}"
    end
    run(app, "GET", "/items/a%20b").body.should eq %(a b a b nil true 1 [{"id", "a b"}] {"id" => "a b"})
  end

  it "is empty for a route without params" do
    app = params_app do |context|
      params = context.params
      context.response.print "#{params.empty?} #{params["id"]?.inspect} #{params["id", Int32]?.inspect}"
    end
    run(app, "GET", "/").body.should eq "true nil nil"
  end

  it "raises KeyError for a param the route doesn't have" do
    expect_raises(KeyError, %(Missing route param: "id")) { Radbas::Framework::Params.new["id"] }
    expect_raises(KeyError) { Radbas::Framework::Params.new["id", Int64] }
  end

  it "converts params" do
    app = params_app do |context|
      params = context.params
      context.response.print "#{params["id", Int64] + 1} #{params["id", Float64]} #{params["id", String]}"
    end
    run(app, "GET", "/items/41").body.should eq "42 41.0 41"

    id = UUID.random
    app = params_app { |context| context.response.print context.params["id", UUID] == id }
    run(app, "GET", "/items/#{id}").body.should eq "true"
  end

  it "answers params that do not convert with 404" do
    app = params_app { |context| context.response.print context.params["id", Int64] }
    run(app, "GET", "/items/abc").status.should eq HTTP::Status::NOT_FOUND
    run(app, "GET", "/items/99999999999999999999999").status.should eq HTTP::Status::NOT_FOUND
    app = params_app { |context| context.response.print context.params["id", UUID]? }
    run(app, "GET", "/items/abc").status.should eq HTTP::Status::NOT_FOUND
  end
end
