# The built application, an `HTTP::Handler` for `HTTP::Server` or `ApplicationServer`.
#
# Runs the global middleware, then the matched route. Answers exceptions with the error handler,
# and drops the body of `HEAD` responses. Built by `ApplicationBuilder#build`.
class Radbas::Framework::Application
  include HTTP::Handler

  # The routes of the application, for listing them and generating URLs. Frozen: changes raise `FrozenError`.
  getter routes : RouteCollection

  # :nodoc:
  def initialize(@routes : RouteCollection, middleware : Array(MiddlewareLike), @error_handler : ErrorHandler)
    @pipeline = Pipeline.new(middleware, Dispatcher.new(@routes))
  end

  def call(context : Context) : Nil
    BodylessOutput.install(context.response) if context.request.ignore_body?
    @pipeline.call(context)
  rescue exception : HTTP::Server::ClientError
    Log.debug(exception: exception.cause) { exception.message }
  rescue exception
    response = context.response
    unless response.closed? || response.headers_sent?
      reset(response)
      BodylessOutput.install(response) if context.request.ignore_body?
    end
    @error_handler.call(context, exception)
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
