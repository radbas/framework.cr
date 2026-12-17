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

```crystal
builder.router.build("user", {id: 42}) # => "/users/42"
```

## Listing routes

`router.routes` lists the mapped routes with their group prefixes, e.g. to generate API docs. Automatic `HEAD` and
`OPTIONS` answers are not included:

```crystal
builder.router.routes.each do |route|
  puts "#{route.method} #{route.path} #{route.handler.action.class}" # => GET /users/:id:d ShowUser
end
```

## Unmatched requests

Unknown paths get `404`, wrong methods `405` with an `Allow` header. Unless a route for them exists, `HEAD` uses the
`GET` route and `OPTIONS` is answered with the allowed methods.
