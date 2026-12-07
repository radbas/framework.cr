# Maps routes, shared by `ApplicationBuilder` and `RouteGroup`.
#
# An action is an object including `Action`, or a block. *name* names the route for `Routing::Router#build`.
module Radbas::Framework::RouteMapper
  private abstract def route_group : RouteGroup

  # Yields a group for routes below *path*.
  def group(path : String, & : RouteGroup ->) : self
    yield route_group.create_group(path)
    self
  end

  # Maps each of *methods* and *path* to *action*.
  def map(methods : Array(String), path : String, action : Action, *, name : String? = nil) : self
    route_group.map_route(methods, path, action, name)
    self
  end

  # :ditto:
  def map(methods : Array(String), path : String, *, name : String? = nil, &action : Context ->) : self
    route_group.map_route(methods, path, action, name)
    self
  end

  {% for method in %w[GET HEAD POST PUT PATCH DELETE OPTIONS] %}
    # Maps a `{{ method.id }}` route.
    def {{ method.downcase.id }}(path : String, action : Action, *, name : String? = nil) : self
      map([{{ method }}], path, action, name: name)
    end

    # :ditto:
    def {{ method.downcase.id }}(path : String, *, name : String? = nil, &action : Context ->) : self
      map([{{ method }}], path, name: name, &action)
    end
  {% end %}

  # Maps a websocket endpoint at *path*. Requests without a websocket handshake get `426`.
  #
  # The client is pinged every *heartbeat* and dropped if it does not answer, `nil` disables it.
  def ws(path : String, handler : SocketHandler, *, name : String? = nil, heartbeat : Time::Span? = 30.seconds) : self
    map(["GET"], path, WebSockets::Action.new(handler, heartbeat), name: name)
  end

  # :ditto:
  def ws(path : String, *, name : String? = nil, heartbeat : Time::Span? = 30.seconds, &handler : WebSockets::Socket, Context ->) : self
    map(["GET"], path, WebSockets::Action.new(handler, heartbeat), name: name)
  end

  # Maps a server-sent events endpoint at *path*. The stream stays open until it is closed.
  #
  # A comment is sent after *heartbeat* without other writes, `nil` disables it.
  def sse(path : String, handler : StreamHandler, *, name : String? = nil, heartbeat : Time::Span? = 15.seconds) : self
    map(["GET"], path, ServerSentEvents::Action.new(handler, heartbeat), name: name)
  end

  # :ditto:
  def sse(
    path : String,
    *,
    name : String? = nil,
    heartbeat : Time::Span? = 15.seconds,
    &handler : ServerSentEvents::Stream, Context ->
  ) : self
    map(["GET"], path, ServerSentEvents::Action.new(handler, heartbeat), name: name)
  end
end
