# Raised to end a request with an HTTP error status.
#
# The message defaults to the status description. *headers* are sent with the error response,
# e.g. `WWW-Authenticate` for `401` or `Allow` for `405`.
#
# ```
# raise Radbas::HTTPError.new(:not_found)
# raise Radbas::HTTPError.new(:bad_request, "missing name")
# ```
class Radbas::HTTPError < Exception
  getter status : HTTP::Status
  getter headers : HTTP::Headers

  def initialize(
    @status : HTTP::Status,
    message : String? = nil,
    @headers = HTTP::Headers.new,
    cause : Exception? = nil,
  )
    super(message || @status.description, cause)
  end
end
