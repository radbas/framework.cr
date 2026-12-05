# :nodoc:
# Runs middleware in order around an action.
#
# The chain is linked once, so running it allocates nothing and middleware may call `delegate` more than once.
class Radbas::Framework::Pipeline
  @entry : Next

  def initialize(middleware : Array(MiddlewareLike), action : ActionLike)
    entry : Next = action.is_a?(Next) ? action : ->action.call(Context)
    middleware.reverse_each { |item| entry = link(item, entry) }
    @entry = entry
  end

  def call(context : Context) : Nil
    @entry.call(context)
  end

  private def link(middleware : MiddlewareLike, delegate : Next) : Next
    case middleware
    when Middleware    then wrap(middleware, delegate)
    when HTTP::Handler then link_handler(middleware, delegate)
    else                    wrap(middleware, delegate)
    end
  end

  private def wrap(middleware : Middleware | Proc(Context, Next, Nil), delegate : Next) : Next
    ->(context : Context) { middleware.call(context, delegate) }
  end

  # A handler keeps the rest of the chain in `next`, so each link gets its own copy.
  private def link_handler(handler : HTTP::Handler, delegate : Next) : Next
    handler = handler.dup
    handler.next = delegate
    ->handler.call(Context)
  end
end
