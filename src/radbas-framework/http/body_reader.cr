# Reads a request body capped at a maximum size, e.g. to parse JSON straight into a type:
#
# ```
# input = Radbas::Framework::BodyReader.read(context.request, max_size: 64_i64 * 1024) do |io|
#   CreateItemInput.new(JSON::PullParser.new(io))
# end
# ```
#
# The block gets an IO that ends after *max_size* bytes. Bodies larger than that are rejected with `413`, also when the
# block parsed a complete document before the limit. JSON, form and multipart errors are rejected with `400`, and a
# body that stalls longer than the read timeout of `ApplicationServer` gets `408`, and the connection closes. Other
# exceptions raised by the block pass through. The body can be read only once.
#
# Use it in actions that skip `BodyParsingMiddleware`, which reads bodies with it as well.
module Radbas::Framework::BodyReader
  DEFAULT_MAX_SIZE = 8_i64 * 1024 * 1024

  def self.read(request : Request, *, max_size : Int64 = DEFAULT_MAX_SIZE, & : IO -> T) : T forall T
    raise HTTPError.new(:bad_request, "Missing request body") unless body = request.body
    raise HTTPError.new(:payload_too_large) if (request.content_length || 0) > max_size

    # one byte more than allowed, to tell a body of exactly max_size from a larger one
    io = IO::Sized.new(body, max_size + 1)
    result = yield io
    raise HTTPError.new(:payload_too_large) if io.read_remaining.zero?
    result
  rescue ex : IO::TimeoutError
    raise HTTPError.new(:request_timeout, "Request body timed out", cause: ex,
      headers: HTTP::Headers{"Connection" => "close"})
  rescue ex : JSON::ParseException | HTTP::FormData::Error | MIME::Error | MIME::Multipart::Error
    raise HTTPError.new(:payload_too_large) if io.try(&.read_remaining.zero?)
    raise HTTPError.new(:bad_request, "Malformed request body", cause: ex)
  end
end
