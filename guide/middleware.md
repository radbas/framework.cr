# Middleware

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

## Order

Middleware added to the builder runs for every request, in the order it was added, before routing. Then the matched
route runs with the middleware of its [groups](routing.md#groups), outer groups first, followed by its own. Global
middleware sees the [matched route](routing.md#matched-route) once `delegate.call` returns.

## Per-request data

Reopen the context to add typed properties, e.g. set by an authentication middleware:

```crystal
class HTTP::Server::Context
  property current_user : User?
end
```

## Built-in middleware

Options not covered here are in the API docs.

### BodyParsingMiddleware

Parses JSON into `context.json` (`JSON::Any?`), URL encoded and multipart fields into `context.form`, and uploads into
`context.files`. Bodies over `max_size` (default 8 MiB) get `413`, malformed ones `400`.

Add it to the groups or routes that take a body, not to the builder. Global middleware runs before routing, so a
global `BodyParsingMiddleware` stores uploads for any URL, also unknown ones and those behind group middleware such as
authentication, and uses up the body of every request, so a route that needs the raw bytes (e.g. to verify a webhook
signature) can't read them. Per group, each can have its own `max_size`:

```crystal
builder.group "/api" do |api|
  api.use Radbas::Framework::BodyParsingMiddleware.new(max_size: 1_i64 * 1024 * 1024)
  api.post "/items", CreateItem.new
end

builder.group "/gallery" do |gallery|
  gallery.use AuthMiddleware.new
  gallery.use Radbas::Framework::BodyParsingMiddleware.new(max_size: 64_i64 * 1024 * 1024)
  gallery.post "/photos" do |context|
    context.form.try(&.["title"]?)                   # String?
    context.files.fetch_all("photos").each do |file| # context.files["avatar"] for the first one
      File.rename(file.path, "uploads/#{UUID.random}") # uploads are deleted after the request
    end
  end
end
```

An action that parses the body itself, e.g. straight into a `JSON::Serializable` type, or that needs the raw bytes,
leaves the middleware off its route and reads the body with `Radbas::Framework::BodyReader`. It caps the body at
`max_size` with the same `413`, `400` and `408` answers, and builds neither a `JSON::Any` nor an intermediate string.
Missing or mistyped attributes get `400`. Put `AllowContentTypeMiddleware` in front for `415`:

```crystal
builder.post "/items" do |context|
  input = Radbas::Framework::BodyReader.read(context.request, max_size: 64_i64 * 1024) do |io|
    CreateItemInput.new(JSON::PullParser.new(io))
  end
  context.response.json(items.create(input))
end
```

Bodies of other content types are left alone, add `AllowContentTypeMiddleware` to reject them. A body that stalls
past the [read timeout](../README.md#timeouts) gets `408`.

### AllowContentTypeMiddleware

Answers `415 Unsupported Media Type` with an `Accept` header for a request body whose media type isn't listed, or that
has no `Content-Type`. Parameters such as `charset` and the case are ignored, wildcards aren't supported. Requests
without a body pass, whether one is required is up to the action:

```crystal
builder.group "/api" do |api|
  api.use Radbas::Framework::AllowContentTypeMiddleware.new("application/json", "application/merge-patch+json")
  api.patch "/items/:id", UpdateItem.new
end
```

Add it to groups or routes, before `BodyParsingMiddleware`, so a body of the wrong type gets `415` without being read.

### CORSMiddleware

Adds CORS headers and answers preflight requests:

```crystal
builder.use Radbas::Framework::CORSMiddleware.new(origins: ["https://app.example.com"], credentials: true)
```

### RemoteAddressMiddleware

`context.remote_address` is the socket peer, behind a reverse proxy that is the proxy. Given the proxies as addresses
or CIDR ranges, this middleware overwrites it with the rightmost `X-Forwarded-For` entry that isn't a proxy, but only
when the peer is one, as clients can forge the header:

```crystal
builder.use Radbas::Framework::RemoteAddressMiddleware.new(["10.0.0.0/8", "::1"])
```

### RateLimitMiddleware

Answers `429 Too Many Requests` with `Retry-After` while the key of a request is over the limit of a `RateLimiter`, an
in-memory sliding window per key. The block returns the key, `nil` lets the request pass:

```crystal
limiter = Radbas::Framework::RateLimiter.new(100, 1.minute)
builder.use(Radbas::Framework::RateLimitMiddleware.new(limiter, &.remote_address.as?(Socket::IPAddress).try(&.address)))
```

`count` decides after the action whether the request was a hit. It gets the exception the action raised, if any,
because the [error handler](errors.md) sets the status only later:

```crystal
# 5 failed logins per email and 15 minutes
limiter = Radbas::Framework::RateLimiter.new(5, 15.minutes)
failed = ->(_context : Radbas::Framework::Context, error : Exception?) { error.is_a?(LoginFailed) }
throttle = Radbas::Framework::RateLimitMiddleware.new(limiter, count: failed) do |context|
  context.json.try(&.["email"]?.try(&.as_s?.try(&.downcase)))
end
builder.post("/login", login_action).use throttle
```

### SecureHeadersMiddleware

Adds `X-Content-Type-Options`, `Strict-Transport-Security`, `X-Frame-Options`, `X-XSS-Protection` and
`Referrer-Policy` with common defaults. Pass `nil` for one to leave it out.

### TrailingSlashMiddleware

Redirects with `308` to the path without a trailing slash, or with one if `trailing_slash: true`.
