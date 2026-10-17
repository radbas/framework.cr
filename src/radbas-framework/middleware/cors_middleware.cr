# Adds CORS headers and answers preflight requests.
#
# *origin* is `*` or a single origin. *credentials* (cookies, auth headers) requires a single origin.
class Radbas::CORSMiddleware
  include Middleware

  def initialize(
    @origin = "*",
    @methods = "GET, HEAD, POST, PUT, PATCH, DELETE",
    @headers = "*",
    @expose_headers : String? = nil,
    @credentials = false,
    @max_age = 1.day,
  )
  end

  def call(context : Context, delegate : Next) : Nil
    request = context.request
    headers = context.response.headers
    headers["Access-Control-Allow-Origin"] = @origin
    headers["Access-Control-Allow-Credentials"] = "true" if @credentials

    unless request.method == "OPTIONS" && request.headers.has_key?("Access-Control-Request-Method")
      if expose_headers = @expose_headers
        headers["Access-Control-Expose-Headers"] = expose_headers
      end
      return delegate.call(context)
    end

    headers["Access-Control-Allow-Methods"] = @methods
    headers["Access-Control-Allow-Headers"] = @headers
    headers["Access-Control-Max-Age"] = @max_age.total_seconds.to_i.to_s
    context.response.status = :no_content
  end
end
