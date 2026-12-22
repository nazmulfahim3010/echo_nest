#!/usr/bin/env python3
"""Fetch permitted YouTube video metadata as JSON references for Echo Nest.

Uses YouTube's official oEmbed endpoint (no audio extraction or platform bypass).
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

YOUTUBE_ID_PATTERN = re.compile(
    r"^(?:https?://)?(?:www\.|m\.)?"
    r"(?:youtube\.com/(?:watch\?(?:.*&)?v=|shorts/|embed/)|youtu\.be/)"
    r"([A-Za-z0-9_-]{11})(?:[&#?/].*)?$"
)


def extract_video_id(url: str) -> str | None:
    """Return the 11-character YouTube video ID if [url] is a valid YouTube URL."""
    match = YOUTUBE_ID_PATTERN.match(url.strip())
    return match.group(1) if match else None


def canonical_watch_url(video_id: str) -> str:
    return f"https://www.youtube.com/watch?v={video_id}"


def fetch_oembed_metadata(url: str, timeout_sec: float = 15.0) -> dict[str, Any]:
    """Fetch official oEmbed metadata for a validated YouTube URL."""
    video_id = extract_video_id(url)
    if not video_id:
        raise ValueError(f"Invalid YouTube URL: {url}")

    watch_url = canonical_watch_url(video_id)
    endpoint = (
        "https://www.youtube.com/oembed?"
        + urllib.parse.urlencode({"url": watch_url, "format": "json"})
    )

    req = urllib.request.Request(
        endpoint,
        headers={"User-Agent": "EchoNestMetadataReference/1.0"},
    )
    with urllib.request.urlopen(req, timeout=timeout_sec) as resp:
        payload = json.loads(resp.read().decode("utf-8"))

    return {
        "video_id": video_id,
        "source_url": watch_url,
        "title": payload.get("title", ""),
        "artist_or_channel": payload.get("author_name", ""),
        "channel_url": payload.get("author_url", ""),
        "thumbnail_url": payload.get("thumbnail_url", ""),
        "provider": payload.get("provider_name", "YouTube"),
        "metadata_source": "youtube_oembed",
        "fetched_at": datetime.now(timezone.utc).isoformat(),
    }


def download_thumbnail(thumbnail_url: str, dest_dir: Path, video_id: str) -> Path | None:
    """Optionally download the video's public thumbnail image."""
    if not thumbnail_url:
        return None
    dest_dir.mkdir(parents=True, exist_ok=True)
    out_path = dest_dir / f"{video_id}.jpg"
    req = urllib.request.Request(
        thumbnail_url,
        headers={"User-Agent": "EchoNestMetadataReference/1.0"},
    )
    with urllib.request.urlopen(req, timeout=15.0) as resp:
        out_path.write_bytes(resp.read())
    return out_path


def load_urls(args: argparse.Namespace) -> list[str]:
    urls: list[str] = list(args.urls)
    if args.file:
        file_path = Path(args.file)
        if not file_path.exists():
            raise FileNotFoundError(f"URL list file not found: {file_path}")
        for line in file_path.read_text(encoding="utf-8").splitlines():
            stripped = line.strip()
            if stripped and not stripped.startswith("#"):
                urls.append(stripped)
    return urls


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Fetch YouTube metadata references (no audio download) for Echo Nest."
    )
    parser.add_argument("urls", nargs="*", help="One or more YouTube URLs.")
    parser.add_argument(
        "-f",
        "--file",
        help="Path to a text file containing one YouTube URL per line.",
    )
    parser.add_argument(
        "-o",
        "--out",
        default=str(Path(__file__).resolve().parent / "output" / "youtube_references.json"),
        help="Output JSON file path (default: download_scripts/output/youtube_references.json).",
    )
    parser.add_argument(
        "--save-thumbnail",
        action="store_true",
        help="Also download each video's thumbnail JPG next to the output JSON.",
    )
    args = parser.parse_args(argv)

    urls = load_urls(args)
    if not urls:
        parser.print_help()
        return 1

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    thumb_dir = out_path.parent / "thumbnails"

    results: list[dict[str, Any]] = []
    errors: list[dict[str, str]] = []

    for url in urls:
        try:
            meta = fetch_oembed_metadata(url)
            if args.save_thumbnail and meta.get("thumbnail_url"):
                thumb_file = download_thumbnail(
                    meta["thumbnail_url"], thumb_dir, meta["video_id"]
                )
                if thumb_file is not None:
                    meta["local_thumbnail_path"] = str(thumb_file)
            results.append(meta)
            print(f"[OK] {meta['title']} ({meta['artist_or_channel']})")
        except (ValueError, urllib.error.URLError, urllib.error.HTTPError) as exc:
            errors.append({"url": url, "error": str(exc)})
            print(f"[ERR] {url}: {exc}", file=sys.stderr)

    output_doc = {
        "schema_version": 1,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "references": results,
        "errors": errors,
    }
    out_path.write_text(json.dumps(output_doc, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Saved {len(results)} reference(s) to {out_path}")
    return 0 if results else 1


if __name__ == "__main__":
    raise SystemExit(main())
