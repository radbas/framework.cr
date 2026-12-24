# Parses JSON (including `application/*+json`) into `Context#json`, URL encoded and multipart bodies into `Context#form`.
#
# Uploaded files go to `Context#files` and are deleted after the request, also when parsing fails.
# Bodies larger than *max_size* bytes are rejected with `413`, malformed ones with `400`. A body that stalls longer
# than the read timeout of `ApplicationServer` gets `408`, and the connection closes.
#
# Add it to the routes or groups that take a body. Global middleware runs before routing, so a global one stores
# uploads for any URL and uses up the body of every request, also of routes that need the raw bytes. Actions that
# parse the body themselves, e.g. straight into a type, can read it with `BodyReader` instead.
class Radbas::Framework::BodyParsingMiddleware
  include Middleware

  def initialize(*, @max_size : Int64 = BodyReader::DEFAULT_MAX_SIZE)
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
    return unless request.body && (content_type = request.headers["Content-Type"]?)

    BodyReader.read(request, max_size: @max_size) do |io|
      media_type = MIME::MediaType.parse(content_type)
      case media_type.media_type
      when "application/json", .ends_with?("+json")
        context.json = JSON.parse(io.gets_to_end)
      when "application/x-www-form-urlencoded"
        context.form = URI::Params.parse(io.gets_to_end)
      when "multipart/form-data"
        parse_multipart(context, io, media_type["boundary"]?, tempfiles)
      end
    end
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
