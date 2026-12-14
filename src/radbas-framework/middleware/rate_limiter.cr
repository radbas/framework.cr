# Counts hits per key in a sliding window, in memory: a key may have *limit* hits per *period*.
#
# Safe to share between threads. Each key keeps at most *limit* hits, and keys without a hit in
# the last *period* are dropped now and then, so memory stays bounded by the keys active in one
# period. Counts are per process and lost on restart.
#
# ```
# limiter = Radbas::Framework::RateLimiter.new(5, 15.minutes)
# limiter.hit("john@example.com")
# limiter.exceeded?("john@example.com") # => nil, or the time until the next hit is allowed
# ```
class Radbas::Framework::RateLimiter
  getter limit : Int32
  getter period : Time::Span

  @hits = {} of String => Deque(Time::Instant)
  @mutex = Mutex.new
  @pruned_at : Time::Instant? = nil

  def initialize(@limit : Int32, @period : Time::Span)
    raise ArgumentError.new("rate limit must be positive") unless @limit > 0
    raise ArgumentError.new("rate limit period must be positive") unless @period.positive?
  end

  # Records a hit of *key* at *now*.
  def hit(key : String, now : Time::Instant = Time.instant) : Nil
    @mutex.synchronize do
      prune(now)
      hits = @hits[key] ||= Deque(Time::Instant).new
      expire(hits, now)
      hits << now
      # the oldest hit beyond the limit never decides when the key is free again
      hits.shift if hits.size > @limit
    end
  end

  # How long until *key* may have its next hit, `nil` if it may now.
  def exceeded?(key : String, now : Time::Instant = Time.instant) : Time::Span?
    @mutex.synchronize do
      prune(now)
      return unless hits = @hits[key]?
      expire(hits, now)
      if hits.empty?
        @hits.delete(key)
        return
      end
      hits.first + @period - now if hits.size >= @limit
    end
  end

  # Records a hit of *key* at *now*, unless it is over the limit: then how long until it may have
  # its next hit, `nil` once the hit is recorded. Checks and records at once, so concurrent
  # callers can't all pass before one of them is counted.
  def acquire(key : String, now : Time::Instant = Time.instant) : Time::Span?
    @mutex.synchronize do
      prune(now)
      hits = @hits[key] ||= Deque(Time::Instant).new
      expire(hits, now)
      return hits.first + @period - now if hits.size >= @limit
      hits << now
      nil
    end
  end

  # Takes back the hit of *key* recorded at *at*, e.g. by `acquire` for a request that didn't count.
  def release(key : String, at : Time::Instant) : Nil
    @mutex.synchronize do
      return unless hits = @hits[key]?
      hits.index(at).try { |index| hits.delete_at(index) }
    end
  end

  # Forgets the hits of *key*.
  def reset(key : String) : Nil
    @mutex.synchronize { @hits.delete(key) }
  end

  # The number of keys with hits, e.g. to check that memory stays bounded.
  def size : Int32
    @mutex.synchronize { @hits.size }
  end

  private def expire(hits : Deque(Time::Instant), now : Time::Instant) : Nil
    while (first = hits.first?) && now - first >= @period
      hits.shift
    end
  end

  # Drops idle keys, at most once per period, so a hit costs O(1) on average.
  private def prune(now : Time::Instant) : Nil
    pruned_at = @pruned_at
    return if pruned_at && now - pruned_at < @period
    @pruned_at = now
    @hits.reject! { |_, hits| (last = hits.last?).nil? || now - last >= @period }
  end
end
