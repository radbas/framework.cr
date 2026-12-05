# :nodoc:
# A mapped route, runs the middleware of its group around the action.
#
# Linked by `ApplicationBuilder#build`, so middleware added to the group after mapping still applies.
class Radbas::Framework::Route
  include Action

  @pipeline : Pipeline

  def initialize(@group : RouteGroup, @action : ActionLike)
    @pipeline = Pipeline.new([] of MiddlewareLike, @action)
  end

  def call(context : Context) : Nil
    @pipeline.call(context)
  end

  # :nodoc:
  def link : Nil
    @pipeline = Pipeline.new(@group.middleware_chain, @action)
  end
end
