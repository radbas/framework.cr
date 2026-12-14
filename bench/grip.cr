require "grip"

class Noop
  include HTTP::Handler

  # Grip runs pipes one after another, a pipe must not call `call_next`
  def call(context)
    context
  end
end

class PlaintextController
  include Grip::Controllers::HTTP

  def get(context : Context) : Context
    context.text("Hello, World!", "text/plain; charset=utf-8")
  end
end

class JsonController
  include Grip::Controllers::HTTP

  def get(context : Context) : Context
    context.json({message: "Hello, World!"})
  end
end

class UserController
  include Grip::Controllers::HTTP

  def get(context : Context) : Context
    context.text(context.fetch_path_params["id"], "text/plain; charset=utf-8")
  end
end

class Application
  include Grip::Application

  property handlers : Array(HTTP::Handler) = [
    Grip::Handlers::Exception.new,
    Grip::Handlers::Pipeline.new,
    Grip::Handlers::HTTP.new,
  ] of HTTP::Handler

  property environment : String = "PRODUCTION"

  def initialize
    pipeline :noop, Array(HTTP::Handler).new(5) { Noop.new }

    get "/plaintext", PlaintextController
    get "/json", JsonController
    get "/users/:id", UserController

    scope "/chain" do
      pipe_through :noop
      get "", PlaintextController
    end
  end
end

app = Application.new
app.host = "127.0.0.1"
app.port = ARGV[0].to_i
app.run
