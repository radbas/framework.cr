# Maps routes below a common path. Its middleware runs for all routes of the group and of its
# subgroups, no matter if added before or after them.
class Radbas::Framework::RouteGroup
  include MiddlewareCollector
  include RouteMapper

  @routes = [] of Route
  @groups = [] of RouteGroup

  # :nodoc:
  def initialize(@router : Routing::Router(Route), @prefix = "")
  end

  # :nodoc:
  def create_group(path : String) : RouteGroup
    group = RouteGroup.new(@router, "#{@prefix}#{path}")
    @groups << group
    group
  end

  # :nodoc:
  def map_route(methods : Array(String), path : String, action : ActionLike, name : String?) : Route
    route = Route.new(action)
    @router.map(methods, "#{@prefix}#{path}", route, name: name)
    @routes << route
    route
  end

  # :nodoc:
  # Links the routes of the group and its subgroups, the middleware of outer groups first.
  def link(outer : Array(MiddlewareLike)) : Nil
    chain = outer + @middleware
    @routes.each(&.link(chain))
    @groups.each(&.link(chain))
  end

  private def route_group : RouteGroup
    self
  end
end
