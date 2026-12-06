# :nodoc:
# A mapped route, runs the middleware of its groups around the action.
#
# Linked by `ApplicationBuilder#build`, so middleware added to a group after mapping still applies.
class Radbas::Framework::Route
  include Action

  def initialize(@action : ActionLike)
    @pipeline = Pipeline.new([] of MiddlewareLike, @action)
  end

  def call(context : Context) : Nil
    @pipeline.call(context)
  end

  def link(middleware : Array(MiddlewareLike)) : Nil
    @pipeline = Pipeline.new(middleware, @action)
  end
end
