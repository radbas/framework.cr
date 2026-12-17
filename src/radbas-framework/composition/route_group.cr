# Maps routes below a common path. Its middleware runs for all routes of the group and of its
# subgroups, no matter if added before or after them.
class Radbas::Framework::RouteGroup
  include MiddlewareCollector
  include RouteMapper

  # :nodoc:
  def initialize(@collection : RouteCollection, @prefix : String)
  end

  # :nodoc:
  # Links the routes of the group and its subgroups, the middleware of outer groups first.
  def link(outer : Array(MiddlewareLike)) : Nil
    link_routes(outer + @middleware)
    @frozen = true
  end
end
