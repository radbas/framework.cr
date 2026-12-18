require "http/formdata"
require "http/server"
require "json"
require "mime"
require "radbas-routing"

module Radbas
  module Framework
    VERSION = "0.14.0"

    Log = ::Log.for("radbas.framework")

    alias Request = ::HTTP::Request
    alias Response = ::HTTP::Server::Response
    alias Context = ::HTTP::Server::Context
    # The rest of the chain, passed to middleware.
    alias Next = ::Proc(Context, Nil)

    # :nodoc:
    alias ActionLike = Next | Action
    # :nodoc:
    alias MiddlewareLike = ::Proc(Context, Next, Nil) | Middleware | ::HTTP::Handler
    # :nodoc:
    alias SocketHandlerLike = ::Proc(WebSockets::Socket, Context, Nil) | SocketHandler
    # :nodoc:
    alias StreamHandlerLike = ::Proc(ServerSentEvents::Stream, Context, Nil) | StreamHandler

    # Wraps the rest of the chain, which it runs with `delegate.call(context)`.
    module Middleware
      abstract def call(context : Context, delegate : Next) : Nil
    end

    # Handles the request of a route.
    module Action
      abstract def call(context : Context) : Nil
    end

    # Handles an accepted websocket connection.
    module SocketHandler
      abstract def call(socket : WebSockets::Socket, context : Context) : Nil
    end

    # Handles an opened server-sent events stream.
    module StreamHandler
      abstract def call(stream : ServerSentEvents::Stream, context : Context) : Nil
    end

    # Turns an exception into a response.
    #
    # The response is reset before, unless it was already sent (`Response#headers_sent?`),
    # then the handler can only report the exception.
    module ErrorHandler
      abstract def call(context : Context, exception : Exception) : Nil
    end
  end
end

require "./radbas-framework/ext/*"
require "./radbas-framework/http/*"
require "./radbas-framework/errors/frozen_error"
require "./radbas-framework/errors/http_error"
require "./radbas-framework/errors/common_error_handler"
require "./radbas-framework/runtime/bodyless_output"
require "./radbas-framework/runtime/unflushed_output"
require "./radbas-framework/composition/middleware_collector"
require "./radbas-framework/runtime/pipeline"
require "./radbas-framework/runtime/route"
require "./radbas-framework/runtime/route_collection"
require "./radbas-framework/runtime/dispatcher"
require "./radbas-framework/runtime/application"
require "./radbas-framework/composition/route_mapper"
require "./radbas-framework/composition/route_group"
require "./radbas-framework/composition/application_builder"
require "./radbas-framework/middleware/*"
require "./radbas-framework/protocols/web_sockets"
require "./radbas-framework/protocols/server_sent_events"
require "./radbas-framework/server/application_server"
