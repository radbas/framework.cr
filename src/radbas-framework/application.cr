# Runs the middleware, then the action. Without an action, the next `HTTP::Handler` runs.
class Radbas::Application
  include HTTP::Handler
  include MiddlewareRunner
  include Action

  def initialize(
    @middleware = [] of MiddlewareLike,
    @action = ->call_next(Context),
  )
  end
end
