# Extends the stdlib server context.
#
# Add per-request data of your own by reopening it, e.g. `property current_user : User?`.
class HTTP::Server::Context
  # Route params, set before the route runs.
  property params : Hash(String, String) { {} of String => String }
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
  # The address of the client: set by `Radbas::Framework::ClientAddressMiddleware`, which resolves
  # it behind trusted proxies, otherwise the socket peer; `nil` if unknown.
  property client_address : String? { remote_address.as?(Socket::IPAddress).try(&.address) }
end
