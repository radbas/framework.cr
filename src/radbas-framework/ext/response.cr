class HTTP::Server::Response
  # Whether the status and headers were already sent and can no longer change.
  def headers_sent? : Bool
    wrote_headers?
  end

  # Writes *value* as JSON, with *status* if given.
  #
  # ```
  # context.response.json({id: 1}, status: :created)
  # ```
  def json(value, *, status : HTTP::Status? = nil) : Nil
    respond("application/json", status)
    value.to_json(Radbas::Framework::UnflushedOutput.new(self))
  end

  # Writes *body* as plain text, with *status* if given.
  def text(body : String, *, status : HTTP::Status? = nil) : Nil
    respond("text/plain; charset=utf-8", status)
    print body
  end

  # Writes *body* as HTML, with *status* if given.
  def html(body : String, *, status : HTTP::Status? = nil) : Nil
    respond("text/html; charset=utf-8", status)
    print body
  end

  private def respond(content_type : String, status : HTTP::Status?) : Nil
    self.status = status if status
    self.content_type = content_type
  end
end
