"""Recommend Lambda: mood text -> Bedrock knowledge base -> song list.

Called by the search bar through the API Gateway route POST /recommend (HTTP API,
payload format 2.0). A Lambda function URL works too. CORS is set on the API (or the
function URL), so this code does not add CORS headers
(a second Access-Control-Allow-Origin header would make browsers reject the reply).

Flow:
  1. Targets: ask the model to turn the request and taste profile into target
     valence and energy values (0.0-1.0, the same scales as the knowledge base)
     plus a few words describing the sound. The target mood is computed as
     valence x energy, the same way the knowledge base's mood column is. If this
     step fails, the search goes on without targets.
  2. Retrieve: search the knowledge base for passages that match the mood.
  3. Rank: read each passage's valence, energy, and mood values and put the
     passages closest to the targets first. Passages without readable values keep
     their search order, after the ones that have them.
  4. Converse: ask the configured model to pick songs from the closest passages and
     answer with JSON. Converse is Bedrock's model-independent chat API, so
     MODEL_ID can be any Bedrock text model or inference profile.
  5. Validate the model's JSON and return the shape in docs/api-contract.md:
     { "moodTag": "chill", "targets": {...}, "songs": [{ "title", "artist", "reason" }] }

Environment variables:
  KNOWLEDGE_BASE_ID  required  The knowledge base ID (10 characters, from the Bedrock console)
  MODEL_ID           required  Model ID, inference profile ID, or ARN used to pick songs
  NUM_RESULTS        optional  Passages to retrieve (default 20, 1-25). Works for managed and vector knowledge bases
  PROMPT_PASSAGES    optional  Closest passages shown to the model (default 12, 1-25)
  MAX_SONGS          optional  Songs to return (default 6, 1-12)
  MAX_TOKENS         optional  Output token limit for the model (default 800)
  TEMPERATURE        optional  0-1 (default 0.5)
  PROFILE_TABLE      optional  DynamoDB table of saved taste profiles. Unset = use only the request's profile
  PROFILE_KEY        optional  Partition key name of that table (default "userId")

Taste profile: the profile sent in the request (from the browser) is merged with the
user's saved profile in DynamoDB, looked up by the request's userId. Request values come
first; DynamoDB adds what the request does not have. If the lookup fails, the request's
profile is used alone. The Lambda role needs dynamodb:GetItem on the table.
The item may hold the fields at the top level or inside a "profile" map:
  { "userId": "...", "genres": [...], "artists": [...], "energy": "...", "avoid": [...], "contexts": [...] }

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
PROFILE_LIST_FIELDS = ("genres", "artists", "avoid", "contexts")

# Audio features stored for each song in the knowledge base, all from 0.0 to 1.0.
# The descriptions are given to the model when it estimates targets and picks songs.
FEATURES = ("valence", "energy", "mood")
FEATURE_DESCRIPTIONS = """- valence: the musical positiveness of a track. High valence sounds positive (happy, cheerful, euphoric); low valence sounds negative (sad, depressed, angry).
- energy: perceived intensity and activity. Energetic tracks feel fast, loud, and noisy (death metal is high); calm, quiet tracks are low (a Bach prelude).
- mood: valence multiplied by energy."""
ESTIMATED_FEATURES = ("valence", "energy")  # The model estimates these; mood is computed from them
TARGET_MAX_TOKENS = 200         # The targets reply is one small JSON object
# A feature name, then within a few characters (quotes, ":", "=", ",", "(") a number from 0 to 1.
_FEATURE_PATTERNS = {
    name: re.compile(r"\b" + name + r"\b[\"'\s:=,(|]{0,6}(1(?:\.0+)?|0?\.\d+|0)(?![\d.])", re.IGNORECASE)
    for name in FEATURES
}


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
NUM_RESULTS = _env_int("NUM_RESULTS", 20, 1, 25)
PROMPT_PASSAGES = _env_int("PROMPT_PASSAGES", 12, 1, 25)
MAX_SONGS = _env_int("MAX_SONGS", 6, 1, 12)
MAX_TOKENS = _env_int("MAX_TOKENS", 800, 100, 4000)
TEMPERATURE = _env_float("TEMPERATURE", 0.5, 0.0, 1.0)
PROFILE_TABLE = os.environ.get("PROFILE_TABLE", "").strip()
PROFILE_KEY = os.environ.get("PROFILE_KEY", "").strip() or "userId"
MAX_USER_ID_CHARS = 100

# Clients are created once per container and reused across invocations.
# Timeouts stay under the browser's 29 s limit (RECOMMEND_TIMEOUT_MS in js/config.js).
_boto_config = Config(connect_timeout=5, read_timeout=20, retries={"max_attempts": 2, "mode": "standard"})
_agent_runtime = boto3.client("bedrock-agent-runtime", config=_boto_config)
_runtime = boto3.client("bedrock-runtime", config=_boto_config)
# The profile lookup is a supplement, so it gets short timeouts and one retry: a slow
# table should not hold up the search.
_dynamo_config = Config(connect_timeout=2, read_timeout=3, retries={"max_attempts": 1, "mode": "standard"})
_profile_table = boto3.resource("dynamodb", config=_dynamo_config).Table(PROFILE_TABLE) if PROFILE_TABLE else None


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
    for key in PROFILE_LIST_FIELDS:
        items = profile.get(key)
        if isinstance(items, (set, frozenset)):       # DynamoDB string sets come back as Python sets
            items = sorted(items)
        if isinstance(items, list):
            values = [_clean_text(item, 60) for item in items[:PROFILE_LIST_LIMIT]]
            values = [v for v in values if v]
            if values:
                cleaned[key] = values
    energy = _clean_text(profile.get("energy"), 30)
    if energy:
        cleaned["energy"] = energy
    return cleaned


def _merge_profiles(primary, extra):
    """Combines two cleaned profiles. primary's values come first; extra fills in the rest."""
    merged = {}
    for key in PROFILE_LIST_FIELDS:
        values, seen = [], set()
        for value in primary.get(key, []) + extra.get(key, []):
            if value.lower() not in seen:
                seen.add(value.lower())
                values.append(value)
        if values:
            merged[key] = values[:PROFILE_LIST_LIMIT]
    energy = primary.get("energy") or extra.get("energy")
    if energy:
        merged["energy"] = energy
    return merged


def _load_saved_profile(user_id):
    """Reads the user's saved profile from DynamoDB. Returns {} if there is none or the read fails."""
    if _profile_table is None or not user_id:
        return {}
    try:
        item = _profile_table.get_item(Key={PROFILE_KEY: user_id}).get("Item") or {}
    except (BotoCoreError, ClientError) as err:
        code = err.response.get("Error", {}).get("Code") if isinstance(err, ClientError) else type(err).__name__
        logger.warning("taste profile lookup failed, using the request's profile only: %s", code)
        return {}
    nested = item.get("profile")
    return _clean_profile(nested if isinstance(nested, dict) else item)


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


def _passage_text(content):
    """Text of one retrieval result. A CSV row can come back as columns instead of text."""
    text = (content.get("text") or "").strip()
    if text:
        return text
    cells = []
    for cell in content.get("row") or []:
        if isinstance(cell, dict) and cell.get("columnName") is not None:
            cells.append(f"{cell.get('columnName')}: {cell.get('columnValue', '')}")
    return "; ".join(cells)


def _retrieve(mood, profile, search_text=""):
    """Searches the knowledge base. Returns a list of passage strings."""
    global _search_mode
    query = mood
    if search_text:
        query += ". Sound: " + search_text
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
        text = _passage_text(result.get("content") or {})
        if text:
            passages.append(text[:MAX_PASSAGE_CHARS])
    return passages


# ----- Target values -----

def _clamp_unit(value):
    """A number from 0 to 1, or None."""
    if isinstance(value, bool):
        return None
    try:
        number = float(value)
    except (TypeError, ValueError):
        return None
    if number != number:                             # NaN
        return None
    return round(max(0.0, min(1.0, number)), 3)


def _target_prompt(mood, profile):
    return f"""You translate a listener's music request into target audio-feature values for a song search.
Each song in the catalog has these values, all from 0.0 to 1.0:
{FEATURE_DESCRIPTIONS}

<listener_request>
{mood}
</listener_request>

<taste_profile>
{_profile_text(profile)}
</taste_profile>

Estimate the values a song should have to fit this request. The request matters most. Use the taste profile
(for example a preferred energy) to adjust the values where the request does not say.
Also write a few words describing the sound to search for, such as "mellow acoustic, slow, melancholic".

Answer with only a JSON object, no other text, in exactly this form:
{{"valence": <0.0-1.0>, "energy": <0.0-1.0>, "searchText": "<a few words>"}}"""


def _estimate_targets(mood, profile):
    """Asks the model for target values. Returns ({feature: value}, search_text); ({}, "") on failure."""
    try:
        reply = _converse(_target_prompt(mood, profile), max_tokens=TARGET_MAX_TOKENS, temperature=0.0)
    except ClientError as err:
        code = err.response.get("Error", {}).get("Code", "ClientError")
        if code in ("ThrottlingException", "ServiceQuotaExceededException", "TooManyRequestsException"):
            raise                                    # The song-picking call would be throttled too
        logger.warning("target estimate failed, searching without targets: %s", code)
        return {}, ""
    except BotoCoreError as err:
        logger.warning("target estimate failed, searching without targets: %s", type(err).__name__)
        return {}, ""
    data = _parse_json(reply)
    if not isinstance(data, dict):
        logger.warning("target estimate was not the expected JSON (%d characters)", len(reply))
        return {}, ""
    targets = {}
    for name in ESTIMATED_FEATURES:
        value = _clamp_unit(data.get(name))
        if value is not None:
            targets[name] = value
    return _with_mood(targets), _clean_text(data.get("searchText"), 120)


def _with_mood(values):
    """Adds mood = valence x energy when both are known and mood is not already given."""
    if "mood" not in values and "valence" in values and "energy" in values:
        values["mood"] = round(values["valence"] * values["energy"], 3)
    return values


def _passage_features(text):
    """The valence, energy, and mood values written in a passage, as far as they can be read."""
    features = {}
    for name, pattern in _FEATURE_PATTERNS.items():
        match = pattern.search(text)
        if match:
            features[name] = float(match.group(1))
    return _with_mood(features)


def _rank_passages(passages, targets):
    """Closest passages to the targets first. Passages without comparable values keep their order, last."""
    if not targets:
        return passages[:PROMPT_PASSAGES]
    scored, unscored = [], []
    for index, text in enumerate(passages):
        values = _passage_features(text)
        shared = [name for name in targets if name in values]
        if shared:
            distance = (sum((values[n] - targets[n]) ** 2 for n in shared) / len(shared)) ** 0.5
            scored.append((distance, index, text))
        else:
            unscored.append(text)
    scored.sort()
    logger.info("%d of %d passages had readable feature values", len(scored), len(passages))
    return ([text for _, _, text in scored] + unscored)[:PROMPT_PASSAGES]


# ----- Song-picking prompt -----

def _profile_text(profile):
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
    return "\n".join(profile_lines) or "No saved preferences."


def _build_prompt(mood, profile, passages, targets):
    numbered = "\n\n".join(f"[{i}] {text}" for i, text in enumerate(passages, start=1))
    if targets:
        target_lines = "\n".join(f"{name}: {targets[name]:.2f}" for name in FEATURES if name in targets)
        target_block = f"""
<target_values>
{target_lines}
</target_values>

Each song's valence, energy, and mood values (0.0-1.0) are in its passage:
{FEATURE_DESCRIPTIONS}
The target values are the best estimate of what fits this listener. Prefer songs whose values are closest
to the targets, ideally within about 0.15 of each. A song further away needs a strong reason, such as an
artist or genre the profile says they like.
"""
    else:
        target_block = ""

    return f"""You recommend songs for a listener's mood. Use only the songs in the passages below.

<passages>
{numbered}
</passages>

<listener_mood>
{mood}
</listener_mood>

<taste_profile>
{_profile_text(profile)}
</taste_profile>
{target_block}
Pick up to {MAX_SONGS} songs from the passages that best fit the mood and the taste profile.
Never include a song or artist the profile says to avoid. Do not make up songs that are not in the passages.
If no passage fits, return an empty "songs" list.

Answer with only a JSON object, no other text, in exactly this form:
{{"moodTag": "<one of: {', '.join(sorted(MOOD_TAGS))}>", "songs": [{{"title": "<song title>", "artist": "<artist name>", "reason": "<one short sentence on why it fits>"}}]}}"""


def _converse(prompt, max_tokens=None, temperature=None):
    """Calls the configured model through the Converse API. Returns its text."""
    # The instructions go in the user turn rather than a system prompt, because some
    # Bedrock models do not accept system prompts through Converse.
    response = _runtime.converse(
        modelId=MODEL_ID,
        messages=[{"role": "user", "content": [{"text": prompt}]}],
        inferenceConfig={
            "maxTokens": MAX_TOKENS if max_tokens is None else max_tokens,
            "temperature": TEMPERATURE if temperature is None else temperature,
        },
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
        user_id = _clean_text(body.get("userId"), MAX_USER_ID_CHARS)
        profile = _merge_profiles(_clean_profile(body.get("profile")), _load_saved_profile(user_id))

        targets, search_text = _estimate_targets(mood, profile)
        passages = _retrieve(mood, profile, search_text)
        # Logs sizes only: the mood and profile are the user's words and are not written to CloudWatch.
        logger.info("retrieved %d passages for a %d-character mood", len(passages), len(mood))
        if not passages:
            return _response(200, {"songs": []})
        passages = _rank_passages(passages, targets)

        reply = _converse(_build_prompt(mood, profile, passages, targets))
        parsed = _parse_json(reply)
        songs = _clean_songs(parsed)
        if songs is None:
            logger.warning("model reply was not the expected JSON (%d characters)", len(reply))
            return _response(502, {"error": "Couldn't read the recommendations. Try again."})

        payload = {"songs": songs}
        mood_tag = _clean_text(parsed.get("moodTag"), 20).lower() if isinstance(parsed, dict) else ""
        if mood_tag in MOOD_TAGS:
            payload["moodTag"] = mood_tag
        if targets:
            payload["targets"] = targets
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
