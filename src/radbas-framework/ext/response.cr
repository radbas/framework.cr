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

  # Writes the JSON built in the block, with *status* if given.
  #
  # ```
  # context.response.json(status: :created) do |json|
  #   json.object { json.field "id", 1 }
  # end
  # ```
  def json(*, status : HTTP::Status? = nil, & : JSON::Builder ->) : Nil
    respond("application/json", status)
    JSON.build(Radbas::Framework::UnflushedOutput.new(self)) { |builder| yield builder }
  end

  # Writes *body* as plain text, with *status* if given.
  #
  # *body* is written with `to_s(io)`, so any object renders straight into the response.
  def text(body, *, status : HTTP::Status? = nil) : Nil
    respond("text/plain; charset=utf-8", status)
    print body
  end

  # Writes the plain text written to the IO in the block, with *status* if given.
  #
  # Call `flush` on the IO to send what was written so far right away.
  #
  # ```
  # context.response.text do |io|
  #   io << "line 1\n"
  #   io << "line 2\n"
  # end
  # ```
  def text(*, status : HTTP::Status? = nil, & : IO ->) : Nil
    respond("text/plain; charset=utf-8", status)
    yield self
  end

  # Writes *body* as HTML, with *status* if given.
  #
  # *body* is written with `to_s(io)`, so a view defined with `ECR.def_to_s` renders straight into the response.
  def html(body, *, status : HTTP::Status? = nil) : Nil
    respond("text/html; charset=utf-8", status)
    print body
  end

  # Writes the HTML written to the IO in the block, with *status* if given.
  #
  # Call `flush` on the IO to send what was written so far right away.
  #
  # ```
  # context.response.html do |io|
  #   io << "<h1>" << HTML.escape(title) << "</h1>"
  # end
  # ```
  def html(*, status : HTTP::Status? = nil, & : IO ->) : Nil
    respond("text/html; charset=utf-8", status)
    yield self
  end

  private def respond(content_type : String, status : HTTP::Status?) : Nil
    self.status = status if status
    self.content_type = content_type
  end
end
