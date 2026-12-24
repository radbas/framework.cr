# Responds with Problem Details (RFC 9457) as `application/problem+json`, e.g.
#
# ```json
# {"type":"about:blank","title":"Not Found","status":404,"detail":"no collection named orders","instance":"/api/collections/orders"}
# ```
#
# `instance` is the request path without the query string. An `HTTPError` adds its extension
# members, see `HTTPError#write_extensions`.
#
# Server errors are logged and sent with `Cache-Control: no-store`. Exceptions other than `HTTPError` only get `type`,
# `title`, `status` and `instance`, unless *show_details* is set, which adds `detail` (the message), `exception`
# (the class name) and `backtrace`.
class Radbas::Framework::CommonErrorHandler
  include ErrorHandler

  def initialize(*, @logger : ::Log = Log, @show_details = false)
  end

  def call(context : Context, exception : Exception) : Nil
    problem = exception.as?(HTTPError) ||
              HTTPError.new(:internal_server_error, (exception.message if @show_details), cause: exception)
    @logger.error(exception: exception) { "Unhandled exception" } if problem.status.server_error?

    response = context.response
    # too late for an error response, the client gets a truncated one
    return if response.closed? || response.headers_sent?

    response.status = problem.status
    # a server error is transient, caches must not keep it
    response.headers["Cache-Control"] = "no-store" if problem.status.server_error?
    response.headers.merge!(problem.headers)
    response.content_type = "application/problem+json"
    JSON.build(response) do |json|
      json.object do
        json.field "type", problem.type
        json.field "title", problem.title
        json.field "status", problem.status.code
        problem.detail.try { |detail| json.field "detail", detail }
        json.field "instance", context.request.path
        problem.write_extensions(json)
        write_details(json, exception) if @show_details && !exception.is_a?(HTTPError)
      end
    end
  end

  private def write_details(json : JSON::Builder, exception : Exception) : Nil
    json.field "exception", exception.class.name
    json.field "backtrace", exception.backtrace? || [] of String
  end
end
