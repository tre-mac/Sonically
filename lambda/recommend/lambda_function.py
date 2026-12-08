"""Recommend Lambda: mood text -> Bedrock knowledge base -> song list.

Called by the search bar through the API Gateway route POST /recommend (HTTP API,
payload format 2.0). A Lambda function URL works too. CORS is set on the API (or the
function URL), so this code does not add CORS headers
(a second Access-Control-Allow-Origin header would make browsers reject the reply).

Flow:
  1. Retrieve: search the knowledge base for passages that match the mood.
  2. Converse: ask the configured model to pick songs from those passages and
     answer with JSON. Converse is Bedrock's model-independent chat API, so
     MODEL_ID can be any Bedrock text model or inference profile.
  3. Validate the model's JSON and return the shape in docs/api-contract.md:
     { "moodTag": "chill", "songs": [{ "title", "artist", "reason" }] }

Environment variables:
  KNOWLEDGE_BASE_ID  required  The knowledge base ID (10 characters, from the Bedrock console)
  MODEL_ID           required  Model ID, inference profile ID, or ARN used to pick songs
  NUM_RESULTS        optional  Passages to retrieve (default 8, 1-25). Works for managed and vector knowledge bases
  MAX_SONGS          optional  Songs to return (default 6, 1-12)
  MAX_TOKENS         optional  Output token limit for the model (default 800)
  TEMPERATURE        optional  0-1 (default 0.5)

Runtime: Python 3.12 or later. Uses only the standard library and the boto3 that
the Lambda runtime provides, so the deployment package is this one file.
"""

import base64
import json
import logging
import os
import re

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError, ParamValidationError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

MOOD_TAGS = {"happy", "chill", "focused", "hyped", "sad", "stressed", "heartbroken", "angry"}
MAX_MOOD_CHARS = 200            # Same limit as the search box (index.html) and docs/api-contract.md
MAX_PASSAGE_CHARS = 1500        # Per retrieved passage, to keep the prompt small
PROFILE_LIST_LIMIT = 10         # Items kept from each taste-profile list


def _env_int(name, default, low, high):
    try:
        value = int(os.environ.get(name, default))
    except ValueError:
        value = default
    return max(low, min(high, value))


def _env_float(name, default, low, high):
    try:
        value = float(os.environ.get(name, default))
    except ValueError:
        value = default
    return max(low, min(high, value))


KNOWLEDGE_BASE_ID = os.environ.get("KNOWLEDGE_BASE_ID", "").strip()
MODEL_ID = os.environ.get("MODEL_ID", "").strip()
NUM_RESULTS = _env_int("NUM_RESULTS", 8, 1, 25)
MAX_SONGS = _env_int("MAX_SONGS", 6, 1, 12)
MAX_TOKENS = _env_int("MAX_TOKENS", 800, 100, 4000)
TEMPERATURE = _env_float("TEMPERATURE", 0.5, 0.0, 1.0)

# Clients are created once per container and reused across invocations.
# Timeouts stay under the browser's 29 s limit (RECOMMEND_TIMEOUT_MS in js/config.js).
_boto_config = Config(connect_timeout=5, read_timeout=20, retries={"max_attempts": 2, "mode": "standard"})
_agent_runtime = boto3.client("bedrock-agent-runtime", config=_boto_config)
_runtime = boto3.client("bedrock-runtime", config=_boto_config)


class RequestError(Exception):
    """An error whose message is safe to show in the browser."""

    def __init__(self, status, message):
        super().__init__(message)
        self.status = status
        self.message = message


def _response(status, payload):
    return {
        "statusCode": status,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(payload),
    }


# ----- Request parsing -----

def _read_body(event):
    body = event.get("body") or ""
    if event.get("isBase64Encoded"):
        body = base64.b64decode(body).decode("utf-8", errors="replace")
    try:
        data = json.loads(body) if body else {}
    except json.JSONDecodeError:
        raise RequestError(400, "Request body must be JSON.")
    if not isinstance(data, dict):
        raise RequestError(400, "Request body must be a JSON object.")
    return data


def _clean_text(value, limit):
    if not isinstance(value, str):
        return ""
    return " ".join(value.split())[:limit]


def _clean_profile(profile):
    """Keeps only the known taste-profile fields, as short plain strings."""
    if not isinstance(profile, dict):
        return {}
    cleaned = {}
    for key in ("genres", "artists", "avoid", "contexts"):
        items = profile.get(key)
        if isinstance(items, list):
            values = [_clean_text(item, 60) for item in items[:PROFILE_LIST_LIMIT]]
            values = [v for v in values if v]
            if values:
                cleaned[key] = values
    energy = _clean_text(profile.get("energy"), 30)
    if energy:
        cleaned["energy"] = energy
    return cleaned


# ----- Bedrock calls -----

# Managed knowledge bases take managedSearchConfiguration and reject vectorSearchConfiguration;
# vector knowledge bases take vectorSearchConfiguration. "default" sends no retrievalConfiguration
# at all (Bedrock picks the result count), for a boto3 in the Lambda runtime too old to know the
# managed field. The first form that works is remembered for the life of the container.
_SEARCH_MODES = ("managed", "vector", "default")
_search_mode = None


def _retrieve_once(mode, query):
    kwargs = {"knowledgeBaseId": KNOWLEDGE_BASE_ID, "retrievalQuery": {"text": query}}
    if mode == "managed":
        kwargs["retrievalConfiguration"] = {"managedSearchConfiguration": {"numberOfResults": NUM_RESULTS}}
    elif mode == "vector":
        kwargs["retrievalConfiguration"] = {"vectorSearchConfiguration": {"numberOfResults": NUM_RESULTS}}
    return _agent_runtime.retrieve(**kwargs)


def _retrieve(mood, profile):
    """Searches the knowledge base. Returns a list of passage strings."""
    global _search_mode
    query = mood
    if profile.get("genres"):
        query += ". Genres they like: " + ", ".join(profile["genres"])
    query = query[:1000]

    response, last_error = None, None
    for mode in ([_search_mode] if _search_mode else _SEARCH_MODES):
        try:
            response = _retrieve_once(mode, query)
        except ParamValidationError as err:          # This boto3 does not know the field: try the next form
            last_error = err
            continue
        except ClientError as err:
            error = err.response.get("Error", {})
            if error.get("Code") == "ValidationException" and "SearchConfiguration" in error.get("Message", ""):
                last_error = err                     # Wrong configuration type for this knowledge base
                continue
            raise
        if _search_mode != mode:
            logger.info("knowledge base search uses the %s configuration", mode)
            _search_mode = mode
        break
    if response is None:
        raise last_error

    passages = []
    for result in response.get("retrievalResults", []):
        text = ((result.get("content") or {}).get("text") or "").strip()
        if text:
            passages.append(text[:MAX_PASSAGE_CHARS])
    return passages


def _build_prompt(mood, profile, passages):
    numbered = "\n\n".join(f"[{i}] {text}" for i, text in enumerate(passages, start=1))
    profile_lines = []
    if profile.get("genres"):
        profile_lines.append("Genres they like: " + ", ".join(profile["genres"]))
    if profile.get("artists"):
        profile_lines.append("Artists they like: " + ", ".join(profile["artists"]))
    if profile.get("energy"):
        profile_lines.append("Preferred energy: " + profile["energy"])
    if profile.get("contexts"):
        profile_lines.append("They listen while: " + ", ".join(profile["contexts"]))
    if profile.get("avoid"):
        profile_lines.append("Avoid: " + ", ".join(profile["avoid"]))
    profile_text = "\n".join(profile_lines) or "No saved preferences."

    return f"""You recommend songs for a listener's mood. Use only the songs in the passages below.

<passages>
{numbered}
</passages>

<listener_mood>
{mood}
</listener_mood>

<taste_profile>
{profile_text}
</taste_profile>

Pick up to {MAX_SONGS} songs from the passages that best fit the mood and the taste profile.
Never include a song or artist the profile says to avoid. Do not make up songs that are not in the passages.
If no passage fits, return an empty "songs" list.

Answer with only a JSON object, no other text, in exactly this form:
{{"moodTag": "<one of: {', '.join(sorted(MOOD_TAGS))}>", "songs": [{{"title": "<song title>", "artist": "<artist name>", "reason": "<one short sentence on why it fits>"}}]}}"""


def _converse(prompt):
    """Calls the configured model through the Converse API. Returns its text."""
    # The instructions go in the user turn rather than a system prompt, because some
    # Bedrock models do not accept system prompts through Converse.
    response = _runtime.converse(
        modelId=MODEL_ID,
        messages=[{"role": "user", "content": [{"text": prompt}]}],
        inferenceConfig={"maxTokens": MAX_TOKENS, "temperature": TEMPERATURE},
    )
    content = (((response.get("output") or {}).get("message") or {}).get("content")) or []
    return "".join(block.get("text", "") for block in content if isinstance(block, dict)).strip()


# ----- Model output parsing -----

def _parse_json(text):
    """Finds the JSON object in the model's reply, with or without ``` fences or extra prose."""
    cleaned = re.sub(r"```[a-zA-Z]*", "", text).strip()
    try:
        return json.loads(cleaned)
    except json.JSONDecodeError:
        pass
    start, end = cleaned.find("{"), cleaned.rfind("}")
    if start != -1 and end > start:
        try:
            return json.loads(cleaned[start:end + 1])
        except json.JSONDecodeError:
            pass
    return None


def _clean_songs(data):
    songs_in = data.get("songs") if isinstance(data, dict) else data
    if not isinstance(songs_in, list):
        return None
    songs, seen = [], set()
    for item in songs_in:
        if not isinstance(item, dict):
            continue
        title = _clean_text(item.get("title"), 150)
        artist = _clean_text(item.get("artist"), 150)
        if not title or not artist:
            continue
        key = (title.lower(), artist.lower())
        if key in seen:
            continue
        seen.add(key)
        song = {"title": title, "artist": artist}
        reason = _clean_text(item.get("reason"), 200)
        if reason:
            song["reason"] = reason
        songs.append(song)
        if len(songs) >= MAX_SONGS:
            break
    return songs


# ----- Handler -----

def lambda_handler(event, context):
    method = (((event.get("requestContext") or {}).get("http") or {}).get("method") or "POST").upper()
    if method == "OPTIONS":
        return {"statusCode": 204, "body": ""}       # API Gateway CORS normally answers preflights itself
    if method != "POST":
        return _response(405, {"error": "Use POST."})

    if not KNOWLEDGE_BASE_ID or not MODEL_ID:
        logger.error("KNOWLEDGE_BASE_ID and MODEL_ID environment variables must both be set")
        return _response(500, {"error": "The recommender is not configured yet."})

    try:
        body = _read_body(event)
        mood = _clean_text(body.get("mood"), MAX_MOOD_CHARS + 1)
        if not mood:
            raise RequestError(400, "Describe a mood to search for.")
        if len(mood) > MAX_MOOD_CHARS:
            raise RequestError(400, f"Keep the mood under {MAX_MOOD_CHARS} characters.")
        profile = _clean_profile(body.get("profile"))

        passages = _retrieve(mood, profile)
        # Logs sizes only: the mood and profile are the user's words and are not written to CloudWatch.
        logger.info("retrieved %d passages for a %d-character mood", len(passages), len(mood))
        if not passages:
            return _response(200, {"songs": []})

        reply = _converse(_build_prompt(mood, profile, passages))
        parsed = _parse_json(reply)
        songs = _clean_songs(parsed)
        if songs is None:
            logger.warning("model reply was not the expected JSON (%d characters)", len(reply))
            return _response(502, {"error": "Couldn't read the recommendations. Try again."})

        payload = {"songs": songs}
        mood_tag = _clean_text(parsed.get("moodTag"), 20).lower() if isinstance(parsed, dict) else ""
        if mood_tag in MOOD_TAGS:
            payload["moodTag"] = mood_tag
        return _response(200, payload)

    except RequestError as err:
        return _response(err.status, {"error": err.message})
    except ClientError as err:
        code = err.response.get("Error", {}).get("Code", "ClientError")
        logger.error("Bedrock call failed: %s: %s", code, err.response.get("Error", {}).get("Message", ""))
        if code in ("ThrottlingException", "ServiceQuotaExceededException", "TooManyRequestsException"):
            return _response(429, {"error": "Too many searches right now. Try again in a moment."})
        return _response(502, {"error": "The recommender had a problem. Try again."})
    except BotoCoreError as err:
        logger.error("Bedrock connection failed: %s", type(err).__name__)
        return _response(504, {"error": "The recommender took too long. Try again."})
