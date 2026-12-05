# :nodoc:
# Discards the body of a `HEAD` response, but sets the `Content-Length` the `GET` response would have.
class Radbas::Framework::BodylessOutput < IO
  def self.install(response : Response) : Nil
    response.output = new(response)
  end

  def initialize(@response : Response)
    @closed = false
    @original_output = @response.output
    @out_count = 0
  end

  def read(slice : Bytes)
    raise NotImplementedError.new("read from HTTP::Server::Response not possible")
  end

  def write(slice : Bytes) : Nil
    @out_count += slice.bytesize
  end

  def close : Nil
    return if closed?
    @closed = true
    status = @response.status
    set_content_length = !(status.not_modified? || status.no_content? || status.informational?)
    if set_content_length && !@response.headers.has_key?("Content-Length")
      @response.content_length = @out_count
    end
    super
    @original_output.close
  end

  def closed? : Bool
    @closed
  end
end
