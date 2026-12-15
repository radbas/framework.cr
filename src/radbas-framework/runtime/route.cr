# A mapped route, returned by the methods of `RouteMapper`, e.g. to add middleware that runs only for this route.
#
# It runs around the action, after the middleware of the route's groups. Like theirs, it is applied by
# `ApplicationBuilder#build`.
#
# ```
# builder.post("/orders", create_order).use(idempotency).use(audit)
# ```
#
# It is also the handler in `ApplicationBuilder#router`, e.g. to list the actions:
#
# ```
# builder.router.routes.each do |route|
#   puts "#{route.method} #{route.path} #{route.handler.action.class}"
# end
# ```
class Radbas::Framework::Route
  include Action
  include MiddlewareCollector

  # The action the route was mapped to. A block is a `Next`.
  getter action : ActionLike

  # :nodoc:
  def initialize(@action : ActionLike)
    @pipeline = Pipeline.new([] of MiddlewareLike, @action)
  end

  # :nodoc:
  def call(context : Context) : Nil
    @pipeline.call(context)
  end

  # :nodoc:
  # Linked by `ApplicationBuilder#build`, so middleware added to a group or the route after mapping still applies.
  def link(outer : Array(MiddlewareLike)) : Nil
    @pipeline = Pipeline.new(outer + @middleware, @action)
  end
end
