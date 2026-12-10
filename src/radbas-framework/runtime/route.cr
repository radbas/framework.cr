# The handler of a mapped route in `ApplicationBuilder#router`, wraps the action.
#
# ```
# builder.router.routes.each do |route|
#   puts "#{route.method} #{route.path} #{route.handler.action.class}"
# end
# ```
class Radbas::Framework::Route
  include Action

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
  # Linked by `ApplicationBuilder#build`, so middleware added to a group after mapping still applies.
  def link(middleware : Array(MiddlewareLike)) : Nil
    @pipeline = Pipeline.new(middleware, @action)
  end
end
