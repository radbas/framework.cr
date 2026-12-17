# Raised when the routes or middleware change after `ApplicationBuilder#build`, or when it is called again.
#
# A startup error in the application's setup, not meant to be rescued.
class Radbas::Framework::FrozenError < Exception
  def initialize(message : String = "Application is already built: routes and middleware can't change")
    super(message)
  end
end
