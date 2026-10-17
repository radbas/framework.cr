module Radbas::MiddlewareCollector
  @middleware : Array(MiddlewareLike)

  # Adds a stdlib style `HTTP::Handler` as middleware.
  def add(http_handler : HTTP::Handler) : self
    add ->(context : Context, delegate : Next) do
      # handlers keep `next` in an instance variable, so concurrent requests need their own copy
      handler = http_handler.dup
      handler.next = delegate
      handler.call(context)
    end
  end

  # Adds *middleware*, which runs after all previously added middleware.
  def add(middleware : MiddlewareLike) : self
    @middleware << middleware
    self
  end
end
