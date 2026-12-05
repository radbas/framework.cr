# Adds middleware, shared by `ApplicationBuilder` and `RouteGroup`.
module Radbas::Framework::MiddlewareCollector
  @middleware = [] of MiddlewareLike

  # Adds *middleware*, which runs after all previously added middleware.
  #
  # A stdlib `HTTP::Handler`, e.g. `HTTP::CompressHandler`, works as middleware as well.
  def add(middleware : Middleware | HTTP::Handler) : self
    @middleware << middleware
    self
  end

  # Adds the block as middleware, which runs the rest of the chain with `delegate.call(context)`.
  #
  # ```
  # builder.add do |context, delegate|
  #   delegate.call(context)
  # end
  # ```
  def add(&middleware : Context, Next ->) : self
    @middleware << middleware
    self
  end
end
