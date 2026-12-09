# frozen_string_literal: true

require "js"

# Holds UI state and connects DOM events to the repository
class App
  STORAGE_KEY = "gojira.spreadsheet-id"

  class BusyError < StandardError; end

  def initialize(repo:, client:, auth:, doc: JS.global[:document], storage: JS.global[:localStorage])
    @repo = repo
    @client = client
    @auth = auth
    @doc = doc
    @storage = storage
    @tickets = []
    @query = TicketQuery.new
    @editing = nil
    @editing_snapshot = nil
    @busy = false
  end

  def start
    Async.on_error = ->(e) { show_error(e) }
    @client.spreadsheet_id = stored_spreadsheet_id
    bind_events
    el("boot")[:hidden] = true
    el("app")[:hidden] = false
    render
  end

  # ---- Actions (call inside Async.run) -----------------------------------

  def sign_in
    @auth.token # the popup opens here (call right after a click)
    configured? ? reload : render
  end

  def reload
    return render unless configured?

    busy("Loading…") { @tickets = @repo.all }
    @synced_at = Clock.now
    skipped = @repo.skipped_rows
    notify("Skipped row(s) #{skipped.join(', ')}: invalid id", :warn) unless skipped.empty?
    render
  end

  def create_sheet
    busy("Creating spreadsheet…") do
      res = @client.create_spreadsheet(SheetTemplate.create_body("gojira"))
      remember_spreadsheet(res.fetch("spreadsheetId"))
      @client.batch_update(SheetTemplate.format_requests)
    end
    notify("Spreadsheet created")
    reload
  end

  def save_editor
    ticket = ticket_from_form
    return notify(ticket.errors.join(" / "), :error) unless ticket.valid?

    busy("Saving…") do
      ticket.id ? @repo.update(ticket, expected: @editing_snapshot) : @repo.create(ticket)
    end
    el("editor").close
    notify("Saved ##{ticket.id}")
    reload
  end

  def toggle_archive
    ticket = Ticket.new(**@editing.to_h)
    busy("Updating…") do
      if ticket.archived?
        @repo.restore(ticket, expected: @editing_snapshot)
      else
        @repo.archive(ticket, expected: @editing_snapshot)
      end
    end
    el("editor").close
    reload
  end

  # ---- Events ------------------------------------------------------------

  def bind_events
    on_click("login")  { Async.run { sign_in } }
    on_click("logout") { @auth.sign_out; render }
    on_click("reload") { Async.run { reload } }
    on_click("new")    { open_editor(Ticket.new) }
    on_click("create-sheet") { Async.run { create_sheet } }
    on_click("use-sheet") do
      remember_spreadsheet(SheetTemplate.extract_id(el("sheet-id-input")[:value]))
      Async.run { reload }
    end
    on_click("change-sheet") do
      remember_spreadsheet("")
      @tickets = []
      render
    end
    on_click("archive") { Async.run { toggle_archive } }
    on_click("cancel")  { el("editor").close }

    # One listener for the whole list instead of one per row (survives re-rendering)
    el("list").addEventListener("click") do |e|
      row = e[:target].closest("tr[data-id]")
      open_editor(find_ticket(row[:dataset][:id].to_s.to_i)) unless row == JS::Null
    end
    el("filters").addEventListener("input") { |_e| read_filters; render_list }
    el("editor-form").addEventListener("submit") do |e|
      e.preventDefault
      Async.run { save_editor }
    end
    # Reload when returning from another tab or the sheet (only with a live token and no open editor)
    JS.global[:window].addEventListener("focus") do |_e|
      Async.run { reload } if @auth.signed_in? && configured? && !editor_open? && !@busy
    end
  end

  # ---- Rendering ---------------------------------------------------------

  def render
    signed_in = @auth.signed_in?
    el("login")[:hidden]   = signed_in
    el("logout")[:hidden]  = !signed_in
    el("setup")[:hidden]   = !signed_in || configured?
    el("main-view")[:hidden] = !signed_in || !configured?
    el("signed-out")[:hidden] = signed_in
    link = el("open-sheet")
    link[:href] = "https://docs.google.com/spreadsheets/d/#{@client.spreadsheet_id}/edit"
    link[:hidden] = !configured?
    el("change-sheet")[:hidden] = !signed_in || !configured?
    render_list
  end

  def render_list
    el("list")[:innerHTML] = Views.ticket_list(@query.apply(@tickets), today: Clock.today)
    el("tag-filter")[:innerHTML] = Views.tag_options(@tickets, @query.tag)
    el("summary")[:textContent] = Views.summary(@tickets)
    el("synced-at")[:textContent] = @synced_at ? "Last loaded #{@synced_at.strftime('%H:%M:%S')}" : ""
  end

  def open_editor(ticket)
    @editing = ticket
    @editing_snapshot = ticket.id && @repo.snapshot(ticket.id)
    form = el("editor-form")
    { "title" => ticket.title, "status" => ticket.status, "priority" => ticket.priority,
      "due" => ticket.due, "tags" => ticket.tags.join(", "), "body" => ticket.body }.each do |name, value|
      form[:elements][name][:value] = value
    end
    el("editor-heading")[:textContent] = ticket.id ? "Edit ##{ticket.id}" : "New ticket"
    archive = el("archive")
    archive[:hidden] = ticket.id.nil?
    archive[:textContent] = ticket.archived? ? "Unarchive" : "Archive"
    el("editor").showModal
  end

  # ---- Helpers -----------------------------------------------------------

  private

  def el(id) = @doc.getElementById(id)

  def on_click(id, &handler)
    el(id).addEventListener("click") { |_e| handler.call }
  end

  def form_value(name) = el("editor-form")[:elements][name][:value].to_s

  def ticket_from_form
    Ticket.new(**@editing.to_h,
               title: form_value("title").strip,
               status: form_value("status"),
               priority: form_value("priority"),
               due: form_value("due"),
               tags: form_value("tags").split(",").map(&:strip).reject(&:empty?),
               body: form_value("body"))
  end

  def read_filters
    checked = JS.global[:Array].from(@doc.querySelectorAll("#filters input[name=status]:checked")).to_a
    @query.statuses = checked.map { |c| c[:value].to_s }
    @query.keyword = el("keyword")[:value].to_s
    @query.tag = el("tag-filter")[:value].to_s
    @query.show_archived = el("show-archived")[:checked] == JS::True
    @query.sort = el("sort")[:value].to_s
  end

  def find_ticket(id) = @tickets.find { |t| t.id == id }
  def editor_open? = el("editor")[:open] == JS::True
  def configured? = !@client.spreadsheet_id.to_s.empty?

  def stored_spreadsheet_id
    v = @storage.getItem(STORAGE_KEY)
    v == JS::Null ? "" : v.to_s # to_s on null would give "null"
  end

  def remember_spreadsheet(id)
    @storage.setItem(STORAGE_KEY, id)
    @client.spreadsheet_id = id
  end

  # Prevents double submission and shows a progress message
  def busy(message)
    raise BusyError, "Please wait until the previous operation finishes" if @busy

    @busy = true
    @doc[:body][:classList].add("busy")
    el("status")[:textContent] = message
    begin
      yield
    ensure
      @busy = false
      @doc[:body][:classList].remove("busy")
      el("status")[:textContent] = ""
    end
  end

  def notify(message, level = :info)
    toast = el("toast")
    toast[:textContent] = message
    toast[:className] = "show #{level}"
    JS.global.setTimeout(-> { toast[:className] = "" }, level == :info ? 3000 : 8000)
  end

  def show_error(error)
    message =
      case error
      when Auth::Error, SheetsClient::AuthError
        render
        "Sign-in required. Click \"Sign in with Google\""
      when TicketRepository::ConflictError, TicketRepository::NotFoundError,
           SheetsClient::ApiError, TicketMapper::HeaderError, BusyError
        error.message
      else
        "Unexpected error: #{error.class}: #{error.message}"
      end
    notify(message, :error)
  end
end
