# Architecture

Sonically is a static site. `index.html` loads plain CSS and JavaScript. There is no bundler, no compile step, and `package.json` exists only so CI can lint and smoke-test the page. Opening the files, or serving the repo with `python3 -m http.server`, is the whole frontend runtime.

Request and response shapes for the API Gateway live in [`docs/api-contract.md`](docs/api-contract.md). If a shape changes, that file, `js/api.js`, and `js/mock.js` are updated in the same pull request.

## How the page starts

`index.html` loads scripts in dependency order:

1. `js/config.js` sets `CONFIG`.
2. `js/sentry.js` defines `SentryClient` and tries to start it.
3. `js/storage.js`, `js/mock.js`, and `js/api.js` set up the profile, fake responses, and backend calls.
4. `js/spotify.js` defines `spotifyHref`, the helper every song link uses.
5. Feature scripts: `js/results.js`, `js/search.js`, `js/underground.js`, `js/billboard.js`, `js/chatbot.js`.
6. `js/main.js` starts search and the chatbot after `DOMContentLoaded`, and wires the "Reset my profile" button.

Most feature code is a global IIFE that returns a small public object. These are the ones in the repo today:

| Global | File | What it does |
|---|---|---|
| `CONFIG` | `js/config.js` | Plain object, not an IIFE. API URL, mock switches, timeouts, optional Sentry settings. |
| `SentryClient` | `js/sentry.js` | Optional error reporting. Also assigned to `globalThis.SentryClient`. |
| `Storage` | `js/storage.js` | Anonymous id and taste profile in `localStorage`. |
| `Mock` | `js/mock.js` | Fake `/recommend` and `/chat` responses. |
| `Api` | `js/api.js` | `recommend` and `sendChat`. The only module that calls API Gateway. |
| `spotifyHref` | `js/spotify.js` | A function, not an IIFE. Keeps a real `open.spotify.com` URL or builds a search URL. |
| `Results` | `js/results.js` | Song cards, loading skeletons, and errors. |
| `Search` | `js/search.js` | Mood form and quick-pick chips. |
| `Underground` | `js/underground.js` | Rising hip-hop list. Starts itself on `DOMContentLoaded`. |
| `Billboard` | `js/billboard.js` | Chart tabs. Starts itself on `DOMContentLoaded`. |
| `Chatbot` | `js/chatbot.js` | Corner chat panel ("Timmy's Space"). |

`js/main.js` is not an IIFE. It calls `Search.init()` and `Chatbot.init()`. Billboard and Underground do not wait for `main.js`. There is no `Vibe` module. The weekly vibe chart was removed (see below).

Song titles, artists, reasons, and chat text are written with `textContent`. A title from the API cannot inject HTML. The skeletons in `Results.showLoading` use a fixed HTML string that does not include API data.

## CONFIG and the mock switches

`CONFIG` in `js/config.js` is the only place environment settings live:

- `API_BASE_URL` is the API Gateway invoke URL, with no trailing slash: `https://pl9ecldw98.execute-api.us-east-1.amazonaws.com`.
- `MOCK` is one boolean per feature. `true` returns data from `js/mock.js`. `false` calls the live API.
- `MOCK.recommend` is `true`. Mood search still uses fake songs.
- `MOCK.chat` is `false`. The chatbot calls live `POST /chat`.
- `REQUEST_TIMEOUT_MS` is 15000. `CHAT_HISTORY_LIMIT` is 6. Only the last six messages are sent to `/chat`.
- `SENTRY_DSN` is `""`. Reporting stays off until that string is a real DSN. `SENTRY_ENVIRONMENT`, `SENTRY_RELEASE`, and `SENTRY_SAMPLE_RATE` are unused until then.

There is no `MOCK.vibe` switch. It left with the weekly chart.

## API Gateway

`js/api.js` is the only file that calls the API Gateway. `Api.recommend` and `Api.sendChat` check the matching `CONFIG.MOCK` flag, then either return `Mock` or `POST` JSON to `API_BASE_URL`.

The shared `request` helper sets `Content-Type: application/json`, aborts after `REQUEST_TIMEOUT_MS`, and turns a non-2xx body into an `Error`. A 200 whose JSON is the wrong shape is still returned to the UI. That mismatch is reported to Sentry when reporting is on. The body itself is not.

`Api` sends `userId` and `profile` from `Storage`. The id is a `crypto.randomUUID()` stored as `mbsr_user_id`. The profile is stored as `mbsr_profile`, with `genres`, `artists`, `energy`, `avoid`, and `contexts`. "Reset my profile" deletes both keys and clears the chat. The next id is created on the following request.

What is live, and what is not:

- `POST /chat` is live. `Chatbot` shows the `reply` and, when one comes back, saves `profile` for the next recommendation. The contract is section 2 of [`docs/api-contract.md`](docs/api-contract.md).
- `POST /recommend` is implemented in `Api` and described in section 1 of the contract, but `MOCK.recommend` is still `true`, so the browser does not call it. Search shows the sample songs from `js/mock.js`. Set that switch to `false` when the endpoint is ready. No other file should need to change, because `Mock.recommend` already returns the contract's shape (`moodTag` and `songs`).

The README states that the browser never calls Bedrock or Spotify itself, and that API Gateway sits in front of Lambda. The Lambda source is not in this repo. This frontend only knows the invoke URL and the JSON contract.

`js/billboard.js` and `js/underground.js` also call `fetch`, but not for API Gateway. They load chart JSON. The comment at the top of `js/api.js` says nothing else should call `fetch`. That is true for the backend. It is not true for the chart files.

## Billboard charts

Billboard has no public API the browser can use, and `billboard.com` does not allow cross-origin fetches. `scripts/fetch_billboard.py` reads the public chart pages on the server and writes `data/billboard-top10.json`. The four tabs are:

| Tab | Key | Billboard chart | Page slug |
|---|---|---|---|
| Hot 100 | `hot-100` | Billboard Hot 100 | `hot-100` |
| Hip-Hop/Rap | `rap` | Hot Rap Songs | `rap-song` |
| Pop | `pop` | Pop Airplay | `pop-songs` |
| Country | `country` | Hot Country Songs | `country-songs` |

Hip-Hop/Rap uses Hot Rap Songs, not the year-end list. Each row is rank, cover, title, and artist, and the row links to Spotify through `spotifyHref`.

`main` requires a pull request, so the refresh job cannot commit there. [`.github/workflows/billboard-charts.yml`](.github/workflows/billboard-charts.yml) publishes both chart files on the unprotected `billboard-data` branch. It runs on Tuesdays at 23:00 UTC (after Billboard posts the weekly charts), on Fridays at 15:00 UTC (Fresh Finds updates through the week), and on `workflow_dispatch`. It creates `billboard-data` from the current commit if the branch is missing, and it skips a file whose contents did not change.

The page loads both copies and keeps the one with the newer `fetchedAt`:

- Live: `https://raw.githubusercontent.com/tre-mac/Sonically/billboard-data/data/billboard-top10.json` (`raw.githubusercontent.com` sends open CORS).
- Snapshot: `data/billboard-top10.json`, the copy committed in this repo, used when the branch is missing or the live file is older or invalid.

Exact Spotify track URLs for Billboard songs come from `scripts/spotify_links.py` during that job, and only when the Actions secrets `SPOTIFY_CLIENT_ID` and `SPOTIFY_CLIENT_SECRET` are set. Without them the job still succeeds and stores an `open.spotify.com` search for the title and artist. Those secrets are not in the repo.

## Underground

`scripts/fetch_underground.py` reads Spotify's public embed for the Fresh Finds Hip-Hop playlist (`37i9dQZF1DWW4igXXl2Qkp`) and takes the first five tracks. Those rows already have Spotify track ids, so the links are exact track URLs with no API key. Cover art comes from Spotify's public oEmbed endpoint. The same workflow publishes `data/underground-top5.json` on `billboard-data`.

`js/underground.js` uses the same live-then-snapshot pattern as Billboard, with an 8 second timeout. The section sits above the Billboard list. Rows are Spotify links.

## Sentry

Error reporting is off until `SENTRY_DSN` in `js/config.js` is a real browser DSN. `js/sentry.js` loads the errors-only Sentry browser bundle, pinned to 11.23.0 with a subresource integrity hash, only when the DSN matches the expected shape and the page is not `localhost`, `127.0.0.1`, `::1`, or `file://`. Local development and the Playwright smoke test never contact Sentry. If the CDN script fails, the page keeps working and does not report.

When it is on, it reports uncaught errors, unhandled rejections, failed `Api` calls (`recommend` or `chat`: timeout, HTTP error, network error, or a 200 with the wrong shape), and failed Billboard or underground loads (`live` or `snapshot`). Chat text, mood text, replies, the taste profile, and the anonymous user id are not attached. The README's "Error reporting (Sentry)" section is the turn-on checklist. The DSN is a public client key, not an AWS or Spotify secret.

## CI

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs on every pull request and on every push to `main`. It does not deploy the site and does not refresh chart data. Permissions are `contents: read`. Both jobs use Node 22 and `npm ci`.

- **lint** runs `npm run lint`: ESLint on `js/`, `tests/`, and `playwright.config.js`; Stylelint on `css/**/*.css`; html-validate on `index.html`.
- **smoke** installs Chromium and runs `npm test`. Playwright serves the repo with `python3 -m http.server` on `127.0.0.1:4173`. The test stubs Billboard JSON, underground JSON, and any API Gateway call, so it does not hit live `/chat` or a paid API. It checks the title, a mood search, all four Billboard tabs, the five underground rows, and that the chat panel opens. It does not send a chat message.

## Deployment

As far as this repo shows it, deployment is external. The README says a merge to `main` is published by CodePipeline (Source, then Deploy) to S3 and CloudFront. There is no CodePipeline definition, buildspec, CloudFormation template, bucket name, or CloudFront hostname in the repo, and neither GitHub Actions workflow deploys the site. `npm` is not part of the site build. The files that get published are the static HTML, CSS, JS, and the committed `data/` snapshots.

The API Gateway URL above is the backend the browser is configured to call. Confirming that CodePipeline is actually attached to this repo, and which CloudFront host it serves, has to be done in AWS. It is not recorded here.

## Data flow

```mermaid
flowchart TD
  subgraph browser [Browser]
    Search[Search]
    Chatbot[Chatbot]
    Api[Api]
    Mock[Mock]
    Billboard[Billboard]
    Underground[Underground]
    SentryClient[SentryClient]
  end

  Search --> Api
  Chatbot --> Api
  Api -->|"MOCK.recommend is true"| Mock
  Api -->|"POST /chat"| Gateway["API Gateway us-east-1"]
  Billboard --> Branch["billboard-data branch via raw.githubusercontent.com"]
  Billboard --> Snapshot["Committed data/*.json"]
  Underground --> Branch
  Underground --> Snapshot
  Workflow["billboard-charts.yml"] --> Branch
  SentryClient -->|"only after a DSN is set, and never on localhost"| Sentry[Sentry]
```

`POST /recommend` is drawn as the mock path because that is what the browser does today. The live path is the same `Api.request` helper, aimed at `/recommend`, once `MOCK.recommend` is `false`. The handlers behind API Gateway are described in [`docs/api-contract.md`](docs/api-contract.md). Their code is not in this repo.

## Weekly vibe is not a live feature

The weekly vibe chart was removed from the page. `js/vibe.js`, `css/vibe.css`, and the `GET /vibe` call are gone. `main.js` does not start a vibe view, and the smoke test does not look for one. It still answers a `/vibe` request with a stub so an accidental call would not leave the machine, but the page does not make that call.

[`docs/api-contract.md`](docs/api-contract.md) still documents `GET /vibe` in section 3, and the `POST /recommend` notes still say the backend writes mood history for `/vibe`. That is leftover contract text. It is not a feature the site shows.
