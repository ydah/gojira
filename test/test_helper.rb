# frozen_string_literal: true

require "minitest/autorun"
root = File.expand_path("..", __dir__)
%w[ticket ticket_mapper ticket_query ticket_repository sheet_template].each do |f|
  require File.join(root, "src/domain", f)
end
require File.join(root, "src/ui/views")

# Stand-in for SheetsClient. Holds the sheet as a 2D array
class FakeClient
  attr_reader :sheet, :calls

  def initialize(rows = [TicketMapper::HEADER.dup])
    @sheet = rows
    @calls = []
  end

  def get_values(range)
    @calls << [:get, range]
    @sheet.map { |r| r.map(&:to_s) }.map { |r| r.reverse.drop_while(&:empty?).reverse } # trailing empty cells are omitted, like the API
  end

  def append_values(range, rows)
    @calls << [:append, range]
    rows.each { |r| @sheet << r.map(&:to_s) }
  end

  def update_values(range, rows)
    @calls << [:update, range]
    line = range[/A(\d+):/, 1].to_i
    @sheet[line - 1] = rows.first.map(&:to_s)
  end
end
