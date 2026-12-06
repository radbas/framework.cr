# Extends the stdlib server context.
#
# Add per-request data of your own by reopening it, e.g. `property current_user : User?`.
class HTTP::Server::Context
  # Route params, set before the route runs.
  property params : Hash(String, String) { {} of String => String }
  # A parsed JSON body, set by `Radbas::Framework::BodyParsingMiddleware`.
  property json : JSON::Any?
  # The fields of a URL encoded or multipart body, set by `Radbas::Framework::BodyParsingMiddleware`.
  property form : URI::Params?
  # Uploaded files by field name, set by `Radbas::Framework::BodyParsingMiddleware`.
  property files : Radbas::Framework::UploadedFiles { Radbas::Framework::UploadedFiles.new }
end
