# Collects global middleware and routes, then builds the `Application`.
#
# Global middleware runs for every request, in the order it was added, before the router.
class Radbas::ApplicationBuilder < Radbas::RouteCollector
  def initialize(@logger : ::Log = Log, @router = Routing::Router(Action).new)
    @middleware = [] of MiddlewareLike
    @route_path = ""
  end

  # Adds the `RequestLoggerMiddleware`, unless already added.
  def add_request_logger_middleware(logger : ::Log = @logger) : RequestLoggerMiddleware
    find(RequestLoggerMiddleware) || RequestLoggerMiddleware.new(logger).tap { |middleware| add middleware }
  end

  # Adds the `ErrorHandlerMiddleware`, unless already added.
  #
  # If not added explicitly, `#build` adds it right after the request logger, so it catches errors of all other middleware.
  def add_error_handler_middleware(error_handler : ErrorHandlerLike = CommonErrorHandler.new(@logger)) : ErrorHandlerMiddleware
    find(ErrorHandlerMiddleware) || ErrorHandlerMiddleware.new(error_handler).tap { |middleware| add middleware }
  end

  # Adds the `RoutingMiddleware`, unless already added. Middleware added before it can't see the matched route.
  #
  # If not added explicitly, `#build` adds it after all other middleware.
  def add_routing_middleware : RoutingMiddleware
    find(RoutingMiddleware) || RoutingMiddleware.new(@router).tap { |middleware| add middleware }
  end

  def build : Application
    unless find(ErrorHandlerMiddleware)
      index = @middleware.index(&.is_a?(RequestLoggerMiddleware)) || -1
      @middleware.insert(index + 1, ErrorHandlerMiddleware.new(CommonErrorHandler.new(@logger)))
    end
    add_routing_middleware
    Application.new(@middleware + [EndpointMiddleware.new] of MiddlewareLike)
  end

  # Global middleware already runs for every request, routes and groups must not run it again.
  private def group_middleware : Array(MiddlewareLike)
    [] of MiddlewareLike
  end

  private def route_middleware : Array(MiddlewareLike)
    [] of MiddlewareLike
  end

  private def find(type : T.class) : T? forall T
    @middleware.each { |middleware| return middleware if middleware.is_a?(T) }
  end
end
