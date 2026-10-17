require "http/formdata"
require "http/server"
require "json"
require "mime"
require "radbas-routing"

module Radbas
  VERSION = {{ `shards version #{__DIR__}`.chomp.stringify }}

  Log = ::Log.for("radbas")

  alias Request = ::HTTP::Request
  alias Response = ::HTTP::Server::Response
  alias Context = ::HTTP::Server::Context
  alias Next = ::Proc(Context, Nil)
  alias ActionLike = Next | Action
  alias MiddlewareLike = ::Proc(Context, Next, Nil) | Middleware
  alias SocketHandlerLike = ::Proc(::HTTP::WebSocket, Context, Nil) | SocketHandler
  alias StreamHandlerLike = ::Proc(ServerSentEvents::Stream, Context, Nil) | StreamHandler
  alias ErrorHandlerLike = ::Proc(Context, Exception, Nil) | ErrorHandler

  # Wraps the rest of the chain, which it runs with `delegate.call(context)`.
  module Middleware
    abstract def call(context : Context, delegate : Next) : Nil
  end

  # Handles a request at the end of the chain.
  module Action
    abstract def call(context : Context) : Nil
  end

  # Handles an accepted websocket connection.
  module SocketHandler
    abstract def call(socket : HTTP::WebSocket, context : Context) : Nil
  end

  # Handles an opened server-sent events stream.
  module StreamHandler
    abstract def call(stream : ServerSentEvents::Stream, context : Context) : Nil
  end

  # Turns an exception into a response.
  module ErrorHandler
    abstract def call(context : Context, exception : Exception) : Nil
  end
end

require "./radbas-framework/ext/*"
require "./radbas-framework/http_error"
require "./radbas-framework/middleware_runner"
require "./radbas-framework/middleware_collector"
require "./radbas-framework/middleware/*"
require "./radbas-framework/route_collector"
require "./radbas-framework/head_handler"
require "./radbas-framework/common_error_handler"
require "./radbas-framework/web_socket_action"
require "./radbas-framework/server_sent_events"
require "./radbas-framework/application"
require "./radbas-framework/application_server"
require "./radbas-framework/application_builder"
