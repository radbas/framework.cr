# Extends the stdlib server context.
#
# Add per-request data of your own by reopening it, e.g. `property current_user : User?`.
class HTTP::Server::Context
  # The routing result, set before the route runs.
  property route : Radbas::Routing::Result(Radbas::Framework::Route)?
  # Route params, set before the route runs.
  property params : Hash(String, String) { {} of String => String }
  # Uploaded files by field name, set by `Radbas::Framework::BodyParsingMiddleware`.
  property files : Radbas::Framework::UploadedFiles { Radbas::Framework::UploadedFiles.new }
  # Parsed request body, set by `Radbas::Framework::BodyParsingMiddleware`.
  property body : (URI::Params | JSON::Any)?
end
