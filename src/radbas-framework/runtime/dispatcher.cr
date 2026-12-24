# :nodoc:
# Matches the request and runs the route.
#
# Raises `404` if no route matched, and `405` if the path matched but the method did not.
# `OPTIONS` requests without their own route are answered with the allowed methods (RFC 9110, 9.3.7).
class Radbas::Framework::Dispatcher
  include Action

  def initialize(@routes : RouteCollection)
  end

  def call(context : Context) : Nil
    result = @routes.match(context.request)
    if route = result.handler
      # matches without params keep the empty default
      result.params?.try { |params| context.params = Params.new(params) }
      context.route = route
      return route.call(context)
    end

    allowed_methods = result.allowed_methods? || raise HTTPError.new(:not_found)

    allow = (allowed_methods | ["OPTIONS"]).join(", ")
    unless context.request.method == "OPTIONS"
      raise HTTPError.new(:method_not_allowed, headers: HTTP::Headers{"Allow" => allow})
    end
    context.response.status = :no_content
    context.response.headers["Allow"] = allow
  end
end
