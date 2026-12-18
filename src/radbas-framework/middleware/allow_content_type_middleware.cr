# Answers `415 Unsupported Media Type` with `Accept` when the request body has a media type that isn't listed.
#
# Media types are compared without parameters such as `charset`, ignoring case. A body without `Content-Type`
# is rejected, a request without a body (or with `Content-Length: 0`) passes: whether a body is required is up to
# the action.
#
# Add it to the routes or groups that take a body. Global middleware runs before routing, so with a global
# `BodyParsingMiddleware`, its errors (`400`, `413`) come before the `415`.
#
# ```
# builder.group "/api" do |api|
#   api.use Radbas::Framework::AllowContentTypeMiddleware.new("application/json", "application/merge-patch+json")
#   api.patch "/items/:id", UpdateItem.new
# end
# ```
class Radbas::Framework::AllowContentTypeMiddleware
  include Middleware

  @media_types : Set(String)
  @accept : String

  def initialize(*media_types : String)
    @media_types = media_types.map(&.strip.downcase).to_set
    @accept = @media_types.join(", ")
  end

  def call(context : Context, delegate : Next) : Nil
    request = context.request
    if request.body && request.content_length != 0 && !allowed?(request.headers["Content-Type"]?)
      raise HTTPError.new(:unsupported_media_type, headers: HTTP::Headers{"Accept" => @accept})
    end
    delegate.call(context)
  end

  private def allowed?(content_type : String?) : Bool
    return false unless content_type
    @media_types.includes?(MIME::MediaType.parse(content_type).media_type.downcase)
  rescue MIME::Error
    false
  end
end
