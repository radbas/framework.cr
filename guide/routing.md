# Routing

Mapping requests to actions. Path syntax is described in [routing.cr](https://github.com/radbas/routing.cr#routes).

## Actions

An action is a block, or an object including `Radbas::Framework::Action`:

```crystal
class ShowUser
  include Radbas::Framework::Action

  def call(context : Radbas::Framework::Context) : Nil
    context.response.text "User #{context.params["id"]}"
  end
end

builder.get "/users/:id:d", ShowUser.new, name: "user"
builder.get("/health") { |context| context.response.text "ok" }
```

`context.params["id"]` returns the param as a string. `context.params["id", Int64]` converts it with `Int64.new`,
which works for the number types, `UUID`, and any type with a `self.new(value : String)` that raises `ArgumentError`.
A param that doesn't convert gets `404`: validators like `:id:d` only check the characters, so
`/users/99999999999999999999` still overflows an `Int64`. `[]?` returns `nil` for a param the route doesn't have.

Besides `get` there are `head`, `post`, `put`, `patch`, `delete`, `options`, and `map(["GET", "POST"], path, action)`
for several methods at once. Each returns the route, so [middleware](middleware.md) can be added to it:

```crystal
builder.post("/orders", CreateOrder.new).use IdempotencyMiddleware.new
```

For server-sent events and websockets see [Streaming](streaming.md).

## Groups

Group middleware runs for all routes of the group and its subgroups. `group` returns the group:

```crystal
builder.group "/api" do |api|
  api.use AuthMiddleware.new
  api.get "/items", ListItems.new
end

builder.group("/admin", &.get("/stats", ShowStats.new)).use AdminMiddleware.new
```

## Named routes

`builder.routes.generate` returns the path of a named route. Params the path does not use become the query string:

```crystal
builder.routes.generate("user", {id: 42})               # => "/users/42"
builder.routes.generate("user", {id: 42, tab: "posts"}) # => "/users/42?tab=posts"
```

A name identifies a path: routes mapped on the same path may share it. To generate URLs in an action, pass it the
collection, or capture it in a block. It can be passed before the routes are mapped:

```crystal
class CreateUser
  include Radbas::Framework::Action

  def initialize(@routes : Radbas::Framework::RouteCollection)
  end

  def call(context : Radbas::Framework::Context) : Nil
    # ...
    context.response.headers["Location"] = @routes.generate("user", {id: user.id})
    context.response.status = :created
  end
end

routes = builder.routes
builder.post "/users", CreateUser.new(routes)
builder.get("/me") { |context| context.response.redirect routes.generate("user", {id: 1}) }
```

## Param validators

Besides the built-in validators `w`, `a`, `l` and `d`, add your own before mapping the routes that use them:

```crystal
builder.routes.add_validator("slug") { |value| value.matches?(/\A[a-z0-9-]+\z/) }
builder.get "/posts/:slug:slug", ShowPost.new
```

## Matched route

`context.route` is the matched route, with its `methods`, `path`, `name` and `action`. Group and route middleware see
it, global middleware once `delegate.call` returns. It stays `nil` if nothing matched:

```crystal
builder.use do |context, delegate|
  start = Time.instant
  delegate.call(context)
ensure
  route = context.route.try(&.path) || "unmatched"
  Log.info { "#{context.request.method} #{route} #{(Time.instant - start).total_milliseconds}ms" }
end
```

## Listing routes

`builder.routes`, or `routes` of the built application, lists the mapped routes with their group prefixes in mapping
order, e.g. to generate API docs. Automatic `HEAD` and `OPTIONS` answers are not included:

```crystal
builder.routes.each do |route|
  puts route                                 # => GET /users/:id:d (user)
  puts "#{route.path} #{route.action.class}" # => /users/:id:d ShowUser
end
```

## Building

`build` freezes routes and middleware: later changes to the builder, its groups or routes raise `FrozenError`, and so
does a second `build`. Matching is read-only, so it is safe across threads.

## Unmatched requests

Unknown paths get `404`, wrong methods `405` with an `Allow` header. Unless a route for them exists, `HEAD` uses the
`GET` route and `OPTIONS` is answered with the allowed methods.
