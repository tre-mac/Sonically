# MBSR API Contract

This is the agreement between the frontend repo and the AWS backend team. If a shape changes, update this file **in the same PR** as `js/api.js` and `js/mock.js`.

Base URL: the API Gateway invoke URL (`API_BASE_URL` in `js/config.js`). `POST /recommend` is a route on that API with a Lambda proxy integration (payload format 2.0) to the Recommend Lambda. If `RECOMMEND_URL` is set, the search bar calls that full URL instead (for example a Lambda function URL, whose own CORS settings must then allow `POST`, the `content-type` header, and the origins listed below).
All requests and responses are JSON. Errors return `{ "error": "message" }` with a 4xx/5xx status.
`js/config.js` picks the API by hostname: `sonically.dev` uses the staging API, and every other address uses the live one.
The official live site is `https://www.sonically.net`; `https://sonically.net` redirects to it.
CORS on the live API must allow `https://www.sonically.net`, `https://sonically.net`, the CloudFront domain, and `http://localhost:8000` during development. CORS on the staging API must allow `https://sonically.dev`.

---

## 1. `POST /recommend`: Mood search → songs (Recommend Lambda)

**Request**
```json
{
  "userId": "uuid-from-localStorage",
  "mood": "late night drive after a long week",
  "profile": { "genres": ["R&B"], "artists": [], "energy": "low-mid", "avoid": ["country"], "contexts": ["driving"] }
}
```
- `mood`: required, 1–200 characters
- `profile`: optional. If it's present, it gets added to the Bedrock prompt.
- `userId`: optional. When the Lambda has `PROFILES_TABLE` set, it looks up the saved profile for this ID in DynamoDB and merges it with `profile` (request values first, saved values fill in the rest).

**Response 200**
```json
{
  "moodTag": "chill",
  "songs": [
    {
      "title": "Song name",
      "artist": "Artist name",
      "albumArt": "https://i.scdn.co/image/...",
      "spotifyUrl": "https://open.spotify.com/track/...",
      "reason": "Short line on why it fits"
    }
  ]
}
```
- `moodTag`: normalized label (happy, chill, focused, hyped, sad, stressed, heartbroken, angry). The backend also writes `{userId, timestamp, moodTag}` to the mood-history table for `/vibe`.
- `targets`: optional, e.g. `{ "valence": 0.25, "energy": 0.3, "mood": 0.075 }`. The values (0.0–1.0) the Lambda estimated from the mood and taste profile and used to rank songs. `mood` is `valence × energy`. The page does not show them.
- `reason`, `albumArt`, `spotifyUrl`: optional. Without a Spotify `spotifyUrl` the card links to a Spotify search for the title and artist.

**Other accepted responses**

The Recommend Lambda queries the Bedrock knowledge base. The shape above is preferred, but `js/api.js` also accepts what Bedrock generated, whichever model the knowledge base uses:

- The text from `RetrieveAndGenerate` (`{ "output": { "text": "..." } }`), from the Converse API (`{ "output": { "message": { "content": [{ "text": "..." }] } } }`), or a raw `InvokeModel` body (`choices`, `results`, `outputs`, `generations`, `content`).
- Or the Lambda's own `{ "answer": "..." }` / `{ "text": "..." }`.
- The text can hold JSON (an array of songs, or `{ "songs": [...] }`, in or out of ``` fences), or a list with one song per line: `1. "Title" by Artist - why it fits` or `- Title - Artist`.
- Song fields may be named `title`/`song`/`name`/`track` and `artist`/`artists`/`by`.
- A non-proxy integration's `{ "statusCode": 200, "body": "<json string>" }` is unwrapped. A `statusCode` of 400 or more inside it counts as an error.

If no song list can be read, the page shows "No songs found". The text is not shown on the page.

API Gateway HTTP APIs stop waiting for a Lambda after at most 30 seconds. The browser stops waiting after `RECOMMEND_TIMEOUT_MS` in `js/config.js` (29 seconds).

---

## 2. `POST /chat`: Chatbot turn (Chat Lambda)

**Request**
```json
{
  "userId": "uuid",
  "message": "I mostly listen to R&B when I study",
  "history": [ { "role": "user", "text": "..." }, { "role": "assistant", "text": "..." } ],
  "profile": { "genres": [], "artists": [], "energy": "", "avoid": [], "contexts": [] }
}
```
- `message`: required, 1–500 characters
- `history`: the last 6 messages at most (trimmed by the frontend)

**Response 200**
```json
{
  "reply": "Nice! Any artists you keep on repeat?",
  "profile": { "genres": ["R&B"], "artists": [], "energy": "", "avoid": [], "contexts": ["studying"] }
}
```
- `profile`: the full updated profile. The frontend saves it to localStorage and sends it with the next `/recommend` call.

---

## 3. `GET /vibe?userId=<uuid>`: Weekly vibe (Vibe Lambda)

**Response 200**
```json
{
  "days": [ { "date": "Mon", "count": 2, "topMood": "focused" } ],
  "topMoods": ["happy", "stressed", "chill"],
  "summary": "Mostly upbeat this week, with a stressful midweek stretch."
}
```
- `days`: always 7 entries, oldest first. Days with no searches have `count: 0` and `topMood: null`.
- `summary`: optional, one sentence
