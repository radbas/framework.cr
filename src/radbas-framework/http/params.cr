# The params of the matched route, see `Context#params`.
#
# Converts a param with `T.new(value)`: the number types, `UUID`, and any type with a `self.new(value : String)`
# that raises `ArgumentError` for an invalid value. A param that does not convert raises `HTTPError` `404`, as the
# path names no resource. Validators like `:id:d` only check the characters, so a param of `99999999999999999999`
# still fails to convert to `Int64`.
#
# ```
# builder.get "/orders/:id:d" do |context|
#   context.params["id"]        # => "42"
#   context.params["id", Int64] # => 42_i64
# end
# ```
struct Radbas::Framework::Params
  include Enumerable({String, String})

  # Without params, no hash is allocated.
  @params : Hash(String, String)?

  def initialize(@params : Hash(String, String)? = nil)
  end

  # Returns the param *name*. Raises `KeyError` if the route has none.
  def [](name : String) : String
    self[name]? || raise KeyError.new("Missing route param: #{name.inspect}")
  end

  # Returns the param *name*, or `nil`.
  def []?(name : String) : String?
    @params.try(&.[name]?)
  end

  # Returns the param *name* converted to *type*. Raises `KeyError` if the route has none, and `HTTPError` `404`
  # if it does not convert.
  def [](name : String, type : T.class) : T forall T
    convert(self[name], type)
  end

  # Returns the param *name* converted to *type*, or `nil` if the route has none. Raises `HTTPError` `404` if it
  # does not convert.
  def []?(name : String, type : T.class) : T? forall T
    self[name]?.try { |value| convert(value, type) }
  end

  def has_key?(name : String) : Bool
    !!@params.try(&.has_key?(name))
  end

  def size : Int32
    @params.try(&.size) || 0
  end

  def empty? : Bool
    size == 0
  end

  # Yields the name and value of each param, in path order.
  def each(& : {String, String} ->) : Nil
    @params.try &.each { |name, value| yield({name, value}) }
  end

  # A copy of the params as a hash.
  def to_h : Hash(String, String)
    @params.try(&.dup) || {} of String => String
  end

  private def convert(value : String, type : T.class) : T forall T
    {% if T <= String %}
      value
    {% else %}
      T.new(value)
    {% end %}
  rescue ex : ArgumentError
    raise HTTPError.new(:not_found, cause: ex)
  end
end
