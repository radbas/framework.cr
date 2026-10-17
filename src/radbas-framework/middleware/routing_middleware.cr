# Matches the request against the router and stores the result in `Context#route` and `Context#params`.
class Radbas::RoutingMiddleware
  include Middleware

  def initialize(@router : Routing::Router(Action))
  end

  def call(context : Context, delegate : Next) : Nil
    result = @router.match(context.request)
    context.route = result
    context.params = result.params
    delegate.call(context)
  end
end
