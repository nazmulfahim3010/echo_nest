#!/usr/bin/env python3
"""Echo Nest Companion Audio Server (modeled after ruvs-in/youtube-to-mp3-converter).

Provides local/LAN HTTP endpoints for Echo Nest's UrlDownloadScreen:
  - GET  /healthz -> {"status": "ok"}
  - POST /info    -> {"title", "artist", "album", "duration", "thumbnail_url"}
  - GET  /stream  -> streams extracted MP3/M4A audio via yt-dlp + ffmpeg

Requirements:
  - Python 3.10+
  - pip install -r requirements-companion.txt
  - ffmpeg available on PATH

Note: Use only with content you own, license, or are authorized to download.
"""

from __future__ import annotations

import logging
import os
import shutil
import subprocess
import urllib.parse
from typing import Any

from flask import Flask, Response, jsonify, request, stream_with_context
import yt_dlp

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("echo_nest_companion")

app = Flask(__name__)

MAX_DURATION_SEC = int(os.environ.get("MAX_DURATION", 1800))
VALID_FORMATS = {"mp3", "m4a"}
VALID_QUALITIES = {"128", "192", "256", "320"}

FFMPEG_PATH = shutil.which("ffmpeg") or ""
FFMPEG_DIR = os.path.dirname(FFMPEG_PATH) if FFMPEG_PATH else ""


def _validate_url(raw: str) -> str:
    url = (raw or "").strip()
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme not in {"http", "https"} or not parsed.netloc:
        raise ValueError("Invalid http/https URL")
    return url


def _extract_info(url: str) -> dict[str, Any]:
    opts: dict[str, Any] = {
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "socket_timeout": 15,
        "noplaylist": True,
    }
    with yt_dlp.YoutubeDL(opts) as ydl:
        info = ydl.extract_info(url, download=False)
    duration = int(info.get("duration") or 0)
    if duration > MAX_DURATION_SEC:
        raise ValueError(f"Media too long (max {MAX_DURATION_SEC // 60} min)")
    return info


@app.route("/healthz", methods=["GET"])
def healthz() -> tuple[Response, int]:
    return jsonify({"status": "ok", "ffmpeg": bool(FFMPEG_PATH)}), 200


@app.route("/info", methods=["POST"])
def info_route() -> tuple[Response, int]:
    body = request.get_json(silent=True) or {}
    try:
        url = _validate_url(body.get("url", ""))
        info = _extract_info(url)
        return (
            jsonify(
                {
                    "title": (info.get("track") or info.get("title") or "Downloaded Track").strip(),
                    "artist": (info.get("artist") or info.get("uploader") or info.get("channel") or "").strip(),
                    "album": (info.get("album") or "").strip(),
                    "duration": int(info.get("duration") or 0),
                    "thumbnail_url": (info.get("thumbnail") or "").strip(),
                }
            ),
            200,
        )
    except ValueError as exc:
        return jsonify({"error": str(exc)}), 400
    except Exception as exc:
        log.error("/info error: %s", exc)
        return jsonify({"error": str(exc)}), 500


@app.route("/stream", methods=["GET"])
def stream_route() -> Response | tuple[Response, int]:
    try:
        url = _validate_url(request.args.get("url", ""))
    except ValueError as exc:
        return jsonify({"error": str(exc)}), 400

    fmt = request.args.get("format", "mp3").lower()
    if fmt not in VALID_FORMATS:
        return jsonify({"error": f"Unsupported format: {fmt}"}), 400

    quality = request.args.get("quality", "192")
    if quality not in VALID_QUALITIES:
        quality = "192"

    cmd = [
        "yt-dlp",
        "--no-playlist",
        "--socket-timeout",
        "15",
        "-o",
        "-",
        "--quiet",
    ]
    if FFMPEG_DIR:
        cmd += ["--ffmpeg-location", FFMPEG_DIR]

    if fmt == "mp3":
        cmd += [
            "-f",
            "bestaudio/best",
            "--extract-audio",
            "--audio-format",
            "mp3",
            "--audio-quality",
            quality,
            url,
        ]
        mime = "audio/mpeg"
    else:
        cmd += [
            "-f",
            "bestaudio[ext=m4a]/bestaudio/best",
            "--extract-audio",
            "--audio-format",
            "m4a",
            url,
        ]
        mime = "audio/mp4"

    def generate():
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, bufsize=0)
        try:
            assert proc.stdout is not None
            while True:
                chunk = proc.stdout.read(65536)
                if not chunk:
                    break
                yield chunk
        except GeneratorExit:
            proc.kill()
        finally:
            if proc.stdout:
                proc.stdout.close()
            stderr_out = proc.stderr.read().decode(errors="ignore") if proc.stderr else ""
            proc.wait()
            if stderr_out:
                log.warning("yt-dlp stderr: %s", stderr_out[:1000])

    return Response(
        stream_with_context(generate()),
        mimetype=mime,
        headers={
            "Content-Disposition": f'attachment; filename="audio.{fmt}"',
            "Cache-Control": "no-store",
        },
    )


if __name__ == "__main__":
    port = int(os.environ.get("PORT", 10000))
    app.run(host="0.0.0.0", port=port, threaded=True)
