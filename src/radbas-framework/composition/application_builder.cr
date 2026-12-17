# Collects global middleware and routes, then builds the `Application`.
#
# A request runs the global middleware in the order it was added, then the matched route
# with the middleware of its groups. Exceptions are answered by *error_handler*.
#
# `#build` freezes the builder: later changes to it, its groups, its routes or `#routes` raise `FrozenError`.
class Radbas::Framework::ApplicationBuilder
  include MiddlewareCollector
  include RouteMapper

  def initialize(*, @error_handler : ErrorHandler = CommonErrorHandler.new)
    @collection = RouteCollection.new
  end

  # The mapped routes, for listing them, generating URLs and adding param validators.
  def routes : RouteCollection
    @collection
  end

  # Builds the application.
  #
  # Freezes the builder: later changes to it, its groups, its routes or `#routes` raise `FrozenError`.
  # Can be called once.
  def build : Application
    check_mutable
    # global middleware runs before routing, so it is not part of the routes
    link_routes([] of MiddlewareLike)
    @frozen = true
    @collection.freeze
    Application.new(@collection, @middleware.dup, @error_handler)
  end
end
