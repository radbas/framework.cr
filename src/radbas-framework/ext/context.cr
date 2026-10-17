# this extends the default http server context
class HTTP::Server::Context
  @store = {} of String => JSON::Any::Type

  # Set by `Radbas::RoutingMiddleware`.
  property route : Radbas::Routing::Result(Radbas::Action)?
  # Route params, set by `Radbas::RoutingMiddleware`.
  property params = {} of String => String
  # Uploaded files, set by `Radbas::BodyParsingMiddleware`.
  property files = {} of String => File
  # Parsed request body, set by `Radbas::BodyParsingMiddleware`.
  property body : (URI::Params | JSON::Any)?

  def []=(key, value)
    @store[key] = value
  end

  def [](key)
    @store[key]
  end

  def []?(key)
    @store[key]?
  end
end
