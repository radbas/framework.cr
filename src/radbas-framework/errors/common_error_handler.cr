# Responds with Problem Details (RFC 9457) as `application/problem+json`, e.g.
#
# ```json
# {"type":"about:blank","title":"Not Found","status":404,"detail":"no collection named orders","instance":"/api/collections/orders"}
# ```
#
# `instance` is the request path without the query string. An `HTTPError` adds its extension
# members, see `HTTPError#write_extensions`.
#
# Server errors are logged. Exceptions other than `HTTPError` only get `type`, `title`, `status` and `instance`,
# unless *show_details* is set, which adds `detail` (the message), `exception` (the class name) and `backtrace`.
class Radbas::Framework::CommonErrorHandler
  include ErrorHandler

  def initialize(*, @logger : ::Log = Log, @show_details = false)
  end

  def call(context : Context, exception : Exception) : Nil
    status = exception.is_a?(HTTPError) ? exception.status : HTTP::Status::INTERNAL_SERVER_ERROR
    @logger.error(exception: exception) { "Unhandled exception" } if status.server_error?

    response = context.response
    # too late for an error response, the client gets a truncated one
    return if response.closed? || response.headers_sent?

    response.status = status
    response.headers.merge!(exception.headers) if exception.is_a?(HTTPError)
    response.content_type = "application/problem+json"
    write_problem(response, exception, status, context.request.path)
  end

  private def write_problem(io : IO, exception : Exception, status : HTTP::Status, instance : String) : Nil
    JSON.build(io) do |json|
      json.object do
        if exception.is_a?(HTTPError)
          json.field "type", exception.type
          json.field "title", exception.title
          json.field "status", status.code
          exception.detail.try { |detail| json.field "detail", detail }
          json.field "instance", instance
          exception.write_extensions(json)
        else
          json.field "type", HTTPError::ABOUT_BLANK
          json.field "title", status.description
          json.field "status", status.code
          exception.message.try { |detail| json.field "detail", detail } if @show_details
          json.field "instance", instance
          if @show_details
            json.field "exception", exception.class.name
            json.field "backtrace", exception.backtrace? || [] of String
          end
        end
      end
    end
  end
end
