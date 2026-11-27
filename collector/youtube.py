"""Minimal YouTube Data API v3 client (stdlib only) that counts quota units.

Costs (https://developers.google.com/youtube/v3/determine_quota_cost):
playlistItems.list = 1, videos.list = 1, search.list = 100.
"""
import http.client
import json
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://www.googleapis.com/youtube/v3/"
QUOTA_REASONS = {"quotaExceeded", "dailyLimitExceeded", "rateLimitExceeded"}


class QuotaExceeded(Exception):
    """Our own budget for this run is used up, or Google says the daily quota is gone."""


class NetworkError(Exception):
    """The network kept failing (timeouts, resets) after several retries."""


TRANSIENT = (urllib.error.URLError, TimeoutError, ConnectionError, http.client.HTTPException)


class ApiError(Exception):
    def __init__(self, status, reason):
        super().__init__(f"HTTP {status}: {reason}")
        self.status = status
        self.reason = reason


class YouTube:
    def __init__(self, api_key, budget):
        self.api_key = api_key
        self.budget = budget
        self.used = 0

    def can_afford(self, cost):
        return self.used + cost <= self.budget

    def _call(self, endpoint, cost, params):
        if not self.can_afford(cost):
            raise QuotaExceeded(f"run budget of {self.budget} units reached")
        self.used += cost  # failed requests are billed too
        return self._request(endpoint, params)

    def _request(self, endpoint, params):
        query = urllib.parse.urlencode({**params, "key": self.api_key})
        url = API + endpoint + "?" + query
        for attempt in range(4):
            try:
                with urllib.request.urlopen(url, timeout=30) as resp:
                    return json.load(resp)
            except urllib.error.HTTPError as e:
                try:
                    body = json.loads(e.read() or b"{}")
                except ValueError:
                    body = {}
                errors = body.get("error", {}).get("errors") or [{}]
                reason = errors[0].get("reason", "")
                if reason in QUOTA_REASONS:
                    raise QuotaExceeded(reason) from None
                if e.code >= 500 and attempt < 3:
                    time.sleep(2 ** attempt)
                    continue
                raise ApiError(e.code, reason) from None
            except TRANSIENT as e:  # HTTPError is handled above; this is timeouts/resets/DNS
                if attempt < 3:
                    time.sleep(2 ** attempt)
                    continue
                raise NetworkError(f"{type(e).__name__}: {e}") from None

    def playlist_page(self, playlist_id, page_token=None):
        """One page (≤50) of a playlist, newest first for uploads playlists.

        Returns ([(video_id, video_published_at_or_None), ...], next_page_token_or_None).
        """
        params = {"part": "contentDetails", "playlistId": playlist_id, "maxResults": 50}
        if page_token:
            params["pageToken"] = page_token
        data = self._call("playlistItems", 1, params)
        items = [
            (it["contentDetails"]["videoId"], it["contentDetails"].get("videoPublishedAt"))
            for it in data.get("items", [])
        ]
        return items, data.get("nextPageToken")

    def videos(self, ids):
        """Full video resources for up to 50 IDs. Deleted/private IDs are simply missing."""
        if not ids:
            return []
        assert len(ids) <= 50
        data = self._call("videos", 1, {"part": "snippet,contentDetails,status", "id": ",".join(ids), "maxResults": 50})
        return data.get("items", [])

    def search_channels(self, query, max_results=50):
        data = self._call("search", 100, {
            "part": "snippet", "q": query, "type": "channel",
            "maxResults": max_results, "relevanceLanguage": "ar",
        })
        return [
            {
                "channel_id": it["snippet"]["channelId"],
                "title": it["snippet"].get("title", ""),
                "description": it["snippet"].get("description", ""),
            }
            for it in data.get("items", [])
        ]
