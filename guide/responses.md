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
