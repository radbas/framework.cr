# Maps routes, shared by `ApplicationBuilder` and `RouteGroup`.
#
# An action is an object including `Action`, or a block. *name* names the route for `Routing::Router#build`.
# The mapped `Route` is returned, e.g. to add middleware with `Route#use`, and so is a created `RouteGroup`.
module Radbas::Framework::RouteMapper
  @router : Routing::Router(Route)
  @prefix = ""
  @routes = [] of Route
  @groups = [] of RouteGroup

  # Yields a group for routes below *path* and returns it, e.g. to add middleware with `RouteGroup#use`.
  def group(path : String, & : RouteGroup ->) : RouteGroup
    group = RouteGroup.new(@router, "#{@prefix}#{path}")
    @groups << group
    yield group
    group
  end

  # Maps each of *methods* and *path* to *action*.
  def map(methods : Array(String), path : String, action : Action, *, name : String? = nil) : Route
    map_route(methods, path, action, name)
  end

  # :ditto:
  def map(methods : Array(String), path : String, *, name : String? = nil, &action : Context ->) : Route
    map_route(methods, path, action, name)
  end

  {% for method in %w[GET HEAD POST PUT PATCH DELETE OPTIONS] %}
    # Maps a `{{ method.id }}` route.
    def {{ method.downcase.id }}(path : String, action : Action, *, name : String? = nil) : Route
      map([{{ method }}], path, action, name: name)
    end

    # :ditto:
    def {{ method.downcase.id }}(path : String, *, name : String? = nil, &action : Context ->) : Route
      map([{{ method }}], path, name: name, &action)
    end
  {% end %}

  # Maps a websocket endpoint at *path*. Requests without a websocket handshake get `426`.
  #
  # The client is pinged every *heartbeat* and dropped if it does not answer, `nil` disables it.
  def ws(path : String, handler : SocketHandler, *, name : String? = nil, heartbeat : Time::Span? = 30.seconds) : Route
    map(["GET"], path, WebSockets::Action.new(handler, heartbeat), name: name)
  end

  # :ditto:
  def ws(path : String, *, name : String? = nil, heartbeat : Time::Span? = 30.seconds, &handler : WebSockets::Socket, Context ->) : Route
    map(["GET"], path, WebSockets::Action.new(handler, heartbeat), name: name)
  end

  # Maps a server-sent events endpoint at *path*. The stream stays open until it is closed.
  #
  # A comment is sent after *heartbeat* without other writes, `nil` disables it.
  def sse(path : String, handler : StreamHandler, *, name : String? = nil, heartbeat : Time::Span? = 15.seconds) : Route
    map(["GET"], path, ServerSentEvents::Action.new(handler, heartbeat), name: name)
  end

  # :ditto:
  def sse(
    path : String,
    *,
    name : String? = nil,
    heartbeat : Time::Span? = 15.seconds,
    &handler : ServerSentEvents::Stream, Context ->
  ) : Route
    map(["GET"], path, ServerSentEvents::Action.new(handler, heartbeat), name: name)
  end

  private def map_route(methods : Array(String), path : String, action : ActionLike, name : String?) : Route
    route = Route.new(action)
    @router.map(methods, "#{@prefix}#{path}", route, name: name)
    @routes << route
    route
  end

  # Links the routes and those of the subgroups, with *middleware* around them.
  private def link_routes(middleware : Array(MiddlewareLike)) : Nil
    @routes.each(&.link(middleware))
    @groups.each(&.link(middleware))
  end
end
