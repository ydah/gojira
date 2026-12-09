# frozen_string_literal: true

require "js"

# Ruby wrapper for js/auth.js (window.TicketAuth)
class Auth
  class Error < StandardError; end

  def initialize(js = JS.global[:TicketAuth])
    @js = js
  end

  # Returns a valid token, requesting a new one via popup if expired (awaits, so call inside Async.run)
  def token
    @js.getToken.await.to_s
  rescue JS::Error => e
    raise Error, "Google sign-in failed (#{e.message.lines.first&.strip})"
  end

  def signed_in? = @js.isSignedIn == JS::True
  def invalidate = @js.invalidate
  def sign_out   = @js.signOut
end
