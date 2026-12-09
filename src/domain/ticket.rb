# frozen_string_literal: true

require "date"

# Value object for a single ticket (pure Ruby, no JS dependency)
class Ticket
  STATUSES   = %w[todo doing waiting done].freeze
  PRIORITIES = %w[high mid low].freeze
  FIELDS = %i[id title status priority due tags body created_at updated_at archived_at].freeze

  attr_accessor(*FIELDS)

  def initialize(**attrs)
    FIELDS.each { |f| public_send(:"#{f}=", attrs[f]) }
    @title    = @title.to_s
    @status   = "todo" if @status.to_s.empty?
    @priority = "mid"  if @priority.to_s.empty?
    @due      = @due.to_s
    @tags     = Array(@tags)
    @body     = @body.to_s
  end

  def archived? = !archived_at.to_s.empty?
  def done?     = status == "done"

  def overdue?(today)
    return false if due.empty? || done?
    Date.iso8601(due) < today
  rescue Date::Error
    false
  end

  def errors
    errs = []
    errs << "Title is required" if title.strip.empty?
    errs << "Invalid status: #{status}" unless STATUSES.include?(status)
    errs << "Invalid priority: #{priority}" unless PRIORITIES.include?(priority)
    errs << "Due date must be YYYY-MM-DD" unless due.empty? || valid_date?(due)
    errs
  end

  def valid? = errors.empty?

  def to_h = FIELDS.to_h { |f| [f, public_send(f)] }

  private

  def valid_date?(s)
    s.match?(/\A\d{4}-\d{2}-\d{2}\z/) && Date.valid_date?(*s.split("-").map(&:to_i))
  end
end
