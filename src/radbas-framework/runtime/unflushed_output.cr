# :nodoc:
# Forwards writes to *io*, but not flushes.
#
# `JSON::Builder` flushes at the end of a document, which would send the headers of a response
# before its `Content-Length` is known and make it chunked.
class Radbas::Framework::UnflushedOutput < IO
  def initialize(@io : IO)
  end

  def read(slice : Bytes)
    raise NotImplementedError.new("read from HTTP::Server::Response not possible")
  end

  def write(slice : Bytes) : Nil
    @io.write(slice)
  end

  def flush : Nil
  end
end
