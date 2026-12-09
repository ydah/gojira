# frozen_string_literal: true

# Pure Ruby that only builds HTML strings. It never touches the DOM, so CRuby can test it
module Views
  STATUS_LABEL   = { "todo" => "To do", "doing" => "Doing", "waiting" => "Waiting", "done" => "Done" }.freeze
  PRIORITY_LABEL = { "high" => "High", "mid" => "Medium", "low" => "Low" }.freeze
  ESCAPE = { "&" => "&amp;", "<" => "&lt;", ">" => "&gt;", '"' => "&quot;", "'" => "&#39;" }.freeze

  module_function

  def h(value) = value.to_s.gsub(/[&<>"']/, ESCAPE)

  def ticket_list(tickets, today:)
    return %(<p class="empty">No matching tickets</p>) if tickets.empty?

    <<~HTML
      <table class="tickets">
        <thead><tr><th>#</th><th>Title</th><th>Status</th><th>Priority</th><th>Due</th><th>Tags</th></tr></thead>
        <tbody>#{tickets.map { |t| ticket_row(t, today) }.join}</tbody>
      </table>
    HTML
  end

  def ticket_row(t, today)
    classes = ["st-#{t.status}", "pr-#{t.priority}"]
    classes << "overdue" if t.overdue?(today)
    classes << "archived" if t.archived?
    tags = t.tags.map { |tag| %(<span class="tag">#{h tag}</span>) }.join
    <<~HTML
      <tr class="#{h classes.join(' ')}" data-id="#{t.id.to_i}">
        <td class="id">#{t.id.to_i}</td>
        <td class="title">#{h t.title}</td>
        <td>#{h STATUS_LABEL.fetch(t.status, t.status)}</td>
        <td>#{h PRIORITY_LABEL.fetch(t.priority, t.priority)}</td>
        <td>#{h t.due}</td>
        <td>#{tags}</td>
      </tr>
    HTML
  end

  def tag_options(tickets, selected)
    tags = tickets.flat_map(&:tags).uniq.sort
    [%(<option value="">All tags</option>),
     *tags.map { |t| %(<option value="#{h t}"#{' selected' if t == selected}>#{h t}</option>) }].join
  end

  def summary(tickets)
    active = tickets.reject(&:archived?)
    STATUS_LABEL.map { |key, label| "#{label} #{active.count { |t| t.status == key }}" }.join(" / ")
  end
end
