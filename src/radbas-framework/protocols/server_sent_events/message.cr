# An event. Line breaks in *data* are sent as separate data lines, the client joins them again.
# *retry* tells the client how long to wait before reconnecting.
record Radbas::Framework::ServerSentEvents::Message,
  data : String,
  event : String? = nil,
  id : String? = nil,
  retry : Time::Span? = nil do
  def to_s(io : IO) : Nil
    raise ArgumentError.new("Event must not contain line breaks") if event.try(&.matches?(/[\r\n]/))
    raise ArgumentError.new("Id must not contain line breaks or NUL") if id.try(&.matches?(/[\r\n\0]/))

    io << "event: " << event << '\n' if event
    io << "id: " << id << '\n' if id
    retry.try { |span| io << "retry: " << span.total_milliseconds.to_i64 << '\n' }
    data.split(/\r\n|\r|\n/) { |line| io << "data: " << line << '\n' }
    io << '\n'
  end
end
