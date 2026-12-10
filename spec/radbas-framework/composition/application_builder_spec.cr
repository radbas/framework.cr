require "../../spec_helper"

private class ShowItem
  include Radbas::Framework::Action

  def call(context : Context) : Nil
    context.response.print "item #{context.params["id"]}"
  end
end

describe Radbas::Framework::ApplicationBuilder do
  app = build_app do |builder|
    builder.get "/", &.response.print("index")
    builder.post "/items/:id:d", ShowItem.new
    builder.put "/items/:id:d", &text("put")
  end

  it "routes requests to blocks and actions" do
    run(app, "GET", "/").body.should eq "index"
    run(app, "POST", "/items/42").body.should eq "item 42"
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

  it "maps several methods" do
    multi = build_app(&.map(%w[GET POST], "/", &text("multi")))
    run(multi, "POST", "/").body.should eq "multi"
  end

  it "applies group middleware to all routes and subgroups, wherever added" do
    group_app = build_app do |builder|
      builder.get "/", &text("root")
      builder.group "/api" do |api|
        api.get "/a", &text("a")
        api.group "/v1", &.get("/b", &text("b"))
        api.add do |context, delegate|
          context.response.headers.add("X-Group", "api")
          delegate.call(context)
        end
      end
    end
    run(group_app, "GET", "/api/a").headers["X-Group"].should eq "api"
    run(group_app, "GET", "/api/v1/b").headers["X-Group"].should eq "api"
    run(group_app, "GET", "/").headers["X-Group"]?.should be_nil
  end

  it "runs group middleware of parents first" do
    group_app = build_app do |builder|
      builder.group "/a" do |a|
        a.group "/b" do |b|
          b.get "/", &text("")
          b.add { |context, delegate| context.response.print "inner "; delegate.call(context) }
        end
        a.add { |context, delegate| context.response.print "outer "; delegate.call(context) }
      end
    end
    run(group_app, "GET", "/a/b/").body.should eq "outer inner "
  end

  it "runs global middleware for every request" do
    global_app = build_app do |builder|
      builder.add do |context, delegate|
        raise Radbas::Framework::HTTPError.new(:unauthorized) unless context.request.headers.has_key?("Authorization")
        delegate.call(context)
      end
      builder.get "/", &text("index")
    end
    response = run(global_app, "GET", "/")
    response.status.should eq HTTP::Status::UNAUTHORIZED
    response.content_type.should eq "application/problem+json"
    run(global_app, "GET", "/missing").status.should eq HTTP::Status::UNAUTHORIZED
  end

  it "builds named routes" do
    builder = Radbas::Framework::ApplicationBuilder.new
    builder.group "/items", &.get("/:id:d", ShowItem.new, name: "item")
    builder.router.build("item", {id: 42}).should eq "/items/42"
    builder.build.router.should be builder.router
  end

  it "lists routes with their actions" do
    action = ShowItem.new
    block = text("index")
    builder = Radbas::Framework::ApplicationBuilder.new
    builder.get "/", &block
    builder.group "/api" do |api|
      api.group "/v1" do |v1|
        v1.map %w[GET PUT], "/items/:id:d", action, name: "item"
        v1.sse("/events") { }
      end
    end

    routes = builder.router.routes
    routes.map { |route| {route.method, route.path, route.name} }.should eq [
      {"GET", "/", nil},
      {"GET", "/api/v1/items/:id:d", "item"},
      {"PUT", "/api/v1/items/:id:d", "item"},
      {"GET", "/api/v1/events", nil},
    ]
    routes[0].handler.action.should eq block
    routes[1].handler.action.should eq action
    routes[3].handler.action.should be_a Radbas::Framework::ServerSentEvents::Action
  end

  it "can be built multiple times" do
    builder = Radbas::Framework::ApplicationBuilder.new
    builder.get "/", &text("index")
    builder.build
    run(builder.build, "GET", "/").body.should eq "index"
  end
end
