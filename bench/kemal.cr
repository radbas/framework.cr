require "kemal"

class Noop < Kemal::Handler
  def call(context)
    call_next(context)
  end
end

get "/plaintext" do |env|
  env.response.content_type = "text/plain; charset=utf-8"
  "Hello, World!"
end

get "/json" do |env|
  env.response.content_type = "application/json"
  {message: "Hello, World!"}.to_json
end

get "/users/:id" do |env|
  env.response.content_type = "text/plain; charset=utf-8"
  env.params.url["id"]
end

use "/chain", Array(HTTP::Handler).new(5) { Noop.new }

get "/chain" do |env|
  env.response.content_type = "text/plain; charset=utf-8"
  "Hello, World!"
end

Kemal.config.env = "production"
Kemal.config.logging = false
Kemal.config.serve_static = false
Kemal.run(ARGV[0].to_i, args: [] of String)
