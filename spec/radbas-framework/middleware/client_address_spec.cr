require "../../spec_helper"

private def context(peer : String?, forwarded : String? = nil) : Context
  headers = HTTP::Headers.new
  forwarded.try { |value| headers["X-Forwarded-For"] = value }
  Context.new(HTTP::Request.new("GET", "/", headers), HTTP::Server::Response.new(IO::Memory.new),
    remote_address: peer.try { |address| Socket::IPAddress.new(address, 4711) })
end

describe Radbas::Framework::ClientAddress do
  it "takes the socket peer without trusted proxies" do
    addresses = Radbas::Framework::ClientAddress.new
    addresses.resolve(context("203.0.113.7", "198.51.100.1")).should eq "203.0.113.7"
    addresses.resolve(context(nil)).should be_nil
  end

  it "ignores X-Forwarded-For from an untrusted peer" do
    addresses = Radbas::Framework::ClientAddress.new(["10.0.0.0/8"])
    addresses.resolve(context("203.0.113.7", "198.51.100.1")).should eq "203.0.113.7"
  end

  it "takes the rightmost untrusted hop behind trusted proxies" do
    addresses = Radbas::Framework::ClientAddress.new(["10.0.0.0/8", "192.168.1.1"])
    addresses.resolve(context("10.1.2.3", "1.1.1.1, 198.51.100.1, 192.168.1.1")).should eq "198.51.100.1"
    addresses.resolve(context("10.1.2.3", "198.51.100.1:5000")).should eq "198.51.100.1"
    addresses.resolve(context("192.168.1.1", "198.51.100.1")).should eq "198.51.100.1"
    # several headers are one list
    request = context("10.1.2.3", "1.1.1.1")
    request.request.headers.add("X-Forwarded-For", "2.2.2.2, 10.0.0.9")
    addresses.resolve(request).should eq "2.2.2.2"
  end

  it "takes the first hop or the peer when every one is trusted" do
    addresses = Radbas::Framework::ClientAddress.new(["10.0.0.0/8"])
    addresses.resolve(context("10.1.2.3", "10.0.0.7, 10.0.0.8")).should eq "10.0.0.7"
    addresses.resolve(context("10.1.2.3")).should eq "10.1.2.3"
  end

  it "matches IPv6 ranges and IPv4-mapped peers" do
    addresses = Radbas::Framework::ClientAddress.new(["fd00::/8", "127.0.0.1"])
    addresses.resolve(context("fd12::1", "2001:DB8:0:0::1")).should eq "2001:db8::1"
    addresses.resolve(context("::ffff:127.0.0.1", "[2001:db8::2]:443")).should eq "2001:db8::2"
    addresses.resolve(context("::ffff:203.0.113.7", "198.51.100.1")).should eq "203.0.113.7"
    addresses.trusted?("fe00::1").should be_false
  end

  it "matches prefixes that aren't byte aligned" do
    addresses = Radbas::Framework::ClientAddress.new(["172.16.0.0/12"])
    addresses.trusted?("172.31.255.255").should be_true
    addresses.trusted?("172.32.0.0").should be_false
    Radbas::Framework::ClientAddress.new(["0.0.0.0/0"]).trusted?("8.8.8.8").should be_true
  end

  it "refuses invalid proxies" do
    ["10.0.0.0/33", "example.com", "10.0.0.0/x", "::1/129", ""].each do |entry|
      expect_raises(ArgumentError, /trusted proxy/) { Radbas::Framework::ClientAddress.new([entry]) }
    end
  end
end
