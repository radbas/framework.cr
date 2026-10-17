# Runs the action of the matched route.
#
# Raises `404` if no route matched, and `405` if the path matched but the method did not.
# `OPTIONS` requests without their own route are answered with the allowed methods (RFC 9110, 9.3.7).
class Radbas::EndpointMiddleware
  include Middleware

  def call(context : Context, delegate : Next) : Nil
    return delegate.call(context) unless route = context.route
    if handler = route.handler
      return handler.call(context)
    end

    allowed_methods = route.allowed_methods
    raise HTTPError.new(:not_found) if allowed_methods.empty?

    allow = (allowed_methods | ["OPTIONS"]).join(", ")
    if context.request.method == "OPTIONS"
      context.response.status = :no_content
      context.response.headers["Allow"] = allow
    else
      raise HTTPError.new(:method_not_allowed, headers: HTTP::Headers{"Allow" => allow})
    end
  end
end
