# frozen_string_literal: true

# Entry point. Loaded last in index.html with data-eval="async"
require "js"

JS.global[:TicketAuth].whenReady.await # wait for the GIS script to load

auth   = Auth.new
client = SheetsClient.new(auth: auth)
repo   = TicketRepository.new(client, clock: -> { Clock.now_iso })
app    = App.new(repo: repo, client: client, auth: auth)
app.start
