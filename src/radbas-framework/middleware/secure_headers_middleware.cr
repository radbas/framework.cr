# Adds common security headers to every response. Pass `nil` to leave one out.
class Radbas::Framework::SecureHeadersMiddleware
  include Middleware

  def initialize(
    *,
    content_type_options : String? = "nosniff",
    strict_transport_security : String? = "max-age=31536000; includeSubDomains",
    frame_options : String? = "SAMEORIGIN",
    xss_protection : String? = "0",
    referrer_policy : String? = "no-referrer",
  )
    @headers = HTTP::Headers.new
    {
      "X-Content-Type-Options"    => content_type_options,
      "Strict-Transport-Security" => strict_transport_security,
      "X-Frame-Options"           => frame_options,
      "X-XSS-Protection"          => xss_protection,
      "Referrer-Policy"           => referrer_policy,
    }.each { |key, value| @headers[key] = value if value }
  end

  def call(context : Context, delegate : Next) : Nil
    context.response.headers.merge!(@headers)
    delegate.call(context)
  end
end
