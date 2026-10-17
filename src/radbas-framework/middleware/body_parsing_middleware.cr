# Parses JSON (including `application/*+json`), URL encoded and multipart bodies into `Context#body`.
#
# Uploaded files go to `Context#files` and are deleted after the request.
# Bodies larger than *max_size* bytes are rejected with `413`, malformed ones with `400`.
class Radbas::BodyParsingMiddleware
  include Middleware

  def initialize(@max_size : Int64 = 8_i64 * 1024 * 1024)
  end

  def call(context : Context, delegate : Next) : Nil
    parse(context)
    delegate.call(context)
  ensure
    # the action may have moved them
    context.files.each_value { |file| File.delete?(file.path) }
  end

  private def parse(context : Context) : Nil
    request = context.request
    return unless (body = request.body) && (content_type = request.headers["Content-Type"]?)
    raise HTTPError.new(:payload_too_large) if (request.content_length || 0) > @max_size

    # one byte more than allowed, to tell a body of exactly max_size from a larger one
    io = IO::Sized.new(body, @max_size + 1)
    media_type = MIME::MediaType.parse(content_type)
    case media_type.media_type
    when "application/json", .ends_with?("+json")
      context.body = JSON.parse(read(io))
    when "application/x-www-form-urlencoded"
      context.body = URI::Params.parse(read(io))
    when "multipart/form-data"
      parse_multipart(context, io, media_type["boundary"]?)
    end
  rescue ex : JSON::ParseException | HTTP::FormData::Error | MIME::Error | MIME::Multipart::Error
    raise HTTPError.new(:payload_too_large) if io.try(&.read_remaining.zero?)
    raise HTTPError.new(:bad_request, "Malformed request body", cause: ex)
  end

  private def read(io : IO::Sized) : String
    data = io.gets_to_end
    raise HTTPError.new(:payload_too_large) if data.bytesize > @max_size
    data
  end

  private def parse_multipart(context : Context, io : IO, boundary : String?) : Nil
    raise HTTP::FormData::Error.new("Missing boundary") unless boundary
    params = context.body = URI::Params.new
    HTTP::FormData.parse(io, boundary) do |part|
      if part.filename
        context.files[part.name]?.try { |file| File.delete?(file.path) }
        context.files[part.name] = File.tempfile("upload") { |file| IO.copy(part.body, file) }
      else
        params.add(part.name, part.body.gets_to_end)
      end
    end
  end
end
