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

builder = Radbas::Framework::ApplicationBuilder.new
builder.get "/" do |context|
  context.response.text "Hello World"
end

app = builder.build
Radbas::Framework::ApplicationServer.new(app, log_requests: true).bind("0.0.0.0", 8080).listen
```

`Radbas::Framework::Context` is `HTTP::Server::Context`. `Radbas::Framework::Application` is an `HTTP::Handler`, so it
also works with `HTTP::Server` directly: `HTTP::Server.new(app).listen(8080)`.

## Guides

- [Routing](https://github.com/radbas/framework.cr/blob/main/guide/routing.md): actions, groups, named routes, route listing
- [Streaming](https://github.com/radbas/framework.cr/blob/main/guide/streaming.md): server-sent events and websockets
- [Responses](https://github.com/radbas/framework.cr/blob/main/guide/responses.md): JSON, text and HTML helpers, buffering
- [Middleware](https://github.com/radbas/framework.cr/blob/main/guide/middleware.md): custom middleware, order, per-request data, built-ins
- [Errors](https://github.com/radbas/framework.cr/blob/main/guide/errors.md): `HTTPError`, Problem Details, custom error handlers
- [Testing](https://github.com/radbas/framework.cr/blob/main/guide/testing.md): in-memory requests with `TestClient`

## Performance

Throughput matches a hand-written dispatch on the stdlib `HTTP::Server`: middleware chains are linked once when the
application is built, routes without params are found with one hash lookup, and a request to such a route allocates
nothing beyond what the stdlib server allocates itself. Numbers and how to run them: [bench/README.md](https://github.com/radbas/framework.cr/blob/main/bench/README.md).

## Contributing

1. Fork it (<https://github.com/radbas/framework.cr/fork>)
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes (`git commit -am 'Add some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create a new Pull Request

## Contributors

- [Johannes Rabausch](https://github.com/jrabausch) - creator and maintainer
