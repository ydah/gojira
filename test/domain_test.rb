# frozen_string_literal: true

require_relative "test_helper"

class TicketTest < Minitest::Test
  def test_defaults_and_validation
    t = Ticket.new(title: " ")
    assert_equal "todo", t.status
    assert_equal "mid", t.priority
    refute t.valid?
    assert_includes t.errors, "Title is required"
  end

  def test_due_validation
    assert Ticket.new(title: "a", due: "2028-02-29").valid?
    refute Ticket.new(title: "a", due: "2026-02-30").valid?
    refute Ticket.new(title: "a", due: "12/20").valid?
  end

  def test_overdue
    today = Date.new(2026, 12, 9)
    assert Ticket.new(title: "a", due: "2026-12-08").overdue?(today)
    refute Ticket.new(title: "a", due: "2026-12-09").overdue?(today)
    refute Ticket.new(title: "a", due: "2026-12-08", status: "done").overdue?(today)
  end
end

class TicketMapperTest < Minitest::Test
  def test_round_trip_and_short_row
    t = TicketMapper.from_row(["3", "Shopping", "doing", "", "2026/12/1", "chores,  weekend"])
    assert_equal 3, t.id
    assert_equal "mid", t.priority
    assert_equal "2026-12-01", t.due
    assert_equal %w[chores weekend], t.tags
    assert_equal "", t.archived_at
    assert_equal [3, "Shopping", "doing", "mid", "2026-12-01", "chores, weekend", "", "", "", ""], TicketMapper.to_row(t)
  end

  def test_invalid_id
    assert_raises(ArgumentError) { TicketMapper.from_row(["T-1", "x"]) }
    assert_raises(ArgumentError) { TicketMapper.from_row(["", "x"]) }
  end

  def test_header_check
    TicketMapper.check_header!(TicketMapper::HEADER + ["free column"])
    assert_raises(TicketMapper::HeaderError) { TicketMapper.check_header!(%w[id name]) }
    assert_raises(TicketMapper::HeaderError) { TicketMapper.check_header!(nil) }
  end
end

class TicketQueryTest < Minitest::Test
  def tickets
    [
      Ticket.new(id: 1, title: "Buy milk", status: "todo", priority: "low", due: "2026-12-20", tags: ["chores"]),
      Ticket.new(id: 2, title: "Invoice", status: "doing", priority: "high", due: "", tags: ["work"]),
      Ticket.new(id: 3, title: "Old", status: "done", priority: "mid", due: "2026-12-01"),
      Ticket.new(id: 4, title: "On hold", status: "todo", priority: "high", due: "2026-12-10", archived_at: "2026-12-01T00:00:00+09:00")
    ]
  end

  def test_default_hides_done_and_archived_sorted_by_due
    assert_equal [1, 2], TicketQuery.new.apply(tickets).map(&:id)
  end

  def test_keyword_tag_archived_sort
    q = TicketQuery.new(statuses: Ticket::STATUSES, show_archived: true, sort: "priority")
    assert_equal [4, 2, 3, 1], q.apply(tickets).map(&:id)
    q.keyword = "milk"
    assert_equal [1], q.apply(tickets).map(&:id)
    q.keyword = ""
    q.tag = "work"
    assert_equal [2], q.apply(tickets).map(&:id)
  end
end

class TicketRepositoryTest < Minitest::Test
  def setup
    @client = FakeClient.new
    @now = "2026-12-09T22:00:00+09:00"
    @repo = TicketRepository.new(@client, clock: -> { @now })
  end

  def test_create_assigns_sequential_id_and_appends
    a = @repo.create(Ticket.new(title: "A"))
    b = @repo.create(Ticket.new(title: "B"))
    assert_equal [1, 2], [a.id, b.id]
    assert_equal %w[1 A todo mid], @client.sheet[1].first(4)
    assert_equal @now, b.created_at
  end

  def test_update_writes_the_right_line
    @repo.create(Ticket.new(title: "A"))
    @repo.create(Ticket.new(title: "B"))
    t = @repo.all.find { |x| x.id == 2 }
    t.status = "done"
    @now = "2026-12-09T23:00:00+09:00"
    @repo.update(t)
    assert_equal [:update, "tickets!A3:J3"], @client.calls.last
    assert_equal "done", @client.sheet[2][2]
    assert_equal "2026-12-09T23:00:00+09:00", @client.sheet[2][8]
  end

  def test_conflict_when_sheet_changed_after_load
    @repo.create(Ticket.new(title: "A"))
    t = @repo.all.first
    snapshot = @repo.snapshot(t.id)
    @client.sheet[1][1] = "Edited directly in the sheet"
    @repo.all # even after a reload, passing the snapshot taken when editing began detects the conflict
    t.title = "Value from the form"
    assert_raises(TicketRepository::ConflictError) { @repo.update(t, expected: snapshot) }
  end

  def test_rows_deleted_above_are_handled
    3.times { |i| @repo.create(Ticket.new(title: "T#{i}")) }
    t = @repo.all.find { |x| x.id == 3 }
    snapshot = @repo.snapshot(3)
    @client.sheet.delete_at(1) # delete #1 in the sheet -> #3 moves from line 4 to line 3
    t.title = "renamed"
    @repo.update(t, expected: snapshot)
    assert_equal [:update, "tickets!A3:J3"], @client.calls.last
  end

  def test_skips_bad_rows_and_blank_rows
    @client.sheet << ["abc", "row with a broken id"] << [] << ["5", "ok"]
    list = @repo.all
    assert_equal [5], list.map(&:id)
    assert_equal [2], @repo.skipped_rows
  end

  def test_archive_and_restore
    @repo.create(Ticket.new(title: "A"))
    t = @repo.all.first
    @repo.archive(t)
    assert @repo.all.first.archived?
    @repo.restore(@repo.all.first)
    refute @repo.all.first.archived?
  end

  def test_header_mismatch
    client = FakeClient.new([%w[ID Title]])
    assert_raises(TicketMapper::HeaderError) { TicketRepository.new(client, clock: -> { @now }).all }
  end
end

class ViewsAndTemplateTest < Minitest::Test
  def test_escape
    html = Views.ticket_row(Ticket.new(id: 1, title: %(<img src=x onerror="alert(1)">), tags: ["<b>"]), Date.new(2026, 1, 1))
    refute_includes html, "<img"
    refute_includes html, "<b>"
    assert_includes html, "&lt;img"
  end

  def test_extract_id
    url = "https://docs.google.com/spreadsheets/d/1AbC_d-EF/edit#gid=0"
    assert_equal "1AbC_d-EF", SheetTemplate.extract_id(url)
    assert_equal "1AbC_d-EF", SheetTemplate.extract_id(" 1AbC_d-EF ")
  end

  def test_create_body_has_header
    body = SheetTemplate.create_body("gojira")
    values = body["sheets"][0]["data"][0]["rowData"][0]["values"].map { |v| v["userEnteredValue"]["stringValue"] }
    assert_equal TicketMapper::HEADER, values
  end
end
