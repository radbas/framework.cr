# The mapped routes of an `ApplicationBuilder`, returned by `ApplicationBuilder#routes`: for listing them,
# generating URLs and adding param validators.
#
# A name identifies a path, not a route. Routes mapped on the same path may share a name, and all names of
# that path generate it.
#
# ```
# builder.routes.add_validator("slug") { |value| value.matches?(/\A[a-z0-9-]+\z/) }
# builder.get "/posts/:slug:slug", ShowPost.new, name: "post"
# builder.routes.each { |route| puts route }             # => GET /posts/:slug:slug (post)
# builder.routes.generate("post", {slug: "hello-world"}) # => "/posts/hello-world"
# ```
#
# Like the rest of the builder, it can't change after `ApplicationBuilder#build`.
class Radbas::Framework::RouteCollection
  include Enumerable(Route)

  @router = Routing::Router(Route).new
  # One entry per mapping, in mapping order.
  @routes = [] of Route
  # The param names of the path of each route name, to tell them from query params.
  @params = {} of String => Array(String)
  @frozen = false

  # Yields all routes, those of groups included, in the order they were mapped.
  def each(& : Route ->) : Nil
    @routes.each { |route| yield route }
  end

  # Returns the path of the route named *name*, with its params filled in from *params*.
  #
  # *params* is a `NamedTuple` or a `Hash(String, _)`. Params the path does not use are appended as the query
  # string, `nil` values are skipped. Raises `Routing::Error` for an unknown name, or if a param of the path
  # is missing or rejected by its validator.
  #
  # The collection can be injected into actions before their routes are mapped, e.g.
  # `builder.post("/orders", CreateOrder.new(builder.routes))`.
  #
  # ```
  # builder.routes.generate("order", {id: 42, tab: "items"}) # => "/orders/42?tab=items"
  # ```
  def generate(name : String, params = NamedTuple.new) : String
    path = @router.build(name, params)
    path_params = @params[name]? || return path
    query = URI::Params.build do |form|
      params.each do |key, value|
        key = key.to_s
        form.add(key, value.to_s) unless value.nil? || path_params.includes?(key)
      end
    end
    query.empty? ? path : "#{path}?#{query}"
  end

  # Registers a validator usable in route params as `:param:name` or `*param:name`.
  # Built in are `w` (word characters), `a` (alphanumeric), `l` (letters) and `d` (digits).
  #
  # Only affects routes mapped afterwards. Raises `FrozenError` after `ApplicationBuilder#build`.
  def add_validator(name : String, &validator : String -> Bool) : self
    check_mutable
    @router.add_validator(name, &validator)
    self
  end

  # :nodoc:
  # Maps *route*. A route rejected by the router is not listed.
  def add(route : Route) : Route
    check_mutable
    @router.map(route.methods, route.path, route, name: route.name)
    if name = route.name
      @params[name] = param_names(route.path)
    end
    @routes << route
    route
  end

  # :nodoc:
  def match(request : Request) : Routing::Result(Route)
    @router.match(request)
  end

  # :nodoc:
  def freeze : Nil
    @frozen = true
  end

  private def check_mutable : Nil
    raise FrozenError.new if @frozen
  end

  # The names of the `:name[:validator]` and `*name[:validator]` segments of *path*.
  private def param_names(path : String) : Array(String)
    path.split('/').compact_map do |segment|
      segment.lchop.partition(':')[0] if segment.starts_with?(':') || segment.starts_with?('*')
    end
  end
end
