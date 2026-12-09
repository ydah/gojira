# frozen_string_literal: true

require "js"
require "json"

# Thin client that calls the Google Sheets API v4 directly with fetch.
# Every method awaits internally, so call them inside Async.run.
class SheetsClient
  BASE = "https://sheets.googleapis.com/v4/spreadsheets"
  RETRYABLE = [429, 500, 502, 503, 504].freeze
  MAX_RETRY = 4

  class ApiError < StandardError
    attr_reader :status

    def initialize(status, message)
      @status = status
      super("Sheets API #{status}: #{message}")
    end
  end
  class AuthError < ApiError; end
  class PermissionError < ApiError; end

  attr_accessor :spreadsheet_id

  def initialize(auth:, spreadsheet_id: "", base: BASE)
    @auth = auth
    @spreadsheet_id = spreadsheet_id
    @base = base
  end

  def get_values(range)
    request("GET", values_path(range, "valueRenderOption=FORMATTED_VALUE")).fetch("values", [])
  end

  def append_values(range, rows)
    request("POST", values_path(range, "valueInputOption=RAW", suffix: ":append"), { "values" => rows })
  end

  def update_values(range, rows)
    request("PUT", values_path(range, "valueInputOption=RAW"),
            { "range" => range, "majorDimension" => "ROWS", "values" => rows })
  end

  # Creates a new spreadsheet (the drive.file scope can access files this app created)
  def create_spreadsheet(body)
    request("POST", "", body)
  end

  def batch_update(requests)
    request("POST", "/#{@spreadsheet_id}:batchUpdate", { "requests" => requests })
  end

  private

  def values_path(range, query, suffix: "")
    "/#{@spreadsheet_id}/values/#{JS.global.encodeURIComponent(range)}#{suffix}?#{query}"
  end

  def request(method, path, body = nil)
    attempt = 0
    reauthed = false
    loop do
      status, text = send_once(method, path, body)
      return text.empty? ? {} : JSON.parse(text) if (200..299).cover?(status)

      if status == 401 && !reauthed # token expired; fetch a new one once
        @auth.invalidate
        reauthed = true
      elsif RETRYABLE.include?(status) && attempt < MAX_RETRY
        Async.sleep((2**attempt) * 1000 + rand(500)) # exponential backoff
        attempt += 1
      else
        raise error_for(status, text)
      end
    end
  end

  def send_once(method, path, body)
    init = {
      method: method,
      headers: { "Authorization" => "Bearer #{@auth.token}", "Content-Type" => "application/json" }
    }
    init[:body] = JSON.generate(body) if body
    res = JS.global.fetch("#{@base}#{path}", init.to_js).await
    [res[:status].to_i, res.text.await.to_s]
  rescue JS::Error => e
    raise ApiError.new(0, "Network error (#{e.message.lines.first&.strip})")
  end

  def error_for(status, text)
    message = begin
      JSON.parse(text).dig("error", "message") || text
    rescue JSON::ParserError
      text
    end
    case status
    when 401 then AuthError.new(status, message)
    when 403, 404 then PermissionError.new(status, "#{message} (check the spreadsheet ID and permissions)")
    else ApiError.new(status, message)
    end
  end
end
