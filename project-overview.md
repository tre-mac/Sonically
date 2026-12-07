# Project overview

Sonically is a small web app for mood-based song recommendations. You describe how you feel, and the page suggests a soundtrack. It also shows current Billboard charts, a short list of rising underground hip-hop, and a chatbot that builds a taste profile on this device. The README calls it an MBSR web app: mood-based song recommendations.

It is for someone who wants songs for a mood, without an account. There is no login. An anonymous id and the taste profile stay in the browser until you hit "Reset my profile".

The app is static HTML, CSS, and JavaScript. How the pieces connect is in [Architecture.md](Architecture.md). The people who have worked on the repo are in [abouttheteam.md](abouttheteam.md).

## Features

**Mood search and recommendations.** The hero form (`#search-section`) takes a mood of up to 200 characters. Quick-pick chips fill the box and search immediately: Gym, Study, Heartbroken, and Good day. Results show up as song cards with title, artist, an optional reason, and a Spotify link. This path is still on mock data. `CONFIG.MOCK.recommend` in `js/config.js` is `true`, so the cards come from `js/mock.js` until `POST /recommend` is turned on. The agreed JSON shape is section 1 of [`docs/api-contract.md`](docs/api-contract.md).

**Billboard charts.** Under the underground list, four tabs switch the top 10: Hot 100, Hip-Hop/Rap, Pop, and Country. Those map to Billboard Hot 100, Hot Rap Songs, Pop Airplay, and Hot Country Songs. Each row links to Spotify.

**Underground picks.** "Underground songs on the rise" is five tracks from Spotify's Fresh Finds Hip-Hop playlist. Those links are exact Spotify track URLs.

**Chatbot.** The corner button opens a panel titled "Timmy's Space". You tell it what you listen to. It calls the live `POST /chat` API, shows the reply, and saves the updated taste profile locally so a later recommendation can send it along. Chat text is limited to 500 characters. The contract is section 2 of [`docs/api-contract.md`](docs/api-contract.md).

The weekly vibe chart used to sit between search and these lists. It has been removed. The page does not call `GET /vibe`.

## Run it locally

From the repo root:

```bash
python3 -m http.server 8000
```

Open `http://localhost:8000`. No install is required to click through the page. Mood search works offline because it is mocked. The chatbot calls the live API, so it needs a network. Billboard and underground try the `billboard-data` branch first and fall back to the JSON committed under `data/`.

`localhost` never sends errors to Sentry, even after a DSN is added.

To run the same checks CI runs:

```bash
npm ci
npm run lint
npx playwright install chromium
npm test
```

`npm test` starts its own Python server on port 4173. The smoke test stubs chart files and API Gateway, so it does not call live `/chat`.

## Contribute

`main` is the default branch and the branch the README says CodePipeline deploys. The repository ruleset `Protect-Main` applies to the default branch. It blocks deleting the branch and force-pushing to it. A change lands through a pull request that has at least one approving review. Code-owner review is not required. The ruleset does not list status checks, so the lint and smoke jobs run on every pull request but are not configured there as required checks. Do not push straight to `main`.

Branch names used in this repo so far look like `feature/<name>`, `fix/<name>`, or `docs/<name>`. One task per branch.

```bash
git checkout main && git pull
git checkout -b feature/search-chips
# ...work...
git add . && git commit -m "Add mood quick-pick chips"
git push -u origin feature/search-chips
```

Open the pull request into `main`. The template in `.github/PULL_REQUEST_TEMPLATE.md` asks what the change does, which feature it touches, and whether an API shape changed. A teammate with write access approves it. [`.github/workflows/ci.yml`](.github/workflows/ci.yml) then lints the site and runs the Playwright smoke test. Fix those before merging even though the ruleset does not mark them required.

If you change an API shape, update `docs/api-contract.md`, `js/api.js`, and `js/mock.js` in the same pull request.

`.github/CODEOWNERS` still lists placeholder handles (`@frontend-lead`, `@search-owner`, `@results-owner`, `@chatbot-owner`, `@backend-lead`). Those are not the current collaborators. Code-owner review is off, so the placeholders do not block a merge. Replace them when the team wants automatic review requests.

Never commit AWS keys, the Spotify client secret, or `.env` files. Everything in this repo is public in the browser. `SENTRY_DSN` is a public Sentry client key. Leave it empty until the README's Sentry steps are done.

## Repo layout

```
SONICALLY/
├── index.html                 # The only page
├── Architecture.md            # How the site is built
├── project-overview.md        # This file
├── abouttheteam.md            # Collaborators and git history
├── README.md
├── css/                       # base, search, results, underground, billboard, chatbot
├── js/                        # CONFIG, Sentry, storage, mock, API, features, main
├── data/                      # Committed chart snapshots (fallback if the live branch fails)
├── docs/api-contract.md       # JSON shapes agreed with the backend
├── scripts/                   # Python jobs that refresh Billboard and underground JSON
├── tests/                     # Playwright smoke test and chart fixtures
├── .github/workflows/ci.yml
├── .github/workflows/billboard-charts.yml
├── package.json               # Dev tooling only. The site has no build step.
└── playwright.config.js
```

`package-lock.json` and the lint configs (`eslint.config.mjs`, `stylelint.config.mjs`, `.htmlvalidate.cjs`) sit next to `package.json`. They are for CI, not for serving the site.
