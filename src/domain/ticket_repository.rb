# frozen_string_literal: true

# Reads and writes tickets. client is any object with get_values / append_values / update_values
# (SheetsClient in production, FakeClient in tests). It has no JS dependency, so CRuby can test it.
class TicketRepository
  SHEET = "tickets"
  RANGE = "#{SHEET}!A1:J"

  class ConflictError < StandardError; end
  class NotFoundError < StandardError; end

  attr_reader :skipped_rows

  def initialize(client, clock:)
    @client = client
    @clock = clock          # -> returns a string like "2026-12-09T22:52:33+09:00"
    @snapshots = {}         # id => row as loaded (for conflict detection)
    @skipped_rows = []
  end

  def all
    @snapshots = {}
    @skipped_rows = []
    data_rows.filter_map.with_index(2) do |row, line|
      next if row.all?(&:empty?)
      ticket = TicketMapper.from_row(row)
      @snapshots[ticket.id] = row
      ticket
    rescue ArgumentError
      @skipped_rows << line # skip and report rows with a non-numeric id
      nil
    end
  end

  def create(ticket)
    raise ArgumentError, ticket.errors.join(" / ") unless ticket.valid?

    ticket.id = data_rows.map { |r| r[0].to_i }.max.to_i + 1
    ticket.created_at = ticket.updated_at = @clock.call
    row = TicketMapper.to_row(ticket)
    @client.append_values(RANGE, [row])
    @snapshots[ticket.id] = TicketMapper.pad(row)
    ticket
  end

  # Row as loaded. Capture it when the edit form opens and pass it to update as expected
  def snapshot(id) = @snapshots[id]

  # expected: the row when editing began. ConflictError if the current row in the sheet differs
  def update(ticket, expected: snapshot(ticket.id))
    raise ArgumentError, ticket.errors.join(" / ") unless ticket.valid?

    rows = data_rows
    index = rows.index { |r| r[0] == ticket.id.to_s }
    raise NotFoundError, "##{ticket.id} was not found in the sheet" unless index

    if expected && rows[index] != expected
      raise ConflictError, "##{ticket.id} was changed elsewhere after it was loaded. Reload and edit again"
    end

    line = index + 2 # row 1 is the header; arrays are 0-based
    ticket.updated_at = @clock.call
    row = TicketMapper.to_row(ticket)
    @client.update_values("#{SHEET}!A#{line}:J#{line}", [row])
    @snapshots[ticket.id] = TicketMapper.pad(row)
    ticket
  end

  def archive(ticket, expected: snapshot(ticket.id))
    ticket.archived_at = @clock.call
    update(ticket, expected: expected)
  end

  def restore(ticket, expected: snapshot(ticket.id))
    ticket.archived_at = ""
    update(ticket, expected: expected)
  end

  private

  # Checks the header and returns only data rows, padded to WIDTH columns
  def data_rows
    values = @client.get_values(RANGE)
    TicketMapper.check_header!(values.first)
    values.drop(1).map { |r| TicketMapper.pad(r) }
  end
end
