# The radbas-framework application shared by `radbas.cr` and `alloc.cr`.
require "radbas-framework"

class Noop
  include Radbas::Framework::Middleware

  def call(context : Radbas::Framework::Context, delegate : Radbas::Framework::Next) : Nil
    delegate.call(context)
  end
end

def bench_app : Radbas::Framework::Application
  builder = Radbas::Framework::ApplicationBuilder.new
  builder.get "/plaintext", &.response.text("Hello, World!")
  builder.get "/json", &.response.json({message: "Hello, World!"})
  builder.get "/users/:id" do |context|
    context.response.text(context.params["id"])
  end
  builder.group "/chain" do |group|
    5.times { group.add Noop.new }
    group.get "", &.response.text("Hello, World!")
  end
  builder.build
end
