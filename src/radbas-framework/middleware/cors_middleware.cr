# Adds CORS headers and answers preflight requests.
#
# *origins* is `["*"]` for any origin, or a list of origins like `https://example.com:8443`.
# A matching `Origin` is sent back, requests from other origins get no CORS headers.
#
# `*` in *methods* and *headers* allows whatever the preflight asks for. The requested values are
# sent back instead of `*`, because browsers ignore `*` for requests with *credentials*
# (cookies, auth headers) and never apply it to `Authorization`.
#
# Raises `ArgumentError` for an invalid origin, and for *credentials* with any origin or with
# `*` in *expose_headers*, which browsers would reject.
class Radbas::Framework::CORSMiddleware
  include Middleware

  private WILDCARD = "*"

  @origins : Array(String)
  @expose_headers : String?

  def initialize(
    *,
    origins : Array(String) = [WILDCARD],
    @methods : Array(String) = %w[GET HEAD POST PUT PATCH DELETE],
    @headers : Array(String) = [WILDCARD],
    expose_headers : Array(String) = [] of String,
    @credentials = false,
    @max_age : Time::Span = 1.day,
  )
    @origins = origins.includes?(WILDCARD) ? [WILDCARD] : origins.map { |origin| normalize_origin(origin) }
    if @credentials && any_origin?
      raise ArgumentError.new("CORS credentials require a list of origins")
    end
    if @credentials && expose_headers.includes?(WILDCARD)
      raise ArgumentError.new("CORS credentials require a list of exposed headers")
    end
    @expose_headers = expose_headers.join(", ") unless expose_headers.empty?
  end

  def call(context : Context, delegate : Next) : Nil
    request = context.request
    headers = context.response.headers
    # the response depends on the origin, also for caches
    headers.add("Vary", "Origin") unless any_origin?
    return delegate.call(context) unless origin = allowed_origin(request)

    headers["Access-Control-Allow-Origin"] = origin
    headers["Access-Control-Allow-Credentials"] = "true" if @credentials
    unless preflight?(request)
      @expose_headers.try { |expose_headers| headers["Access-Control-Expose-Headers"] = expose_headers }
      return delegate.call(context)
    end

    allow(headers, "Access-Control-Allow-Methods", @methods, request, "Access-Control-Request-Method")
    allow(headers, "Access-Control-Allow-Headers", @headers, request, "Access-Control-Request-Headers")
    headers["Access-Control-Max-Age"] = @max_age.total_seconds.to_i.to_s
    context.response.status = :no_content
  end

  private def any_origin? : Bool
    @origins.first? == WILDCARD
  end

  private def allowed_origin(request : Request) : String?
    return WILDCARD if any_origin?
    origin = request.headers["Origin"]?
    origin if origin && @origins.includes?(origin.downcase)
  end

  private def preflight?(request : Request) : Bool
    request.method == "OPTIONS" && request.headers.has_key?("Access-Control-Request-Method")
  end

  # Sends *allowed*, or for `*` the values the preflight requested in *request_header*.
  private def allow(headers : HTTP::Headers, name : String, allowed : Array(String), request : Request, request_header : String) : Nil
    unless allowed.includes?(WILDCARD)
      headers[name] = allowed.join(", ") unless allowed.empty?
      return
    end
    headers.add("Vary", request_header)
    request.headers[request_header]?.try { |requested| headers[name] = requested }
  end

  # Browsers send the origin as `scheme://host[:port]`, lowercase and without path.
  private def normalize_origin(origin : String) : String
    uri = URI.parse(origin)
    origin_only = uri.path.empty? && uri.query.nil? && uri.fragment.nil? && uri.user.nil?
    raise invalid_origin(origin) unless uri.scheme && uri.host.presence && origin_only
    origin.downcase
  rescue URI::Error
    raise invalid_origin(origin)
  end

  private def invalid_origin(origin : String) : ArgumentError
    ArgumentError.new("Invalid CORS origin #{origin.inspect}, expected scheme://host[:port]")
  end
end
