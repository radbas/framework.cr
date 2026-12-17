# A mapped route, returned by the methods of `RouteMapper`. It knows its methods, path and name, and takes
# middleware that runs only for this route until `ApplicationBuilder#build`.
#
# Route middleware runs around the action, after the middleware of the route's groups. Like theirs, it is
# applied by `ApplicationBuilder#build`.
#
# ```
# route = builder.post("/orders", create_order, name: "orders").use(idempotency).use(audit)
# puts route # => POST /orders (orders)
# ```
#
# All routes are listed by `RouteCollection`, see `ApplicationBuilder#routes`.
class Radbas::Framework::Route
  include Action
  include MiddlewareCollector

  # The full path, with the group prefixes and a leading slash, e.g. `/api/items/:id:d`.
  getter path : String
  # The name of the route, for `RouteCollection#generate`.
  getter name : String?
  # The action the route was mapped to. A block is a `Next`.
  getter action : ActionLike

  # :nodoc:
  def initialize(@methods : Array(String), @path : String, @action : ActionLike, @name : String?)
    @pipeline = Pipeline.new([] of MiddlewareLike, @action)
  end

  # The methods the route was mapped with. A copy, so the route can't be changed through it.
  def methods : Array(String)
    @methods.dup
  end

  # :nodoc:
  def call(context : Context) : Nil
    @pipeline.call(context)
  end

  # :nodoc:
  # Linked by `ApplicationBuilder#build`, so middleware added to a group or the route after mapping still applies.
  def link(outer : Array(MiddlewareLike)) : Nil
    @pipeline = Pipeline.new(outer + @middleware, @action)
    @frozen = true
  end

  # Writes the methods, the path and the name if any, e.g. `GET,PUT /items/:id:d (item)`.
  def to_s(io : IO) : Nil
    @methods.join(io, ',')
    io << ' ' << @path
    if name = @name
      io << " (" << name << ')'
    end
  end

  # :ditto:
  def inspect(io : IO) : Nil
    to_s(io)
  end
end
