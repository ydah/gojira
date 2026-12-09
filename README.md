# gojira

A personal ticket tracker that stores its data in a Google Spreadsheet. The UI logic is written in Ruby and runs in the browser on [ruby.wasm](https://github.com/ruby/ruby.wasm). There is no backend: it is a set of static files served from `localhost`.

## Features

- List, filter (status, keyword, tag, archived) and sort (due date, priority, last updated, number) tickets
- Create, edit, archive and restore tickets
- Creates its own spreadsheet with a header row, plain-text columns and dropdowns for status and priority
- Safe with direct edits to the sheet: rows are looked up by `id` on every write, and a save is refused if the row changed since the editor was opened
- Rows with an invalid `id` are skipped and reported instead of breaking the list
- Reloads automatically when the window regains focus

## How it works

```
Browser (http://localhost:8000)
├── js/auth.js        Google Identity Services token client, wrapped in Promises
└── Ruby 4.0 (wasm)   src/**/*.rb
    └── fetch ──────▶ Google Sheets API v4 ──▶ your spreadsheet
```

- Ruby is loaded from jsDelivr (`@ruby/4.0-wasm-wasi@2.10.1`) via `<script type="text/ruby">` tags.
- Authentication uses the OAuth token model with the `drive.file` scope, so the app can only access spreadsheets it created.
- The access token is kept in memory only. Reloading the page requires signing in again (the popup closes immediately once consent has been granted).

## Requirements

- A Google account
- A recent Chrome, Edge or Firefox
- Python 3 (to serve the files) or Ruby with `webrick`
- Ruby 3.2+ (only for running the tests)

## Setup

### 1. Google Cloud

1. Create a project at <https://console.cloud.google.com/projectcreate>.
2. Enable the [Google Sheets API](https://console.cloud.google.com/apis/library/sheets.googleapis.com).
3. Open [Google Auth Platform](https://console.cloud.google.com/auth/overview) and click **Get started**. Choose **External** as the audience.
4. Under **Audience**, keep the publishing status as **Testing** and add your own address as a test user.
5. Under **Data Access**, add the scope `https://www.googleapis.com/auth/drive.file`.
6. Under **Clients**, create a **Web application** client with `http://localhost:8000` as an authorized JavaScript origin (no trailing slash). Copy the client ID.

No billing account is needed.

### 2. Configure

```sh
cp js/config.example.js js/config.js
```

Put your client ID in `js/config.js`. This file is ignored by Git.

### 3. Run

```sh
./start.sh          # or start.bat on Windows
```

Open <http://localhost:8000/>. Use `localhost`, not `127.0.0.1`, or Google rejects the sign-in with `origin_mismatch`.

Click **Sign in with Google**, then **Create a new spreadsheet**. To use the same spreadsheet in another browser, sign in and paste its URL into **Use this spreadsheet**.

## Spreadsheet format

The sheet is named `tickets`. Row 1 is the header and each following row is one ticket. The app reads and writes columns A to J only, so you can use column K onward for your own notes.

| Column | Header | Values |
|---|---|---|
| A | `id` | Number assigned by the app |
| B | `title` | Required |
| C | `status` | `todo` / `doing` / `waiting` / `done` |
| D | `priority` | `high` / `mid` / `low` |
| E | `due` | `YYYY-MM-DD` or empty |
| F | `tags` | Comma-separated |
| G | `body` | Free text |
| H | `created_at` | ISO 8601 with offset |
| I | `updated_at` | ISO 8601 with offset |
| J | `archived_at` | Empty unless archived |

Values are written with `valueInputOption=RAW`, so a title such as `=1+1` is stored as text, not as a formula.

## Tests

```sh
ruby test/domain_test.rb
```

The tests cover the pure Ruby code (`src/domain` and `src/ui/views.rb`) with a fake Sheets client. Code under `src/infra` and `src/ui/app.rb` needs a browser.

## Project structure

```
index.html            Page layout and script load order
css/app.css
js/auth.js            GIS token client wrapper (window.TicketAuth)
js/config.example.js  Template for js/config.js
src/domain/           Pure Ruby: Ticket, mapping, queries, repository, sheet template
src/infra/            JS-dependent: Async, Clock, Auth, SheetsClient
src/ui/               Views (HTML strings) and App (state and events)
src/main.rb           Wiring and startup
test/                 Minitest suite
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| Stuck at "Loading Ruby…" | Open the app over HTTP, not `file://`. Check that `ruby+stdlib.wasm` loaded in the Network tab |
| `origin_mismatch` | Open `http://localhost:8000`. Changes to the OAuth client can take a few minutes to apply |
| `access_denied` | Add your account as a test user |
| `Sheets API 403` | The `drive.file` scope only allows spreadsheets created by this app |
| `Unexpected header in row 1` | Restore row 1 and make sure the tab is named `tickets` |
| Consent screen appears again | Expected about every 7 days while the app is in Testing |

## Limitations

- Single user. Simultaneous edits in the sheet and the app are detected, but changes made within the same second may not be.
- The first load downloads about 10 MB (gzip) of Ruby. Later loads are served from the browser cache.
- Requires network access to jsDelivr and Google.

## License

[MIT](LICENSE)
