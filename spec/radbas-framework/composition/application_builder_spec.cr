require "../../spec_helper"

private class ShowItem
  include Radbas::Framework::Action

  def call(context : Context) : Nil
    context.response.print "item #{context.params["id"]}"
  end
end

private class PrintHandler
  include HTTP::Handler

  def call(context : Context) : Nil
    context.response.print "handler "
    call_next(context)
  end
end

private class PrintMiddleware
  include Radbas::Framework::Middleware

  def initialize(@name : String)
  end

  def call(context : Context, delegate : Radbas::Framework::Next) : Nil
    context.response.print "#{@name} "
    delegate.call(context)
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
        api.use do |context, delegate|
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
          b.use { |context, delegate| context.response.print "inner "; delegate.call(context) }
        end
        a.use { |context, delegate| context.response.print "outer "; delegate.call(context) }
      end
    end
    run(group_app, "GET", "/a/b/").body.should eq "outer inner "
  end

  it "returns the group, e.g. to add middleware" do
    group_app = build_app do |builder|
      builder.group("/a", &.get("/", &text("a"))).use PrintMiddleware.new("group")
      builder.get "/", &text("root")
    end
    run(group_app, "GET", "/a/").body.should eq "group a"
    run(group_app, "GET", "/").body.should eq "root"
  end

  it "runs route middleware only for its route" do
    route_app = build_app do |builder|
      builder.post("/", &text("post")).use PrintMiddleware.new("route")
      builder.get "/", &text("get")
    end
    run(route_app, "POST", "/").body.should eq "route post"
    run(route_app, "GET", "/").body.should eq "get"
  end

  it "runs route middleware in order, after the one of the groups" do
    route_app = build_app do |builder|
      builder.group "/a" do |a|
        route = a.get("/", &text("action")).use(PrintMiddleware.new("first")).use(PrintHandler.new)
        route.use { |context, delegate| context.response.print "block "; delegate.call(context) }
        a.use PrintMiddleware.new("group")
      end
      builder.use PrintMiddleware.new("global")
    end
    run(route_app, "GET", "/a/").body.should eq "global group first handler block action"
  end

  it "runs route middleware for all methods of the route" do
    route_app = build_app(&.map(%w[GET POST], "/", &text("multi")).use(PrintMiddleware.new("route")))
    run(route_app, "GET", "/").body.should eq "route multi"
    run(route_app, "POST", "/").body.should eq "route multi"
  end

  it "adds middleware to event streams and websockets" do
    deny = ->(_context : Context, _delegate : Radbas::Framework::Next) { raise Radbas::Framework::HTTPError.new(:forbidden) }
    route_app = build_app do |builder|
      builder.sse("/events") { }.use(&deny)
      builder.ws("/socket") { }.use(&deny)
    end
    run(route_app, "GET", "/events").status.should eq HTTP::Status::FORBIDDEN
    run(route_app, "GET", "/socket").status.should eq HTTP::Status::FORBIDDEN
  end

  it "runs global middleware for every request" do
    global_app = build_app do |builder|
      builder.use do |context, delegate|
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

  it "generates named routes" do
    builder = Radbas::Framework::ApplicationBuilder.new
    builder.group "/items", &.get("/:id:d", ShowItem.new, name: "item")
    builder.routes.generate("item", {id: 42}).should eq "/items/42"
    builder.routes.generate("item", {"id" => 42}).should eq "/items/42"
  end

  it "appends params the path does not use to named routes as the query string" do
    builder = Radbas::Framework::ApplicationBuilder.new
    builder.get "/orders/:id:d/lines/*rest", name: "lines", &text("lines")
    builder.routes.generate("lines", {id: 42, rest: "a/b", tab: "items", q: "a b", skip: nil})
      .should eq "/orders/42/lines/a/b?tab=items&q=a+b"
  end

  it "raises for a missing param" do
    builder = Radbas::Framework::ApplicationBuilder.new
    builder.get "/items/:id:d", name: "item", &text("item")
    expect_raises(Radbas::Routing::Error) { builder.routes.generate("item", {tab: "x"}) }
    expect_raises(Radbas::Routing::Error) { builder.routes.generate("missing") }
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

    routes = builder.routes.to_a
    routes.map { |route| {route.methods, route.path, route.name} }.should eq [
      {["GET"], "/", nil},
      {["GET", "PUT"], "/api/v1/items/:id:d", "item"},
      {["GET"], "/api/v1/events", nil},
    ]
    routes[0].action.should eq block
    routes[1].action.should eq action
    routes[2].action.should be_a Radbas::Framework::ServerSentEvents::Action
    routes[0].to_s.should eq "GET /"
    routes[1].to_s.should eq "GET,PUT /api/v1/items/:id:d (item)"
    routes[1].inspect.should eq "GET,PUT /api/v1/items/:id:d (item)"
  end

  it "returns the mapped route with its methods, path and name" do
    builder = Radbas::Framework::ApplicationBuilder.new
    route = nil
    builder.group("/api", &.group("/v1") { |v1| route = v1.get("/items/:id:d", ShowItem.new, name: "item") })
    route = route.should be_a(Radbas::Framework::Route)
    builder.routes.first.should be route
    route.methods.should eq ["GET"]
    route.path.should eq "/api/v1/items/:id:d"
    route.name.should eq "item"

    other = builder.post("/orders", &text("order"))
    other.methods.should eq ["POST"]
    other.path.should eq "/orders"
    other.name.should be_nil
    builder.routes.to_a.last.should be other
  end

  it "lists a path without leading slash with one" do
    builder = Radbas::Framework::ApplicationBuilder.new
    builder.get("items", &text("items")).path.should eq "/items"
    builder.group("api", &.get("/items", &text("items")))
    builder.routes.map(&.path).should eq ["/items", "/api/items"]
  end

  it "copies the methods" do
    methods = ["GET"]
    builder = Radbas::Framework::ApplicationBuilder.new
    route = builder.map(methods, "/", &text("index"))
    methods << "POST"
    route.methods << "PUT"
    route.methods.should eq ["GET"]
  end

  it "does not list a rejected route" do
    builder = Radbas::Framework::ApplicationBuilder.new
    builder.get "/a", name: "a", &text("a")
    expect_raises(Radbas::Routing::Error) { builder.get "/b", name: "a", &text("b") }
    builder.routes.map(&.path).should eq ["/a"]
  end

  it "applies added validators to later routes" do
    builder = Radbas::Framework::ApplicationBuilder.new(error_handler: spec_error_handler)
    builder.routes.add_validator("slug", &.matches?(/\A[a-z0-9-]+\z/))
    builder.get "/posts/:slug:slug", &text("post")
    app = builder.build
    run(app, "GET", "/posts/hello-world").body.should eq "post"
    run(app, "GET", "/posts/Hello").status.should eq HTTP::Status::NOT_FOUND
  end

  it "sets the matched route for group and route middleware" do
    seen = [] of Radbas::Framework::Route?
    route = nil
    route_app = build_app do |builder|
      builder.group "/a" do |a|
        route = a.get("/", name: "a", &text("a")).use { |context, delegate| seen << context.route; delegate.call(context) }
        a.use { |context, delegate| seen << context.route; delegate.call(context) }
      end
    end
    run(route_app, "GET", "/a/")
    seen.size.should eq 2
    seen.each(&.should be route)
    seen[0].try(&.name).should eq "a"
  end

  it "sets the matched route for global middleware once delegate.call returns" do
    before = [] of Radbas::Framework::Route?
    after = [] of Radbas::Framework::Route?
    route = nil
    route_app = build_app do |builder|
      builder.use do |context, delegate|
        before << context.route
        delegate.call(context)
      ensure
        after << context.route
      end
      route = builder.get "/", &text("index")
    end
    run(route_app, "GET", "/")
    run(route_app, "HEAD", "/")
    run(route_app, "GET", "/missing").status.should eq HTTP::Status::NOT_FOUND
    before.should eq [nil, nil, nil]
    after[0].should be route
    after[1].should be route
    after[2].should be_nil
  end

  it "raises when built twice" do
    builder = Radbas::Framework::ApplicationBuilder.new
    builder.get("/", &text("index")).use PrintMiddleware.new("route")
    run(builder.build, "GET", "/").body.should eq "route index"
    expect_raises(Radbas::Framework::FrozenError) { builder.build }
  end

  it "can't change after build" do
    builder = Radbas::Framework::ApplicationBuilder.new
    group = builder.group("/a", &.get("/", &text("a")))
    route = builder.get("/", &text("index"))
    builder.build

    expect_raises(Radbas::Framework::FrozenError) { builder.use PrintMiddleware.new("late") }
    expect_raises(Radbas::Framework::FrozenError) { builder.use { |context, delegate| delegate.call(context) } }
    expect_raises(Radbas::Framework::FrozenError) { builder.get "/late", &text("late") }
    expect_raises(Radbas::Framework::FrozenError) { builder.group("/late") { } }
    expect_raises(Radbas::Framework::FrozenError) { builder.routes.add_validator("x") { true } }
    expect_raises(Radbas::Framework::FrozenError) { group.use PrintMiddleware.new("late") }
    expect_raises(Radbas::Framework::FrozenError) { group.get "/late", &text("late") }
    expect_raises(Radbas::Framework::FrozenError) { route.use PrintMiddleware.new("late") }
    builder.routes.map(&.path).should eq ["/a/", "/"]
  end
end
