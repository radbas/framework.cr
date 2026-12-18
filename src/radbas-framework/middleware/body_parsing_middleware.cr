# Parses JSON (including `application/*+json`) into `Context#json`, URL encoded and multipart bodies into `Context#form`.
#
# Uploaded files go to `Context#files` and are deleted after the request, also when parsing fails.
# Bodies larger than *max_size* bytes are rejected with `413`, malformed ones with `400`. A body that stalls longer
# than the read timeout of `ApplicationServer` gets `408`, and the connection closes.
#
# Add it to the routes or groups that take a body. Global middleware runs before routing, so a global one stores
# uploads for any URL and uses up the body of every request, also of routes that need the raw bytes.
class Radbas::Framework::BodyParsingMiddleware
  include Middleware

  def initialize(*, @max_size : Int64 = 8_i64 * 1024 * 1024)
  end

  def call(context : Context, delegate : Next) : Nil
    tempfiles = [] of String
    parse(context, tempfiles)
    delegate.call(context)
  ensure
    # the action may have moved them
    tempfiles.try &.each { |path| File.delete?(path) }
  end

  private def parse(context : Context, tempfiles : Array(String)) : Nil
    request = context.request
    return unless (body = request.body) && (content_type = request.headers["Content-Type"]?)
    raise HTTPError.new(:payload_too_large) if (request.content_length || 0) > @max_size

    # one byte more than allowed, to tell a body of exactly max_size from a larger one
    io = IO::Sized.new(body, @max_size + 1)
    media_type = MIME::MediaType.parse(content_type)
    case media_type.media_type
    when "application/json", .ends_with?("+json")
      context.json = JSON.parse(read(io))
    when "application/x-www-form-urlencoded"
      context.form = URI::Params.parse(read(io))
    when "multipart/form-data"
      parse_multipart(context, io, media_type["boundary"]?, tempfiles)
    end
  rescue ex : IO::TimeoutError
    raise HTTPError.new(:request_timeout, "Request body timed out", cause: ex,
      headers: HTTP::Headers{"Connection" => "close"})
  rescue ex : JSON::ParseException | HTTP::FormData::Error | MIME::Error | MIME::Multipart::Error
    raise HTTPError.new(:payload_too_large) if io.try(&.read_remaining.zero?)
    raise HTTPError.new(:bad_request, "Malformed request body", cause: ex)
  end

  private def read(io : IO::Sized) : String
    data = io.gets_to_end
    raise HTTPError.new(:payload_too_large) if data.bytesize > @max_size
    data
  end

  private def parse_multipart(context : Context, io : IO, boundary : String?, tempfiles : Array(String)) : Nil
    raise HTTP::FormData::Error.new("Missing boundary") unless boundary
    form = context.form = URI::Params.new
    HTTP::FormData.parse(io, boundary) do |part|
      if filename = part.filename
        context.files.add(part.name, store(part, filename, tempfiles))
      else
        form.add(part.name, part.body.gets_to_end)
      end
    end
  end

  # Copies the part into a temporary file. The file is tracked before copying,
  # so it is deleted even if the body is too large or the client goes away.
  private def store(part : HTTP::FormData::Part, filename : String, tempfiles : Array(String)) : UploadedFile
    tempfile = File.tempfile("upload-", nil)
    tempfiles << tempfile.path
    size = IO.copy(part.body, tempfile)
    UploadedFile.new(tempfile.path, filename, part.headers["Content-Type"]?, size)
  ensure
    tempfile.try(&.close)
  end
end
