# Extends the stdlib server context.
#
# Add per-request data of your own by reopening it, e.g. `property current_user : User?`.
class HTTP::Server::Context
  # Route params, set before the route runs.
  property params : Radbas::Framework::Params = Radbas::Framework::Params.new
  # The matched route, set before its group and route middleware run. In global middleware it is `nil` until
  # `delegate.call` returns, and stays `nil` if nothing matched. A `HEAD` request served by a `GET` route gets
  # that route.
  property route : Radbas::Framework::Route?
  # A parsed JSON body, set by `Radbas::Framework::BodyParsingMiddleware`.
  property json : JSON::Any?
  # The fields of a URL encoded or multipart body, set by `Radbas::Framework::BodyParsingMiddleware`.
  property form : URI::Params?
  # Uploaded files by field name, set by `Radbas::Framework::BodyParsingMiddleware`.
  property files : Radbas::Framework::UploadedFiles { Radbas::Framework::UploadedFiles.new }
  # Shim for Crystal < 1.22, which has no `remote_address` on the context: defaults to the
  # socket peer of the request. Overwritten by `Radbas::Framework::RemoteAddressMiddleware`.
  {% if compare_versions(Crystal::VERSION, "1.22.0") < 0 %}
    property remote_address : Socket::Address? { request.remote_address }
  {% end %}
end
