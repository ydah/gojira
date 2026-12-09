# frozen_string_literal: true

# Filters and sorts the ticket list (pure Ruby)
class TicketQuery
  PRIORITY_ORDER = { "high" => 0, "mid" => 1, "low" => 2 }.freeze
  SORTS = %w[due priority updated id].freeze

  attr_accessor :statuses, :keyword, :tag, :show_archived, :sort

  def initialize(statuses: %w[todo doing waiting], keyword: "", tag: "", show_archived: false, sort: "due")
    @statuses = statuses
    @keyword = keyword
    @tag = tag
    @show_archived = show_archived
    @sort = sort
  end

  def apply(tickets)
    sort_tickets(tickets.select { |t| match?(t) })
  end

  def match?(t)
    return false if t.archived? && !show_archived
    return false unless statuses.include?(t.status)
    return false unless tag.empty? || t.tags.include?(tag)
    return true if keyword.strip.empty?

    kw = keyword.strip.downcase
    [t.title, t.body, *t.tags].any? { |s| s.downcase.include?(kw) }
  end

  private

  def sort_tickets(list)
    case sort
    when "priority" then list.sort_by { |t| [PRIORITY_ORDER.fetch(t.priority, 9), due_key(t), t.id.to_i] }
    when "updated"  then list.sort_by { |t| t.updated_at.to_s }.reverse
    when "id"       then list.sort_by { |t| t.id.to_i }
    else                 list.sort_by { |t| [due_key(t), PRIORITY_ORDER.fetch(t.priority, 9), t.id.to_i] }
    end
  end

  # tickets without a due date go last
  def due_key(t) = t.due.empty? ? "9999-99-99" : t.due
end
