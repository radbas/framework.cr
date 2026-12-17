# Adds middleware, shared by `ApplicationBuilder`, `RouteGroup` and `Route`.
module Radbas::Framework::MiddlewareCollector
  @middleware = [] of MiddlewareLike
  @frozen = false

  # Adds *middleware*, which runs after all previously added middleware.
  #
  # A stdlib `HTTP::Handler`, e.g. `HTTP::CompressHandler`, works as middleware as well.
  # Raises `FrozenError` after `ApplicationBuilder#build`.
  def use(middleware : Middleware | HTTP::Handler) : self
    check_mutable
    @middleware << middleware
    self
  end

  # Adds the block as middleware, which runs the rest of the chain with `delegate.call(context)`.
  #
  # ```
  # builder.use do |context, delegate|
  #   delegate.call(context)
  # end
  # ```
  #
  # Raises `FrozenError` after `ApplicationBuilder#build`.
  def use(&middleware : Context, Next ->) : self
    check_mutable
    @middleware << middleware
    self
  end

  # Raises `FrozenError` once frozen by `ApplicationBuilder#build`.
  private def check_mutable : Nil
    raise FrozenError.new if @frozen
  end
end
