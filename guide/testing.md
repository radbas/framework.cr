# Testing

`radbas-framework/spec` adds `TestClient`, which runs requests through an application in memory, without a server.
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

Requests go through `request(method, path, headers, body)` or `get`, `head`, `post`, `put`, `patch`, `delete` and
`options`, and return an `HTTP::Client::Response`. [Server-sent events and websockets](streaming.md) need a real
connection: serve them with `HTTP::Server`.
