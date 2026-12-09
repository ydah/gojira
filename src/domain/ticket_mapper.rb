# frozen_string_literal: true

# Converts between a spreadsheet row (array of strings) and a Ticket (pure Ruby)
module TicketMapper
  HEADER = %w[id title status priority due tags body created_at updated_at archived_at].freeze
  WIDTH  = HEADER.size # 10 columns, A to J

  class HeaderError < StandardError; end

  module_function

  def check_header!(row)
    actual = Array(row).first(WIDTH).map { |v| v.to_s.strip }
    return if actual == HEADER
    raise HeaderError, "Unexpected header in row 1: #{actual.inspect}"
  end

  # The API omits trailing empty cells, so always pad to WIDTH columns before reading
  def pad(row)
    cells = Array(row).map(&:to_s)
    cells.fill("", cells.size...WIDTH).first(WIDTH)
  end

  def from_row(row)
    v = HEADER.zip(pad(row)).to_h
    Ticket.new(
      id:          Integer(v["id"], 10), # ArgumentError if empty or non-numeric (the caller skips the row)
      title:       v["title"],
      status:      v["status"],
      priority:    v["priority"],
      due:         normalize_date(v["due"]),
      tags:        v["tags"].split(",").map(&:strip).reject(&:empty?),
      body:        v["body"],
      created_at:  v["created_at"],
      updated_at:  v["updated_at"],
      archived_at: v["archived_at"]
    )
  end

  def to_row(t)
    [t.id, t.title, t.status, t.priority, t.due, t.tags.join(", "),
     t.body, t.created_at.to_s, t.updated_at.to_s, t.archived_at.to_s]
  end

  # Normalizes values typed into the sheet, such as "2026/12/20", to "2026-12-20"
  def normalize_date(s)
    m = s.to_s.strip.match(%r{\A(\d{4})[-/](\d{1,2})[-/](\d{1,2})\z})
    m ? format("%04d-%02d-%02d", *m.captures.map(&:to_i)) : s.to_s.strip
  end
end
