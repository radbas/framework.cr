# Maps routes below a common path. Its middleware runs for all routes of the group and of its
# subgroups, no matter if added before or after them.
class Radbas::Framework::RouteGroup
  include MiddlewareCollector
  include RouteMapper

  # :nodoc:
  def initialize(
    @router : Routing::Router(Route),
    @routes : Array(Route),
    @prefix = "",
    @parent : RouteGroup? = nil,
  )
  end

  # :nodoc:
  def create_group(path : String) : RouteGroup
    RouteGroup.new(@router, @routes, "#{@prefix}#{path}", self)
  end

  # :nodoc:
  def map_route(methods : Array(String), path : String, action : ActionLike, name : String?) : Nil
    route = Route.new(self, action)
    @router.map(methods, "#{@prefix}#{path}", route, name: name)
    @routes << route
  end

  # :nodoc:
  def middleware_chain : Array(MiddlewareLike)
    # the parent groups first
    chain = @parent.try(&.middleware_chain) || [] of MiddlewareLike
    chain.concat(@middleware)
  end

  private def route_group : RouteGroup
    self
  end
end
