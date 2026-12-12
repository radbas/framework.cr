require "../../spec_helper"

private def limited_app(limiter : Radbas::Framework::RateLimiter) : Radbas::Framework::Application
  build_app do |builder|
    builder.group "" do |group|
      count = ->(context : Context, error : Exception?) {
        error.as?(Radbas::Framework::HTTPError).try(&.status.unauthorized?) || context.response.status.forbidden?
      }
      group.add(Radbas::Framework::RateLimitMiddleware.new(limiter, count: count) do |context|
        context.request.query_params["user"]?
      end)
      group.get "/" do |context|
        case context.request.query_params["result"]?
        when "fail"   then raise Radbas::Framework::HTTPError.new(:unauthorized)
        when "forbid" then context.response.status = :forbidden
        else               context.response.print "ok"
        end
      end
    end
  end
end

describe Radbas::Framework::RateLimiter do
  it "allows limit hits per period" do
    limiter = Radbas::Framework::RateLimiter.new(2, 1.minute)
    now = Time.instant
    limiter.exceeded?("a", now).should be_nil
    limiter.hit("a", now)
    limiter.hit("a", now + 10.seconds)
    limiter.exceeded?("a", now + 10.seconds).should eq 50.seconds
    limiter.exceeded?("b", now + 10.seconds).should be_nil
    limiter.exceeded?("a", now + 1.minute).should be_nil
  end

  it "slides the window" do
    limiter = Radbas::Framework::RateLimiter.new(2, 1.minute)
    now = Time.instant
    limiter.hit("a", now)
    limiter.hit("a", now + 30.seconds)
    limiter.hit("a", now + 40.seconds)
    # the hits at 30s and 40s count, the first one is beyond the limit
    limiter.exceeded?("a", now + 40.seconds).should eq 50.seconds
    limiter.exceeded?("a", now + 80.seconds).should eq 10.seconds
    limiter.exceeded?("a", now + 90.seconds).should be_nil
  end

  it "forgets a key on reset" do
    limiter = Radbas::Framework::RateLimiter.new(1, 1.minute)
    limiter.hit("a")
    limiter.exceeded?("a").should_not be_nil
    limiter.reset("a")
    limiter.exceeded?("a").should be_nil
  end

  it "drops idle keys" do
    limiter = Radbas::Framework::RateLimiter.new(1, 1.minute)
    now = Time.instant
    100.times { |index| limiter.hit("key-#{index}", now) }
    limiter.size.should eq 100
    limiter.hit("other", now + 2.minutes)
    limiter.size.should eq 1
  end

  it "is safe to share between fibers" do
    limiter = Radbas::Framework::RateLimiter.new(1000, 1.minute)
    done = Channel(Nil).new
    10.times do
      spawn do
        100.times { limiter.hit("a") }
        done.send(nil)
      end
    end
    10.times { done.receive }
    limiter.exceeded?("a").should_not be_nil
  end

  it "refuses a limit or period that isn't positive" do
    expect_raises(ArgumentError) { Radbas::Framework::RateLimiter.new(0, 1.minute) }
    expect_raises(ArgumentError) { Radbas::Framework::RateLimiter.new(1, Time::Span.zero) }
  end
end

describe Radbas::Framework::RateLimitMiddleware do
  it "answers 429 with Retry-After over the limit" do
    app = limited_app(Radbas::Framework::RateLimiter.new(2, 1.minute))
    2.times { run(app, "GET", "/?user=a&result=fail").status.should eq HTTP::Status::UNAUTHORIZED }

    response = run(app, "GET", "/?user=a")
    response.status.should eq HTTP::Status::TOO_MANY_REQUESTS
    response.content_type.should eq "application/problem+json"
    response.headers["Retry-After"].to_i.should be_close(60, 1)
    run(app, "GET", "/?user=b").body.should eq "ok"
  end

  it "counts only what count accepts, also without an exception" do
    app = limited_app(Radbas::Framework::RateLimiter.new(1, 1.minute))
    3.times { run(app, "GET", "/?user=a").body.should eq "ok" }
    run(app, "GET", "/?user=a&result=forbid").status.should eq HTTP::Status::FORBIDDEN
    run(app, "GET", "/?user=a").status.should eq HTTP::Status::TOO_MANY_REQUESTS
  end

  it "passes requests without a key" do
    app = limited_app(Radbas::Framework::RateLimiter.new(1, 1.minute))
    3.times { run(app, "GET", "/?result=fail").status.should eq HTTP::Status::UNAUTHORIZED }
  end

  it "counts every request by default" do
    limiter = Radbas::Framework::RateLimiter.new(1, 1.minute)
    app = build_app do |builder|
      builder.add(Radbas::Framework::RateLimitMiddleware.new(limiter) { "all" })
      builder.get "/", &text("ok")
    end
    run(app, "GET", "/").body.should eq "ok"
    run(app, "GET", "/").status.should eq HTTP::Status::TOO_MANY_REQUESTS
  end
end
