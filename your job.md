# Your Manual Setup Guide — Echo Nest YouTube/URL Downloader

Everything inside the **Echo Nest** Flutter app and the `download_scripts/` companion backend is already coded and tested. Follow these steps to set up the external server (or local PC server) and connect it to your app.

---

## Option A: Deploy to an External Server (Use Anytime, Anywhere)

Use this option if you want your downloader available 24/7 from both your **Android phone** and **Windows PC**.

### Step 1: Push your project to GitHub
Make sure your `echo_nest` repository—including the `download_scripts/` folder (`companion_server.py`, `requirements-companion.txt`, `Dockerfile`)—is pushed to your GitHub account:

```powershell
cd e:\echo_nest
git status
git add .
git commit -m "Add URL download & companion server"
git push
```

### Step 2: Create a Web Service on Render.com (or Railway / Fly.io)
1. Go to [https://render.com](https://render.com) and sign in (you can use your GitHub account).
2. Click **New +** → **Web Service**.
3. Connect and select your `echo_nest` GitHub repository.
4. Configure these exact settings:
   - **Name:** `echonest-companion` (or any name you like)
   - **Root Directory:** `download_scripts`
   - **Language / Runtime:** `Docker`
   - **Instance Type:** `Free` (or Starter if you want zero cold-start sleep)
5. Click **Create Web Service** and wait for the Docker build & deploy to finish (usually 2–4 minutes).
6. Once deployed, copy your service URL from the top of the Render dashboard—for example:
   ```text
   https://echonest-companion.onrender.com
   ```
7. *(Optional check)* Open `https://echonest-companion.onrender.com/healthz` in your browser. You should see:
   ```json
   {"ffmpeg": true, "status": "ok"}
   ```

> **Note on Render Free Tier:** Free services go to sleep after ~15 minutes of inactivity. The first request after sleep may take 30–50 seconds to wake up.

---

## Option B: Run Locally on Your Windows PC (No Cloud Needed)

Use this option if you only need it while your PC is turned on.

### Step 1: Install `ffmpeg`
1. Install `ffmpeg` (for example via `winget`):
   ```powershell
   winget install Gyan.FFmpeg
   ```
2. Close and reopen your terminal, then verify:
   ```powershell
   ffmpeg -version
   ```

### Step 2: Install Python packages
```powershell
pip install -r e:\echo_nest\download_scripts\requirements-companion.txt
```

### Step 3: Start the companion server
```powershell
python e:\echo_nest\download_scripts\companion_server.py
```
- On **Windows**, the server URL is `http://127.0.0.1:10000`.
- On **Android (same Wi-Fi)**, find your PC's IPv4 address using `ipconfig` (e.g. `192.168.1.15`) and use `http://192.168.1.15:10000`.

---

## Step 3: Connect & Use It Inside the Echo Nest App

1. **Rebuild / Restart the app** so you have the latest UI:
   ```powershell
   cd e:\echo_nest\echo_nest
   flutter run
   ```
   *(Or build an Android APK with `flutter build apk`.)*
2. Open **Echo Nest** → tap the **`+` (Add music)** icon on **Home** or **Library**.
3. Switch to the **YouTube / URL** tab.
4. Tap **Companion server** to expand it:
   - Paste your server URL (e.g. `https://echonest-companion.onrender.com` or `http://127.0.0.1:10000`).
   - Tap **Test** — it should turn green and say **`Connected`**.
   - *(Echo Nest automatically saves this URL, so you only need to enter it once.)*
5. Now to download any song:
   - Paste a **YouTube link** (or direct `.mp3` / `.m4a` URL) using the Paste button.
   - Choose **Format** (`MP3` or `M4A`) and **Quality** (`128`, `192`, `256`, or `320 kbps`).
   - *(Optional)* Tap **Fetch metadata** to preview and edit **Title**, **Artist**, **Album**, **Language**, **Genres**, **Moods**, **Custom tags**, and **Cover artwork**.
   - Tap **Download & Save to Library**.
6. Once finished, the MP3 is stored privately inside Echo Nest and playable **100% offline** in **Library**, **Home**, and **Playlists**.

---

## Troubleshooting

- **`Unreachable` when tapping Test:**
  - Check that your Render service is live (visit `/healthz` in a browser) or that `companion_server.py` is running.
  - On Android using a local PC server, ensure both devices are on the same Wi-Fi and Windows Firewall allows port `10000`.
- **YouTube blocks requests on a cloud server (`Sign in to confirm you're not a bot`):**
  - Cloud datacenter IPs are sometimes rate-limited by YouTube. Updating `yt-dlp` (`pip install -U yt-dlp` or redeploying on Render) usually resolves most issues.
- **Direct `.mp3` / `.m4a` URLs:**
  - Direct audio file links work **without** any companion server at all.
