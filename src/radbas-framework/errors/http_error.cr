# Raised to end a request with an HTTP error status.
#
# `CommonErrorHandler` answers it with Problem Details (RFC 9457): *message* becomes `detail`,
# *type* and *title* the members of the same name. With no *type* (`about:blank`), `title` is
# the status description, so *title* requires a *type*. *headers* are sent with the error response,
# e.g. `WWW-Authenticate` for `401` or `Allow` for `405`.
#
# ```
# raise Radbas::Framework::HTTPError.new(:not_found)
# raise Radbas::Framework::HTTPError.new(:bad_request, "missing name")
# raise Radbas::Framework::HTTPError.new(
#   :forbidden, "balance too low",
#   type: "https://example.com/probs/out-of-credit",
#   title: "Out of credit",
# )
# ```
#
# Subclasses add members to the body by overriding `#write_extensions`.
class Radbas::Framework::HTTPError < Exception
  ABOUT_BLANK = "about:blank"

  getter status : HTTP::Status
  getter headers : HTTP::Headers
  # The problem type, a URI reference.
  getter type : String
  # A short summary of the problem type.
  getter title : String
  # The message as given, `nil` if none was given.
  getter detail : String?

  def initialize(
    @status : HTTP::Status,
    message : String? = nil,
    *,
    @headers = HTTP::Headers.new,
    cause : Exception? = nil,
    type : String? = nil,
    title : String? = nil,
  )
    raise ArgumentError.new("HTTPError title requires a type") if title && !type
    description = @status.description || @status.code.to_s
    @detail = message
    @type = type || ABOUT_BLANK
    @title = title || description
    super(message || description, cause)
  end

  # Writes extension members into the Problem Details object, nothing by default.
  #
  # ```
  # class ValidationProblem < Radbas::Framework::HTTPError
  #   def initialize(@errors : Array(FieldError))
  #     super(:unprocessable_entity, "invalid input")
  #   end
  #
  #   def write_extensions(json : JSON::Builder) : Nil
  #     json.field("errors") { @errors.to_json(json) }
  #   end
  # end
  # ```
  def write_extensions(json : JSON::Builder) : Nil
  end
end
