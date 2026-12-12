# Answers `429 Too Many Requests` with `Retry-After` while the key of a request is over the limit
# of a `RateLimiter`.
#
# The block returns the key of a request, e.g. the client address or a user name; a request
# without one (`nil`) passes unlimited. After the rest of the chain ran, *count* decides whether
# the request counts as a hit: it gets the context and the exception the chain raised, if any. By
# default every request counts.
#
# The middleware runs before the error handler, so the status of an exception isn't set on the
# response yet: *count* sees the exception instead.
#
# A request counts while it runs and is taken back if *count* returns false, so concurrent
# requests can't all pass the limit before one of them is counted.
#
# ```
# # 5 failed logins per user name and 15 minutes
# limiter = Radbas::Framework::RateLimiter.new(5, 15.minutes)
# builder.group "" do |group|
#   count = ->(_context : Radbas::Framework::Context, error : Exception?) {
#     error.as?(Radbas::Framework::HTTPError).try(&.status.unauthorized?) || false
#   }
#   group.add(Radbas::Framework::RateLimitMiddleware.new(limiter, count: count) do |context|
#     context.json.try(&.["name"]?.try(&.as_s?))
#   end)
#   group.post "/login", login_action
# end
# ```
class Radbas::Framework::RateLimitMiddleware
  include Middleware

  alias Key = Proc(Context, String?)
  alias Count = Proc(Context, Exception?, Bool)

  private EVERY = ->(_context : Context, _error : Exception?) { true }

  def initialize(@limiter : RateLimiter, *, @count : Count = EVERY, &@key : Key)
  end

  def call(context : Context, delegate : Next) : Nil
    return delegate.call(context) unless key = @key.call(context)
    now = Time.instant
    if wait = @limiter.acquire(key, now)
      seconds = {wait.total_seconds.ceil.to_i, 1}.max.to_s
      raise HTTPError.new(:too_many_requests, "too many requests, retry in #{seconds} seconds",
        headers: HTTP::Headers{"Retry-After" => seconds})
    end

    begin
      delegate.call(context)
    rescue error
      @limiter.release(key, now) unless @count.call(context, error)
      raise error
    end
    @limiter.release(key, now) unless @count.call(context, nil)
  end
end
