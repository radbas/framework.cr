# Framework.cr

Small and flexible HTTP framework for Crystal, built on [radbas/routing.cr](https://github.com/radbas/routing.cr).

## Installation

1. Add the dependency to your `shard.yml`:

   ```yaml
   dependencies:
     radbas-framework:
       github: radbas/framework.cr
   ```

2. Run `shards install`

## Usage

```crystal
require "radbas-framework"

builder = Radbas::ApplicationBuilder.new
# Radbas::Context is an alias for HTTP::Server::Context
builder.get "/", ->(context : Radbas::Context) {
  context.response.print "Hello World"
}

app = builder.build
Radbas::ApplicationServer.new(app).bind("0.0.0.0", 8080).listen
```

`Radbas::Application` is an `HTTP::Handler`, so it also works with `HTTP::Server` directly.
Put a `Radbas::HeadHandler` in front of it, so `HEAD` responses carry no body (`ApplicationServer` does this):

```crystal
HTTP::Server.new([Radbas::HeadHandler.new, app]).listen(8080)
```

### Routes

Anything that satisfies `Radbas::ActionLike` is an action: a `Proc(Radbas::Context, Nil)` or a `Radbas::Action`.

```crystal
class ShowUser
  include Radbas::Action

  def call(context : Radbas::Context) : Nil
    context.response.print "User #{context.params["id"]}"
  end
end

builder.get "/users/:id:d", ShowUser.new, name: "user"
# also head, post, put, patch, delete, options and map(method, path, action)

builder.group "/api" do |api|
  api.add AuthMiddleware.new # runs for all routes of the group
  api.get "/items", ListItems.new
end

# server-sent events
builder.sse "/events", ->(stream : Radbas::ServerSentEvents::Stream, context : Radbas::Context) {
  stream.send(["hello"], event: "greeting")
}

# websocket
builder.ws "/socket", ->(socket : HTTP::WebSocket, context : Radbas::Context) {
  socket.on_message { |message| socket.send(message) }
}
```

See [routing.cr](https://github.com/radbas/routing.cr#routes) for the path syntax. Named routes are built with the router:

```crystal
router = Radbas::Routing::Router(Radbas::Action).new
builder = Radbas::ApplicationBuilder.new(router: router)
builder.get "/users/:id:d", ShowUser.new, name: "user"
router.build("user", {id: 42}) # => "/users/42"
```

Requests to unknown paths get `404`, wrong methods `405` with an `Allow` header. `HEAD` uses the `GET` route and
`OPTIONS` is answered with the allowed methods, unless a route for them exists.

### Middleware

Anything that satisfies `Radbas::MiddlewareLike` is middleware: a `Proc(Radbas::Context, Radbas::Next, Nil)` or a
`Radbas::Middleware`. A stdlib `HTTP::Handler` can be added as well.

```crystal
class TimingMiddleware
  include Radbas::Middleware

  def call(context : Radbas::Context, delegate : Radbas::Next) : Nil
    # before the action
    delegate.call(context)
    # after the action
  end
end

builder.add TimingMiddleware.new
builder.add HTTP::CompressHandler.new
```

Global middleware runs in the order it was added. `build` completes the chain:

1. `add_request_logger_middleware`: logs each request, not added by default
2. `add_error_handler_middleware`: turns exceptions into responses, added right after the logger if not added explicitly
3. your middleware
4. `add_routing_middleware`: matches the route, added last if not added explicitly
5. the route's group middleware and action

Built-in middleware: `BodyParsingMiddleware` (JSON, forms, multipart, size limit), `CORSMiddleware`,
`SecureHeadersMiddleware`, `TrailingSlashMiddleware`, `PerformanceMiddleware`.

### Errors

Raise a `Radbas::HTTPError` to respond with an error status. The default `CommonErrorHandler` answers with
Problem Details (RFC 9457) as `application/problem+json` and logs server errors:

```crystal
raise Radbas::HTTPError.new(:not_found, "no collection named orders")
raise Radbas::HTTPError.new(:unauthorized, headers: HTTP::Headers{"WWW-Authenticate" => "Bearer"})
```

```json
{"type":"about:blank","title":"Not Found","status":404,"detail":"no collection named orders","instance":"/api/collections/orders"}
```

The message becomes `detail` and is left out if none was given. `instance` is the request path without the query string.
Pass `type` and `title` for problem types of your own. With the default type `about:blank`, `title` is always the
status description:

```crystal
raise Radbas::HTTPError.new(:forbidden, "balance too low", type: "https://example.com/probs/out-of-credit", title: "Out of credit")
```

Subclasses add members of their own by overriding `write_extensions`:

```crystal
class ValidationProblem < Radbas::HTTPError
  def initialize(@errors : Array(FieldError))
    super(:unprocessable_entity, "invalid input")
  end

  def write_extensions(json : JSON::Builder) : Nil
    json.field("errors") { @errors.to_json(json) }
  end
end
```

Other exceptions become a `500` without their message. `show_details` adds `detail`, `exception` and `backtrace`
to them. Never enable it in production:

```crystal
builder.add_error_handler_middleware(Radbas::CommonErrorHandler.new(show_details: true))
```

## Contributing

1. Fork it (<https://github.com/radbas/framework.cr/fork>)
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes (`git commit -am 'Add some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create a new Pull Request

## Contributors

- [Johannes Rabausch](https://github.com/jrabausch) - creator and maintainer
