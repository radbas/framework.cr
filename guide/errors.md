# Errors

Raise a `Radbas::Framework::HTTPError` to respond with an error status. The default `CommonErrorHandler` answers with
Problem Details (RFC 9457) as `application/problem+json`. It logs server errors and sends them with
`Cache-Control: no-store`, so caches don't keep them.

```crystal
raise Radbas::Framework::HTTPError.new(:not_found, "no collection named orders")
raise Radbas::Framework::HTTPError.new(:unauthorized, headers: HTTP::Headers{"WWW-Authenticate" => "Bearer"})
```

```json
{"type":"about:blank","title":"Not Found","status":404,"detail":"no collection named orders","instance":"/api/collections/orders"}
```

The message becomes `detail`, left out if none was given. `instance` is the request path without the query string.

## Problem types

With the default type `about:blank`, `title` is the status description, so a custom `title` requires a `type`
(`ArgumentError` otherwise):

```crystal
raise Radbas::Framework::HTTPError.new(:forbidden, "balance too low", type: "https://example.com/probs/out-of-credit", title: "Out of credit")
```

Subclasses add members by overriding `write_extensions`:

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

## Other exceptions

Other exceptions become a `500` without their message. `show_details` adds `detail`, `exception` and `backtrace`.
Never enable it in production:

```crystal
builder = Radbas::Framework::ApplicationBuilder.new(error_handler: Radbas::Framework::CommonErrorHandler.new(show_details: true))
```

## Custom handlers

For other responses, pass an object including `Radbas::Framework::ErrorHandler` as `error_handler`. The response is
cleared before it is called, unless it was already sent. CORS headers are kept.

## Mapping domain errors

Keep the domain free of HTTP: let it raise its own exceptions, and map them to `HTTPError` in an error handler that
wraps another one. The wrapper works with any handler, not only `CommonErrorHandler`, and `case` narrows each exception
to its type:

```crystal
class DomainErrorHandler
  include Radbas::Framework::ErrorHandler

  def initialize(@handler : Radbas::Framework::ErrorHandler = Radbas::Framework::CommonErrorHandler.new)
  end

  def call(context : Radbas::Framework::Context, exception : Exception) : Nil
    @handler.call(context, map(exception))
  end

  private def map(exception : Exception) : Exception
    case exception
    when NotFoundError
      Radbas::Framework::HTTPError.new(:not_found, exception.message, cause: exception)
    when UnauthenticatedError
      Radbas::Framework::HTTPError.new(:unauthorized, exception.message, cause: exception,
        headers: HTTP::Headers{"WWW-Authenticate" => "Bearer"})
    when ValidationError
      ValidationProblem.new(exception.errors) # see Problem types
    else
      exception
    end
  end
end

builder = Radbas::Framework::ApplicationBuilder.new(error_handler: DomainErrorHandler.new)
```

`cause` keeps the domain exception for logging. Exceptions left as they are become a `500`.
