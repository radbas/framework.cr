# Collects global middleware and routes, then builds the `Application`.
#
# A request runs the global middleware in the order it was added, then the matched route
# with the middleware of its groups. Exceptions are answered by *error_handler*.
class Radbas::Framework::ApplicationBuilder
  include MiddlewareCollector
  include RouteMapper

  # The router the routes are mapped on, e.g. to build named routes or add validators.
  getter router = Routing::Router(Route).new

  def initialize(*, @error_handler : ErrorHandler = CommonErrorHandler.new)
    @routes = [] of Route
    @root = RouteGroup.new(@router, @routes)
  end

  def build : Application
    @routes.each(&.link)
    Application.new(@router, @middleware.dup, @error_handler)
  end

  private def route_group : RouteGroup
    @root
  end
end
