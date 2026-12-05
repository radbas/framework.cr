# Redirects to the path without, or with *trailing_slash*, a trailing slash.
#
# Uses `308`, so clients repeat the request with the same method and body.
class Radbas::Framework::TrailingSlashMiddleware
  include Middleware

  def initialize(*, @trailing_slash = false)
  end

  def call(context : Context, delegate : Next) : Nil
    request = context.request
    path = request.path
    return delegate.call(context) if path == "/"

    target = path.rstrip('/')
    target += "/" if @trailing_slash || target.empty?
    return delegate.call(context) if target == path

    # an URI is used as given, a String would get its percent-encoding encoded again
    context.response.redirect(URI.new(path: target, query: request.query), :permanent_redirect)
  end
end
