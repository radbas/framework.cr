# Sets `context.client_address` to the address of the client, also behind reverse proxies.
#
# *trusted* lists the proxies, as addresses or CIDR ranges, IPv4 or IPv6, e.g.
# `["10.0.0.0/8", "::1"]`. When the socket peer is one of them, the address is the rightmost
# entry of `X-Forwarded-For` that isn't: entries to the left of it may be forged by the client.
# Otherwise it is the socket peer, and `X-Forwarded-For` is ignored.
#
# Raises `ArgumentError` for an invalid entry in *trusted*.
#
# ```
# builder.add Radbas::Framework::ClientAddressMiddleware.new(["10.0.0.0/8"])
# # later in the chain
# context.client_address # => "203.0.113.7"
# ```
class Radbas::Framework::ClientAddressMiddleware
  include Middleware

  # A range of addresses: the first *prefix* bits of *bytes*.
  private record Network, bytes : Bytes, prefix : Int32 do
    def includes?(address : Bytes) : Bool
      return false unless address.size == bytes.size
      full, rest = prefix.divmod(8)
      return false unless address[0, full] == bytes[0, full]
      return true if rest == 0
      mask = 0xff_u8 << (8 - rest)
      address[full] & mask == bytes[full] & mask
    end
  end

  @trusted : Array(Network)

  def initialize(trusted : Array(String) = [] of String)
    @trusted = trusted.map { |entry| network(entry) }
  end

  def call(context : Context, delegate : Next) : Nil
    context.client_address = resolve(context)
    delegate.call(context)
  end

  # Whether *address* is one of the trusted proxies.
  def trusted?(address : String) : Bool
    return false unless bytes = self.class.bytes(address)
    @trusted.any?(&.includes?(bytes))
  end

  # The address of the client of *context*, `nil` if the socket peer is unknown, e.g. in specs
  # or behind a Unix socket.
  private def resolve(context : Context) : String?
    return unless peer = context.remote_address.as?(Socket::IPAddress)
    return canonical(peer.address) unless trusted?(peer.address)

    hops = context.request.headers.get?("X-Forwarded-For").try(&.flat_map(&.split(','))) || [] of String
    hops = hops.map(&.strip).reject(&.empty?)
    # from a client inside the trusted network, every hop is a proxy: the first one is the client
    hops.reverse_each.find { |hop| !trusted?(hop) }.try { |hop| canonical(hop) } ||
      hops.first?.try { |hop| canonical(hop) } || canonical(peer.address)
  end

  # The bytes of an IPv4 or IPv6 *address*, `nil` if it isn't one. An IPv4-mapped IPv6 address,
  # as a dual-stack socket reports IPv4 peers, gives the IPv4 bytes. A port, e.g. `1.2.3.4:80`
  # or `[::1]:80`, is ignored.
  protected def self.bytes(address : String) : Bytes?
    address = host(address)
    if fields = Socket::IPAddress.parse_v4_fields?(address)
      return Bytes.new(4) { |index| fields[index] }
    end
    return unless fields = Socket::IPAddress.parse_v6_fields?(address)
    bytes = Bytes.new(16) { |index| (fields[index // 2] >> (index.even? ? 8 : 0)).to_u8! }
    mapped = bytes[0, 10].all?(&.zero?) && bytes[10] == 0xff && bytes[11] == 0xff
    mapped ? bytes[12, 4] : bytes
  end

  private def self.host(address : String) : String
    if address.starts_with?('[')
      address[1...(address.index(']') || address.size)]
    elsif address.count(':') == 1
      address.partition(':')[0]
    else
      address
    end
  end

  # The address in its canonical form, so that one client has one key; anything that isn't an
  # address as it is.
  private def canonical(address : String) : String
    return address unless bytes = self.class.bytes(address)
    return bytes.join('.') if bytes.size == 4
    fields = StaticArray(UInt16, 8).new { |index| (bytes[index * 2].to_u16 << 8) | bytes[index * 2 + 1] }
    Socket::IPAddress.v6(fields, port: 0_u16).address
  end

  private def network(entry : String) : Network
    address, slash, prefix = entry.strip.partition('/')
    bytes = self.class.bytes(address)
    bits = slash.empty? ? bytes.try(&.size.*(8)) : prefix.to_i?
    unless bytes && bits && 0 <= bits <= bytes.size * 8
      raise ArgumentError.new("Invalid trusted proxy #{entry.inspect}, expected an address or a CIDR range")
    end
    Network.new(bytes, bits)
  end
end
