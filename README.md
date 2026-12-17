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

`Radbas::Framework::Context` is `HTTP::Server::Context`. `Radbas::Framework::Application` is an `HTTP::Handler`, so it also works with
`HTTP::Server` directly: `HTTP::Server.new(app).listen(8080)`.

### Routes

An action is a block, or an object including `Radbas::Framework::Action`:

```crystal
class ShowUser
  include Radbas::Framework::Action

  def call(context : Radbas::Framework::Context) : Nil
    context.response.text "User #{context.params["id"]}"
  end
end

builder.get "/users/:id:d", ShowUser.new, name: "user"
# also head, post, put, patch, delete, options and map(["GET", "POST"], path, action)

builder.group "/api" do |api|
  api.use AuthMiddleware.new # runs for all routes of the group and its subgroups
  api.get "/items", ListItems.new
end

# the group is returned, like a mapped route
builder.group("/admin", &.get("/stats", ShowStats.new)).use AdminMiddleware.new

# server-sent events
builder.sse "/events" do |stream, context|
  stream.send("hello", event: "greeting")
end

# websocket
builder.ws "/socket" do |socket, context|
  socket.on_message { |message| socket.send(message) }
end
```

See [routing.cr](https://github.com/radbas/routing.cr#routes) for the path syntax. Named routes are built with the router:

```crystal
builder.router.build("user", {id: 42}) # => "/users/42"
```

The router also lists the mapped routes, with group prefixes, e.g. to generate API docs. Each handler gives
access to the action it was mapped to:

```crystal
builder.router.routes.each do |route|
  puts "#{route.method} #{route.path} #{route.handler.action.class}" # => GET /users/:id:d ShowUser
end
```

Automatic `HEAD` and `OPTIONS` answers are not listed.

Streams and sockets are safe to send to from any fiber. `stream.send` raises `IO::Error` once the stream is closed,
and `on_close` is called when it closes. An event stream sends a comment after 15 seconds without
other writes, so proxies keep the connection open and disconnected clients are noticed. A websocket pings the client
every 30 seconds and drops it if it does not answer, calling `on_close`. Both are set with `heartbeat:`, `nil`
disables them:

```crystal
builder.sse "/events", heartbeat: 30.seconds do |stream, context|
  stream.on_close { unsubscribe(stream) }
end
```

Requests to unknown paths get `404`, wrong methods `405` with an `Allow` header. `HEAD` uses the `GET` route and
`OPTIONS` is answered with the allowed methods, unless a route for them exists.

### Responses

`context.response` is the stdlib `HTTP::Server::Response`, so `print`, `redirect` and the rest work as usual. For the common
cases it has helpers that set the content type and optionally the status:

```crystal
builder.post "/users" do |context|
  context.response.json({id: 42}, status: :created) # application/json, uses to_json
end

builder.get "/users/42" do |context|
  context.response.json { |json| json.object { json.field "id", 42 } } # or build it with a JSON::Builder
end

builder.get("/robots.txt") { |context| context.response.text("User-agent: *") } # text/plain; charset=utf-8
builder.get("/hello") { |context| context.response.html("<h1>Hello</h1>") }       # text/html; charset=utf-8
builder.get("/old") { |context| context.response.redirect("/new", :moved_permanently) }
```

`text` and `html` write their body with `to_s(io)`, so a view defined with `ECR.def_to_s` renders straight into the
response. Both also take a block that writes to the response IO:

```crystal
builder.get("/page") { |context| context.response.html(PageView.new(title: "Home")) }

builder.get "/report.txt" do |context|
  context.response.text do |io|
    rows.each { |row| io << row.name << '\n' }
  end
end
```

The response is buffered, the helpers never flush it. A body that fits in the buffer is sent with a `Content-Length`
when the action returns, a larger one is streamed chunked as the buffer fills. Call `flush` on the response (or the IO
in a `text`/`html` block) to send what was written so far right away. In a `json` block, `json.flush` does nothing,
call `context.response.flush` instead.

### Middleware

Middleware is a block, an object including `Radbas::Framework::Middleware`, or a stdlib `HTTP::Handler`:

```crystal
class TimingMiddleware
  include Radbas::Framework::Middleware

  def call(context : Radbas::Framework::Context, delegate : Radbas::Framework::Next) : Nil
    # before the action
    delegate.call(context)
    # after the action
  end
end

builder.use TimingMiddleware.new
builder.use HTTP::CompressHandler.new
builder.use do |context, delegate|
  delegate.call(context)
end
```

Mapping a route returns it, so middleware can be added to a single route as well:

```crystal
builder.post("/orders", CreateOrder.new).use IdempotencyMiddleware.new
```

Middleware added to the builder runs for every request in the order it was added, before routing. Then the matched
route runs with the middleware of its groups, outer groups first, followed by its own.

Built-in middleware: `BodyParsingMiddleware` (JSON, forms, multipart uploads, size limit), `ClientAddressMiddleware`,
`CORSMiddleware`, `RateLimitMiddleware`, `SecureHeadersMiddleware` and `TrailingSlashMiddleware`.

```crystal
builder.use Radbas::Framework::CORSMiddleware.new(origins: ["https://app.example.com"], credentials: true)
builder.use Radbas::Framework::BodyParsingMiddleware.new(max_size: 16_i64 * 1024 * 1024)

builder.post "/photos" do |context|
  context.files.fetch_all("photos").each do |file| # also context.files["avatar"] for the first one
    File.rename(file.path, "uploads/#{UUID.random}") # uploads are deleted after the request
  end
end
```

Parsed bodies are in `context.json` (JSON) and `context.form` (URL encoded and multipart fields):

```crystal
builder.post "/users" do |context|
  context.json.try(&.["name"]?) # JSON::Any?
  context.form.try(&.["name"]?) # String?
end
```

`RateLimitMiddleware` answers `429 Too Many Requests` with `Retry-After` while the key of a request is over the limit of
a `RateLimiter`, an in-memory sliding window per key. The block returns the key, `nil` lets the request pass. `count`
decides after the action whether the request was a hit; it gets the exception the action raised, if any, because the
error handler sets the status only later:

```crystal
# 5 failed logins per email and 15 minutes
limiter = Radbas::Framework::RateLimiter.new(5, 15.minutes)
failed = ->(_context : Radbas::Framework::Context, error : Exception?) { error.is_a?(LoginFailed) }
throttle = Radbas::Framework::RateLimitMiddleware.new(limiter, count: failed) do |context|
  context.json.try(&.["email"]?.try(&.as_s?.try(&.downcase)))
end
builder.post("/login", login_action).use throttle
```

`context.client_address` is the socket peer. Behind a reverse proxy, that is the proxy: `ClientAddressMiddleware`
resolves the client instead. With the proxies as addresses or CIDR ranges, it takes the rightmost `X-Forwarded-For`
entry that isn't a proxy, but only when the peer is one, as a client can forge the header:

```crystal
builder.use Radbas::Framework::ClientAddressMiddleware.new(["10.0.0.0/8", "::1"])
builder.use(Radbas::Framework::RateLimitMiddleware.new(limiter, &.client_address))
```

### Per-request data

Reopen the context to add typed properties, e.g. set by an authentication middleware:

```crystal
class HTTP::Server::Context
  property current_user : User?
end
```

### Errors

Raise a `Radbas::Framework::HTTPError` to respond with an error status. The default `CommonErrorHandler` answers with
Problem Details (RFC 9457) as `application/problem+json` and logs server errors:

```crystal
raise Radbas::Framework::HTTPError.new(:not_found, "no collection named orders")
raise Radbas::Framework::HTTPError.new(:unauthorized, headers: HTTP::Headers{"WWW-Authenticate" => "Bearer"})
```

```json
{"type":"about:blank","title":"Not Found","status":404,"detail":"no collection named orders","instance":"/api/collections/orders"}
```

The message becomes `detail` and is left out if none was given. `instance` is the request path without the query string.
Pass `type` and `title` for problem types of your own. With the default type `about:blank`, `title` is the
status description, so `title` requires a `type` (`ArgumentError` otherwise):

```crystal
raise Radbas::Framework::HTTPError.new(:forbidden, "balance too low", type: "https://example.com/probs/out-of-credit", title: "Out of credit")
```

Subclasses add members of their own by overriding `write_extensions`:

```crystal
class ValidationProblem < Radbas::Framework::HTTPError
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
builder = Radbas::Framework::ApplicationBuilder.new(error_handler: Radbas::Framework::CommonErrorHandler.new(show_details: true))
```

For other responses, pass an object including `Radbas::Framework::ErrorHandler`. The response is cleared before it is called,
unless it was already sent, CORS headers are kept.

### Testing

`radbas-framework/spec` adds a `TestClient`, which runs requests through an application in memory, without a server.
It works with any test library:

```crystal
require "spec"
require "radbas-framework/spec"

describe "users" do
  client = Radbas::Framework::TestClient.new(build_app) # your application

  it "creates a user" do
    response = client.post("/users", HTTP::Headers{"Content-Type" => "application/json"}, %({"name":"John"}))
    response.status.should eq HTTP::Status::CREATED
  end
end
```

Requests go to `#request(method, path, headers, body)` or `#get`, `#head`, `#post`, `#put`, `#patch`, `#delete` and `#options`, and return an
`HTTP::Client::Response`. Server-sent events and websockets need a real connection, serve them with `HTTP::Server` instead.

## Performance

Routing and middleware add little on top of the stdlib `HTTP::Server`: middleware chains are linked once when the
application is built, routes without params are found with one hash lookup, and a request to such a route allocates
nothing beyond what the stdlib server allocates itself.

Requests per second with `wrk -t4 -c64 -d10s`, everything on one machine (Apple M5, 10 cores), Crystal 1.22.3,
single-threaded servers built with `--release`. Runs vary by about 5%:

| server | /plaintext | /json | /users/42 | /chain |
|---|---:|---:|---:|---:|
| stdlib `HTTP::Server`, hand-written dispatch | 161570 | 155048 | 160716 | 159883 |
| radbas-framework | 162359 | 154936 | 159152 | 163147 |

`/chain` passes 5 middleware that do nothing. To run it yourself:

```sh
cd bench
shards install
./run.sh                         # requests per second, needs wrk
crystal run --release alloc.cr   # bytes allocated per request, in process
```

## Contributing

1. Fork it (<https://github.com/radbas/framework.cr/fork>)
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes (`git commit -am 'Add some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create a new Pull Request

## Contributors

- [Johannes Rabausch](https://github.com/jrabausch) - creator and maintainer
