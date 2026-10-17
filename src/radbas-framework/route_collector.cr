# Maps routes and groups them under a common path and middleware.
class Radbas::RouteCollector
  include MiddlewareCollector

  def initialize(
    @router : Routing::Router(Action),
    @middleware : Array(MiddlewareLike),
    @route_path : String,
  )
  end

  # Yields a collector for routes below *path*.
  #
  # The group starts with this collector's middleware. Middleware added to the group
  # applies to all of the group's routes.
  def group(path : String = "", & : RouteCollector ->) : self
    yield RouteCollector.new(@router, group_middleware, "#{@route_path}#{path}")
    self
  end

  # Maps *method* and *path* to *action*, optionally naming the route for `Routing::Router#build`.
  def map(method : String, path : String, action : ActionLike, name : String? = nil) : self
    # routes share the array, so middleware added later to this collector still applies
    endpoint = Application.new(route_middleware, action)
    @router.map(method, "#{@route_path}#{path}", endpoint, name: name)
    self
  end

  # Maps a websocket endpoint at *path*.
  def ws(path : String, handler : SocketHandlerLike, name : String? = nil) : self
    map("GET", path, WebSocketAction.new(handler), name)
  end

  # Maps a server-sent events endpoint at *path*.
  def sse(path : String, handler : StreamHandlerLike, name : String? = nil) : self
    map("GET", path, ServerSentEvents::Action.new(handler), name)
  end

  {% for method in %w[GET HEAD POST PUT PATCH DELETE OPTIONS] %}
    # Maps a `{{ method.id }}` route.
    def {{ method.downcase.id }}(path : String, action : ActionLike, name : String? = nil) : self
      map({{ method }}, path, action, name)
    end
  {% end %}

  private def group_middleware : Array(MiddlewareLike)
    @middleware.dup
  end

  private def route_middleware : Array(MiddlewareLike)
    @middleware
  end
end
