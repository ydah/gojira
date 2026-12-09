# frozen_string_literal: true

# Request payloads for creating a new ticket spreadsheet (plain Ruby data only)
module SheetTemplate
  SHEET_ID = 0

  module_function

  # Extracts just the ID even when a URL is pasted
  def extract_id(text)
    s = text.to_s.strip
    s[%r{/spreadsheets/d/([A-Za-z0-9_-]+)}, 1] || s
  end

  # Body for spreadsheets.create. Puts the header in row 1 and freezes it
  def create_body(title)
    header_cells = TicketMapper::HEADER.map { |h| { "userEnteredValue" => { "stringValue" => h } } }
    {
      "properties" => { "title" => title },
      "sheets" => [{
        "properties" => {
          "sheetId" => SHEET_ID,
          "title" => TicketRepository::SHEET,
          "gridProperties" => { "frozenRowCount" => 1 }
        },
        "data" => [{ "startRow" => 0, "startColumn" => 0, "rowData" => [{ "values" => header_cells }] }]
      }]
    }
  end

  # Requests for spreadsheets.batchUpdate. Reduces mistakes when editing the sheet directly
  def format_requests
    [
      # Format columns B to J as plain text (so "2026-12-20" does not turn into a date)
      {
        "repeatCell" => {
          "range" => { "sheetId" => SHEET_ID, "startRowIndex" => 1, "startColumnIndex" => 1, "endColumnIndex" => 10 },
          "cell" => { "userEnteredFormat" => { "numberFormat" => { "type" => "TEXT" } } },
          "fields" => "userEnteredFormat.numberFormat"
        }
      },
      dropdown(2, Ticket::STATUSES),   # column C: status
      dropdown(3, Ticket::PRIORITIES)  # column D: priority
    ]
  end

  def dropdown(column_index, values)
    {
      "setDataValidation" => {
        "range" => { "sheetId" => SHEET_ID, "startRowIndex" => 1,
                     "startColumnIndex" => column_index, "endColumnIndex" => column_index + 1 },
        "rule" => {
          "condition" => { "type" => "ONE_OF_LIST", "values" => values.map { |v| { "userEnteredValue" => v } } },
          "strict" => true,
          "showCustomUi" => true
        }
      }
    }
  end
end
