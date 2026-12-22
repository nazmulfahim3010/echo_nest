# Echo Nest — Metadata Reference Scripts

Scripts here follow Echo Nest's rights-aware design (`Documents/music_app_product_plan.txt`, Section 4.4): they fetch **metadata references only** (no audio extraction or platform bypass).

## `fetch_youtube_metadata.py`

Fetches permitted metadata (`video_id`, `source_url`, `title`, `artist_or_channel`, `channel_url`, `thumbnail_url`) via YouTube's official oEmbed endpoint using Python's standard library.

### Usage

```powershell
# Single or multiple URLs
python e:\echo_nest\download_scripts\fetch_youtube_metadata.py "https://www.youtube.com/watch?v=dQw4w9WgXcQ"

# From a text file (one URL per line) + download thumbnails
python e:\echo_nest\download_scripts\fetch_youtube_metadata.py -f urls.txt --save-thumbnail
```

Output is written to `download_scripts/output/youtube_references.json` by default.

## `companion_server.py`

A local/LAN Flask companion server modeled after `ruvs-in/youtube-to-mp3-converter` (`yt-dlp` + `ffmpeg`) for Echo Nest's **Download & customize** screen (`/download`). Use only with content you own, license, or are authorized to download.

### Setup & Run

```powershell
pip install -r e:\echo_nest\download_scripts\requirements-companion.txt
python e:\echo_nest\download_scripts\companion_server.py
```

By default it listens on `http://0.0.0.0:10000` (`http://127.0.0.1:10000` on Windows, or your PC's LAN IP from Android).

