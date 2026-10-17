# Responds with a JSON error, e.g. `{"status":404,"message":"Not Found"}`.
#
# Server errors are logged. Their message is only sent if *show_details* is set, which also adds the backtrace.
class Radbas::CommonErrorHandler
  include ErrorHandler

  def initialize(@logger : ::Log = Log, @show_details = false)
  end

  def call(context : Context, exception : Exception) : Nil
    if exception.is_a?(HTTP::Server::ClientError)
      return @logger.debug(exception: exception.cause) { exception.message }
    end

    status = exception.is_a?(HTTPError) ? exception.status : HTTP::Status::INTERNAL_SERVER_ERROR
    @logger.error(exception: exception) { "Unhandled exception" } if status.server_error?

    response = context.response
    # too late for an error response, the client gets a truncated one
    return if response.closed? || response.headers_sent?

    reset(response)
    response.status = status
    response.headers.merge!(exception.headers) if exception.is_a?(HTTPError)
    response.content_type = "application/json"
    # the reset dropped the output of `HeadHandler`
    return if context.request.ignore_body?

    message = exception.message if exception.is_a?(HTTPError) || @show_details
    {
      status:  status.code,
      message: message || status.description,
      details: (exception.inspect_with_backtrace.lines.map(&.strip) if @show_details),
    }.to_json(response)
  end

  # Clears the response, but keeps CORS headers, otherwise browsers hide the error from scripts.
  private def reset(response : Response) : Nil
    headers = response.headers.select do |key, _|
      key = key.downcase
      key.starts_with?("access-control-") || key == "vary"
    end
    response.reset
    headers.each { |key, values| response.headers[key] = values }
  end
end
