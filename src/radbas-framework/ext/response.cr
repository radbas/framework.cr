class HTTP::Server::Response
  # Whether the status and headers were already sent and can no longer change.
  def headers_sent? : Bool
    wrote_headers?
  end
end
