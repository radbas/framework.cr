# Responses

`context.response` is the stdlib `HTTP::Server::Response` (`print`, `redirect`, ...), plus helpers that set the content
type and optionally the status.

```crystal
builder.post "/users" do |context|
  context.response.json({id: 42}, status: :created) # application/json, uses to_json
end

builder.get "/users/42" do |context|
  context.response.json { |json| json.object { json.field "id", 42 } } # JSON::Builder
end

builder.get("/robots.txt") { |context| context.response.text("User-agent: *") } # text/plain; charset=utf-8
builder.get("/hello") { |context| context.response.html("<h1>Hello</h1>") }       # text/html; charset=utf-8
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

## Buffering

The helpers never flush. A body that fits in the buffer is sent with a `Content-Length` when the action returns, a
larger one is sent chunked as the buffer fills. `flush` on the response, or on the IO of a `text`/`html` block, sends
what was written so far. In a `json` block `json.flush` does nothing, use `context.response.flush`.

## Entity tags

`Radbas::Framework::ETag` writes the `ETag` header and evaluates the `If-Match` and `If-None-Match` headers of a
request (RFC 9110, 13.1). The action decides what follows, e.g. `412` or `304`:

```crystal
alias ETag = Radbas::Framework::ETag

builder.put "/items/:id" do |context|
  item = items.find(context.params["id"])
  if condition = ETag::Condition.parse(context.request.headers["If-Match"]?)
    unless condition.strong_match?(ETag.strong(item.revision))
      raise Radbas::Framework::HTTPError.new(:precondition_failed)
    end
  end
  item = items.update(item, context.json)
  context.response.headers["ETag"] = ETag.strong(item.revision).to_s # "7"
  context.response.json(item)
end

builder.get "/items/:id" do |context|
  item = items.find(context.params["id"])
  etag = ETag.weak(item.revision)
  context.response.headers["ETag"] = etag.to_s # W/"7"
  condition = ETag::Condition.parse(context.request.headers["If-None-Match"]?)
  if condition.try(&.weak_match?(etag))
    context.response.status = :not_modified
  else
    context.response.json(item)
  end
end
```

`If-Match` compares strongly, so a weak tag never matches it; `If-None-Match` compares weakly. `*` matches any current
representation. A malformed header never matches, so `If-Match` fails and `If-None-Match` passes; `malformed?` tells it
apart to answer `400` instead. When the store can update atomically only if the revision is unchanged, pass the tags
from `condition.tags` to it instead of comparing in the action, so no write slips in between.
