# SONICALLY (MBSR Web App)

Mood-based song recommendations. Describe how you feel, get a soundtrack. Built with plain HTML/CSS/JS and deployed by CodePipeline (Source → Deploy) to S3 + CloudFront.

## Documentation

- [Architecture](Architecture.md)
- [Project overview](project-overview.md)
- [About the team](abouttheteam.md)
- [Demos](demos.md)

## Features

| # | Feature | HTML section | Files |
|---|---------|--------------|-------|
| 1 | Mood search bar + quick-pick chips | `#search-section` | `css/search.css`, `js/search.js` |
| 2 | Song result cards | `#results-section` | `css/results.css`, `js/results.js` |
| 3 | Corner chatbot (builds the taste profile) | `#chat-panel` | `css/chatbot.css`, `js/chatbot.js` |

Shared: `css/base.css` (colors and layout), `js/config.js` (API URL, mock switch, and optional Sentry DSN), `js/sentry.js` (error reporting, off until a DSN is set), `js/storage.js` (anonymous ID and profile), `js/api.js` (all backend calls), `js/mock.js` (fake data), `js/main.js` (startup).

## Run locally

```bash
python3 -m http.server 8000
# open http://localhost:8000
```

`MOCK` in `js/config.js` has one switch per feature (`recommend`, `chat`). `true` means that feature uses fake data from `js/mock.js`, with no backend needed; `false` means it calls the live API at `API_BASE_URL`. Both are live: the search bar calls `POST /recommend` and the chatbot calls `POST /chat`, both on `API_BASE_URL`. The Recommend Lambda behind `/recommend` searches the Bedrock knowledge base. Set a switch back to `true` to work on that feature without AWS. `docs/api-contract.md` lists the `/recommend` response shapes the page can read. They do not depend on which Bedrock model the knowledge base uses.

## Recommend Lambda

`lambda/recommend/lambda_function.py` is the code for the Lambda behind the search bar. It searches the Bedrock knowledge base (`Retrieve`), asks a model to pick songs from the results (the Converse API, which works with any Bedrock text model), and returns the `{ moodTag, songs }` shape in `docs/api-contract.md`. It needs no packages beyond the `boto3` the Python runtime provides. Paste it into the Lambda console's code editor, or upload it as a .zip.

- Runtime: Python 3.12 or later. Handler: `lambda_function.lambda_handler`. Timeout: 30 seconds.
- Environment variables: `KNOWLEDGE_BASE_ID` and `MODEL_ID` (a model ID, inference profile ID, or ARN) are required. `NUM_RESULTS`, `PROMPT_PASSAGES`, `MAX_SONGS`, `MAX_TOKENS`, and `TEMPERATURE` are optional.
- Before searching, the model turns the mood and taste profile into target `valence` and `energy` values (0.0–1.0), and the Lambda computes the target `mood` as `valence × energy`. Search results are ranked by how close their values are, and the closest go to the model to pick from.
- The execution role needs `bedrock:Retrieve` on the knowledge base and `bedrock:InvokeModel` on the model (and, for an inference profile, on the profile and the models it routes to).
- It sits behind the `POST /recommend` route on the API Gateway HTTP API (Lambda integration, payload format 2.0). CORS is set on the API, not in the code.

This folder is not deployed by the pipeline to Lambda. Changes here have to be copied to the function by hand.

## Checks

`.github/workflows/ci.yml` lints the site and runs a browser smoke test on every pull request and on every push to `main`. `package.json` is dev tooling only. The site is still plain HTML/CSS/JS and still has no build step. Pull requests into `main` also run the `review-label-gate` check. See [Pull requests](#pull-requests).

```bash
npm ci
npm run lint                      # ESLint, Stylelint, and html-validate
npx playwright install chromium
npm test                          # Playwright smoke test
```

`npm test` starts `python3 -m http.server` itself. The smoke test stubs Billboard, underground, API Gateway, and Lambda function URL requests, so it does not call the live `/chat` backend, the Recommend Lambda, or any paid API.

## Error reporting (Sentry)

The page can report JavaScript errors to [Sentry](https://sentry.io). Nothing is sent until you add a DSN, and local development never reports.

### Turn it on

1. Create a free Sentry account and a project. Choose the **Browser JavaScript** platform.
2. Copy the project's DSN. It looks like `https://<public key>@o<org>.ingest.sentry.io/<project id>`.
3. Paste it into `SENTRY_DSN` in `js/config.js`. Keep the quotes. An empty string keeps reporting off.
4. Deploy as usual (merge to `main`; CodePipeline publishes the static files). Events show up after a real visitor hits an error on the deployed site.

The browser SDK is pinned to version 11.23.0 in `js/sentry.js` (the CDN URL and its integrity hash). It stays on that version until those two lines change.

Optional settings in the same `CONFIG` object:

| Setting | Default | What it does |
|---|---|---|
| `SENTRY_ENVIRONMENT` | `"production"` | Environment name stored on each event. Letters, numbers, `.`, `_`, and `-` only. |
| `SENTRY_RELEASE` | `""` | Release name, such as a git sha. Empty means the field is omitted. |
| `SENTRY_SAMPLE_RATE` | `1` | Fraction of events to send, from `0` to `1`. |

In the Sentry project, open **Security & Privacy** and turn on **Prevent Storing of IP Addresses**. If the project has an allowed-domains list, add the CloudFront hostname so events are only accepted from that host.

The DSN is a public client key. It is safe to commit (the browser has to be able to read it) and it is not an AWS or Spotify secret. Anyone who can load the site can see it, so keep Sentry's rate limits on. To turn reporting back off, set `SENTRY_DSN` to `""` again.

### What is reported

- Uncaught errors and unhandled promise rejections.
- Failed calls made by `js/api.js`: timeouts, non-2xx responses, and a 200 whose JSON is the wrong shape. Each event is tagged with the feature (`recommend` or `chat`) and, when there is one, the HTTP status (`http_status`).
- Failed Billboard and underground chart loads (the GitHub copy and the file shipped with the site), tagged `billboard` or `underground`, plus `source` of `live` or `snapshot`. A live fetch that fails is reported even when the saved copy still draws the list.

`localhost`, `127.0.0.1`, and `file://` never load the SDK, so `python3 -m http.server` and the browser smoke test do not contact Sentry. If the CDN script fails to load, the page keeps working and simply does not report.

### What is not reported

Chat message text, chat replies, mood and search text, the taste profile, and the anonymous user id are not sent. Request and response bodies are not sent. Query strings are stripped. Cookies, the user record, and console arguments are off. Keystroke breadcrumbs are dropped. The SDK in use is the errors-only browser bundle (no session replay and no tracing), loaded from `https://browser.sentry-cdn.com` only after the DSN and host checks pass.

This repo has no Content Security Policy. If you add one, allow `https://browser.sentry-cdn.com` in `script-src` and `https://*.ingest.sentry.io` plus `https://*.ingest.us.sentry.io` in `connect-src`.

## Folder structure

```
SONICALLY/
├── index.html              # Page markup
├── Architecture.md         # How the site is built
├── project-overview.md     # What it is, how to run it, how to contribute
├── abouttheteam.md         # Collaborators and git history
├── css/
│   ├── base.css            # Design tokens, header/footer, shared classes
│   ├── search.css          # Feature 1
│   ├── results.css         # Feature 2
│   └── chatbot.css         # Chatbot
├── js/
│   ├── config.js           # API URL, mock switch, limits, optional Sentry DSN
│   ├── sentry.js           # Error reporting. Off until SENTRY_DSN is set
│   ├── storage.js          # localStorage: userId + taste profile
│   ├── mock.js             # Fake API responses (same shapes as the real API)
│   ├── api.js              # The only file that calls the API Gateway
│   ├── search.js           # Feature 1
│   ├── results.js          # Feature 2
│   ├── chatbot.js          # Chatbot
│   └── main.js             # Boots every feature
├── lambda/
│   └── recommend/
│       └── lambda_function.py  # Recommend Lambda: knowledge base search → songs
├── docs/
│   └── api-contract.md     # Request/response shapes agreed with the backend team
└── .github/
    ├── CODEOWNERS
    ├── PULL_REQUEST_TEMPLATE.md
    └── ISSUE_TEMPLATE/
```

## Git workflow

- `main` is always deployable. CodePipeline deploys from it, so nobody pushes to it directly.
- Make one branch per task: `feature/<name>`, `fix/<name>`, or `docs/<name>`.
- Open a PR into `main`. It needs one approval from a teammate, and the `reviewed` label, before merging. See [Pull requests](#pull-requests).
- If you change an API shape, update `docs/api-contract.md`, `js/api.js` and `js/mock.js` in the same PR.

```bash
git checkout main && git pull            # Start from the latest main
git checkout -b feature/search-chips    # Your task branch
# ...work...
git add . && git commit -m "Add mood quick-pick chips"
git push -u origin feature/search-chips  # Then open a PR on GitHub
```

## Pull requests

New pull requests get the `needs-review` label automatically. A reviewer adds `reviewed` after reviewing, and that removes `needs-review`. The `review-label-gate` check blocks merge until then.

`.github/workflows/pr-review-labels.yml` updates the labels. `.github/workflows/review-label-gate.yml` is the check. Neither workflow checks out pull request code.

## Security rules

- Never commit AWS keys, the Spotify client secret, or `.env` files. Everything in this repo is public in the browser.
- `SENTRY_DSN` is a public Sentry client key, not an AWS secret. Leave it empty until the steps under "Error reporting" are done.
- The browser never calls Bedrock or Spotify directly. Every call goes through a Lambda, via API Gateway.
- API data is rendered with `textContent`, never `innerHTML`, so a song title can't inject scripts.
