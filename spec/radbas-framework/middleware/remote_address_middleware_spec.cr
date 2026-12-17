require "../../spec_helper"

private def context(peer : String | Socket::Address?, forwarded : String? = nil) : Context
  headers = HTTP::Headers.new
  forwarded.try { |value| headers["X-Forwarded-For"] = value }
  request = HTTP::Request.new("GET", "/", headers)
  response = HTTP::Server::Response.new(IO::Memory.new)
  context = Context.new(request, response)
  context.remote_address = peer.is_a?(String) ? Socket::IPAddress.new(peer, 4711) : peer
  context
end

private def resolve(middleware : Radbas::Framework::RemoteAddressMiddleware, context : Context) : String?
  middleware.call(context, ->(_context : Context) { })
  context.remote_address.as?(Socket::IPAddress).try(&.address)
end

describe Radbas::Framework::RemoteAddressMiddleware do
  it "keeps the socket peer without trusted proxies" do
    addresses = Radbas::Framework::RemoteAddressMiddleware.new
    resolve(addresses, context("203.0.113.7", "198.51.100.1")).should eq "203.0.113.7"
    resolve(addresses, context(nil)).should be_nil
  end

  it "ignores X-Forwarded-For from an untrusted peer and keeps its port" do
    addresses = Radbas::Framework::RemoteAddressMiddleware.new(["10.0.0.0/8"])
    request = context("203.0.113.7", "198.51.100.1")
    resolve(addresses, request).should eq "203.0.113.7"
    request.remote_address.as(Socket::IPAddress).port.should eq 4711
  end

  it "takes the rightmost untrusted hop behind trusted proxies" do
    addresses = Radbas::Framework::RemoteAddressMiddleware.new(["10.0.0.0/8", "192.168.1.1"])
    resolve(addresses, context("10.1.2.3", "1.1.1.1, 198.51.100.1, 192.168.1.1")).should eq "198.51.100.1"
    resolve(addresses, context("10.1.2.3", "198.51.100.1:5000")).should eq "198.51.100.1"
    resolve(addresses, context("192.168.1.1", "198.51.100.1")).should eq "198.51.100.1"
    # several headers are one list
    request = context("10.1.2.3", "1.1.1.1")
    request.request.headers.add("X-Forwarded-For", "2.2.2.2, 10.0.0.9")
    resolve(addresses, request).should eq "2.2.2.2"
  end

  it "takes the first hop or the peer when every one is trusted" do
    addresses = Radbas::Framework::RemoteAddressMiddleware.new(["10.0.0.0/8"])
    resolve(addresses, context("10.1.2.3", "10.0.0.7, 10.0.0.8")).should eq "10.0.0.7"
    resolve(addresses, context("10.1.2.3")).should eq "10.1.2.3"
  end

  it "keeps the peer when the client hop isn't an address" do
    addresses = Radbas::Framework::RemoteAddressMiddleware.new(["10.0.0.0/8"])
    resolve(addresses, context("10.1.2.3", "198.51.100.1, unknown")).should eq "10.1.2.3"
  end

  it "keeps a peer that isn't an IP address" do
    addresses = Radbas::Framework::RemoteAddressMiddleware.new(["10.0.0.0/8"])
    peer = Socket::UNIXAddress.new("/tmp/app.sock")
    request = context(peer, "198.51.100.1")
    addresses.call(request, ->(_context : Context) { })
    request.remote_address.should eq peer
  end

  it "matches IPv6 ranges and IPv4-mapped peers" do
    addresses = Radbas::Framework::RemoteAddressMiddleware.new(["fd00::/8", "127.0.0.1"])
    resolve(addresses, context("fd12::1", "2001:DB8:0:0::1")).should eq "2001:db8::1"
    resolve(addresses, context("::ffff:127.0.0.1", "[2001:db8::2]:443")).should eq "2001:db8::2"
    resolve(addresses, context("::ffff:127.0.0.1", "::ffff:198.51.100.1")).should eq "198.51.100.1"
    resolve(addresses, context("::ffff:203.0.113.7", "198.51.100.1")).should eq "::ffff:203.0.113.7"
    addresses.trusted?("fe00::1").should be_false
  end

  it "matches prefixes that aren't byte aligned" do
    addresses = Radbas::Framework::RemoteAddressMiddleware.new(["172.16.0.0/12"])
    addresses.trusted?("172.31.255.255").should be_true
    addresses.trusted?("172.32.0.0").should be_false
    Radbas::Framework::RemoteAddressMiddleware.new(["0.0.0.0/0"]).trusted?("8.8.8.8").should be_true
  end

  {% if compare_versions(Crystal::VERSION, "1.22.0") < 0 %}
    it "defaults to the socket peer of the request" do
      request = HTTP::Request.new("GET", "/")
      request.remote_address = Socket::IPAddress.new("203.0.113.7", 4711)
      Context.new(request, HTTP::Server::Response.new(IO::Memory.new)).remote_address.should eq request.remote_address
    end
  {% end %}

  it "refuses invalid proxies" do
    ["10.0.0.0/33", "example.com", "10.0.0.0/x", "::1/129", ""].each do |entry|
      expect_raises(ArgumentError, /trusted proxy/) { Radbas::Framework::RemoteAddressMiddleware.new([entry]) }
    end
  end
end
