# Streaming

Server-sent events and websockets. Both are mapped like other [routes](routing.md) and accept `name:`.

```crystal
builder.sse "/events" do |stream, context|
  stream.send("hello", event: "greeting")
  stream.on_close { unsubscribe(stream) }
end

builder.ws "/socket" do |socket, context|
  socket.on_message { |message| socket.send(message) }
end
```

Streams and sockets are safe to send to from any fiber. `on_close` is called when the connection closes, after which
`stream.send` raises `IO::Error`.

## Heartbeat

An event stream sends a comment after 15 seconds without other writes, so proxies keep the connection open and
disconnected clients are noticed. A websocket pings the client every 30 seconds and drops it, calling `on_close`, if
it does not answer. Change the interval with `heartbeat:`, `nil` disables it:

```crystal
builder.sse "/events", heartbeat: 30.seconds do |stream, context|
  # ...
end
```

`TestClient` cannot serve either, see [Testing](testing.md).
