# frozen_string_literal: true

require "js"
require "time"

# Ruby on WebAssembly has no time zone (treated as UTC), so take the offset from the browser's Date
module Clock
  module_function

  def now
    d = JS.global[:Date].new
    offset = -d.getTimezoneOffset.to_i * 60 # seconds; +32400 in Japan
    Time.at(d.getTime.to_i / 1000).getlocal(offset)
  end

  def now_iso = now.iso8601   # => "2026-12-09T22:52:33+09:00"
  def today   = now.to_date
end
