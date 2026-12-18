# An entity tag (RFC 9110, 8.8.3), the version of a representation, e.g. `"42"` or the weak `W/"42"`.
#
# Set it on a response with `to_s`, and evaluate the `If-Match` and `If-None-Match` headers of a request
# with `ETag::Condition`:
#
# ```
# context.response.headers["ETag"] = Radbas::Framework::ETag.strong(item.revision).to_s
# ```
struct Radbas::Framework::ETag
  # `etagc` (RFC 9110, 8.8.3): any character but `"`, controls, space and DEL.
  private ETAGC = %q([^"\x00-\x20\x7F])
  private VALUE = /\A#{ETAGC}*\z/
  private TAG   = /(W\/)?"(#{ETAGC}*)"/
  # `#entity-tag`: tags separated by commas and optional whitespace, empty elements allowed (RFC 9110, 5.6.1).
  private LIST = /\A[ \t,]*(?:#{TAG}[ \t]*(?:,[ \t,]*|\z))*\z/

  # The opaque tag without quotes.
  getter value : String
  getter? weak : Bool

  # Raises `ArgumentError` if *value* has a character an entity tag can't hold, e.g. `"` or a space.
  def initialize(@value : String, @weak : Bool = false)
    unless @value.valid_encoding? && VALUE.matches?(@value)
      raise ArgumentError.new("Invalid entity tag value: #{@value.inspect}")
    end
  end

  def self.strong(value) : self
    new(value.to_s)
  end

  def self.weak(value) : self
    new(value.to_s, true)
  end

  # Whether both are strong and have the same value, the comparison of `If-Match` (RFC 9110, 8.8.3.2).
  def strong_match?(other : ETag) : Bool
    !weak? && !other.weak? && value == other.value
  end

  # Whether both have the same value, weak or not, the comparison of `If-None-Match` (RFC 9110, 8.8.3.2).
  def weak_match?(other : ETag) : Bool
    value == other.value
  end

  # Writes the tag as sent in a header, `"value"` or `W/"value"`.
  def to_s(io : IO) : Nil
    io << "W/" if weak?
    io << '"' << value << '"'
  end

  # The `If-Match` or `If-None-Match` header of a request: `*` or a list of entity tags (RFC 9110, 13.1).
  #
  # Evaluate `If-Match` with `#strong_match?` and `If-None-Match` with `#weak_match?`, passing the tag of
  # the current representation, or `nil` if there is none. What follows is up to the caller, e.g. `412`
  # when `If-Match` doesn't match, or `304` when `If-None-Match` matches on a `GET`.
  #
  # ```
  # current = Radbas::Framework::ETag.strong(item.revision)
  # if condition = Radbas::Framework::ETag::Condition.parse(context.request.headers["If-Match"]?)
  #   raise Radbas::Framework::HTTPError.new(:precondition_failed) unless condition.strong_match?(current)
  # end
  # ```
  #
  # A malformed header never matches, so `If-Match` fails and `If-None-Match` passes, as in Go's `net/http`.
  # `#malformed?` tells it apart, e.g. to answer `400` instead.
  struct Condition
    # The listed tags, empty for `*` or a malformed header.
    getter tags : Array(ETag)
    # Whether the header is `*`, which matches any current representation.
    getter? wildcard : Bool
    # Whether the header isn't `*` or a list of entity tags.
    getter? malformed : Bool

    private def initialize(@tags : Array(ETag), *, @wildcard = false, @malformed = false)
    end

    # Parses the header value, `nil` if there is no header.
    def self.parse(header : String?) : self?
      return unless header
      return new([] of ETag, wildcard: true) if header.strip(" \t") == "*"
      return new([] of ETag, malformed: true) unless header.valid_encoding? && LIST.matches?(header)
      new(header.scan(TAG).map { |match| ETag.new(match[2], !match[1]?.nil?) })
    end

    # Whether the condition matches *current* by strong comparison, as `If-Match` requires.
    def strong_match?(current : ETag?) : Bool
      return false unless current
      wildcard? || tags.any?(&.strong_match?(current))
    end

    # Whether the condition matches *current* by weak comparison, as `If-None-Match` requires.
    def weak_match?(current : ETag?) : Bool
      return false unless current
      wildcard? || tags.any?(&.weak_match?(current))
    end
  end
end
