# frozen_string_literal: true

require "js"

# JS::Object#await cannot be used inside event handlers (they run outside evalAsync).
# Async.run runs the block in a new Fiber started on the next microtask,
# so it can await no matter where it is called from. Exceptions are caught and passed to on_error.
module Async
  @on_error = ->(e) { JS.global[:console].error("#{e.class}: #{e.message}") }

  class << self
    attr_writer :on_error

    def run(&block)
      JS.global[:Promise].resolve.then do |_|
        Fiber.new do
          block.call
        rescue StandardError, JS::Error => e
          @on_error.call(e)
        end.transfer
        nil
      end
      nil
    end

    # Replacement for Kernel#sleep. Call only where await is allowed
    def sleep(ms)
      JS.global[:Promise].new { |resolve| JS.global.setTimeout(resolve, ms) }.await
    end
  end
end
