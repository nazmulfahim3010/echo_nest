# Echo Nest — Development Phases

**Tagline:** *Your music, at home.*  
**Promise:** *Your music, privately stored, intelligently organized, and always available offline.*

This roadmap tracks every development phase for **Echo Nest** based on `Documents/music_app_product_plan.txt` (v1.0) and `Documents/Music_App_System_Design.docx` (v1.1).

---

## Phase 0 — Foundation & Design System (Completed)
- **Goal:** Establish the Flutter project, dependencies, Android background-audio manifest, and Echo Nest visual identity.
- **Completed Deliverables:**
  - Flutter project scaffolded at `echo_nest/` (`android` and `windows` targets).
  - Core packages configured: `flutter_riverpod`, `go_router`, `just_audio`, `audio_service`, `audio_session`, `drift`, `sqlite3_flutter_libs`, `path_provider`, `file_picker`, `audio_metadata_reader`, `crypto`, `archive`, `google_fonts`.
  - Echo Nest Dark & Light themes (`lib/app/theme.dart`) using the `#14122B`, `#242145`, `#7FE0C3`, `#FF8566`, `#A99BFF` palette and `Space Grotesk` typography.
  - Vector `EchoNestLogo` widget (`lib/app/widgets/echo_nest_logo.dart`).
  - Android `AndroidManifest.xml` configured with `AudioServiceActivity`, `mediaPlayback` foreground service, and media button receiver.

---

## Phase 1 — Local Database & Private File Manager (Completed)
- **Goal:** Offline-first Drift/SQLite schema and app-private storage manager.
- **Completed Deliverables:**
  - Drift schema (`lib/core/database/app_database.dart`): `Songs`, `Artists`, `SongArtists`, `Albums`, `Artworks`, `Tags`, `SongTags`, `Playlists`, `PlaylistSongs`, `QueueItems`, `PlaybackStates`, `ListeningHistory` with indexes.
  - `PrivateStorageService` (`lib/core/files/private_storage_service.dart`): `audio/`, `artwork/`, `cache/temporary_imports/`, `backups/`, atomic copy, audio header validation, SHA-256 content hashing, orphaned temp cleanup, and storage usage reporting.

---

## Phase 2 — Core Audio Playback Service (Completed)
- **Goal:** Single-instance playback engine with queue persistence, audio focus, and system media controls.
- **Completed Deliverables:**
  - `EchoAudioHandler` (`lib/features/playback/data/echo_audio_handler.dart`) wrapping `just_audio`, `audio_service`, and `audio_session`.
  - Queue management (`playQueue`, `addToQueue`, `removeFromQueue`, `clearQueue`), shuffle, and repeat (`off`, `all`, `one`).
  - Interruption & noisy-audio handling (pause on headphone unplug / phone call, duck on short interruptions).
  - Queue & position persistence across restarts, plus play-count threshold (`>= 50%` or `>= 4 minutes`).
  - Persistent `MiniPlayer` (`lib/features/playback/presentation/mini_player.dart`) and `NowPlayingScreen` (`lib/features/playback/presentation/now_playing_screen.dart`).

---

## Phase 3 — Private Import, Library, Search & Playlists (Completed)
- **Goal:** Rights-aware local import, metadata editing, instant search/filtering, and playlist management.
- **Completed Deliverables:**
  - `ImportService` & `ImportScreen`: file/folder selection, format & magic-header validation, SHA-256 duplicate detection (`skip`, `replace`, `keep copy`), embedded tag & artwork extraction, progress, cancellation, and error reporting.
  - `LibraryRepository`, `LibraryScreen`, & `MetadataEditorSheet`: browse by Songs, Artists, Albums, Genres, Favorites; edit title, artist, album, language, genres, moods, custom tags.
  - `SearchScreen`: instant offline search with combinable filters (Favorites, Genre, Language) and sorting.
  - `PlaylistRepository`, `PlaylistsScreen`, & `PlaylistDetailScreen`: create, rename, delete (preserving audio files), drag-to-reorder persistence, and undo track removal.
  - `BackupService` & `SettingsScreen`: unencrypted local ZIP export/restore with manifest & SHA-256 checksums, storage breakdown, theme switcher, and listening history controls.

---

## Phase 4 — Device Verification & MVP Hardening (Next)
- **Goal:** Verify all MVP acceptance criteria on physical Android devices and polish edge cases.
- **Planned Tasks:**
  1. **Android SAF Folder Import:** Support Android `content://` directory URIs cleanly alongside direct file paths.
  2. **Share-to / Open-with Intents:** Handle audio files shared into Echo Nest from other apps (`FR-01`).
  3. **Custom Artwork Picker & Tag Write-back:** Allow changing song/playlist cover art in-app and optional explicit ID3/tag write-back with backup.
  4. **Playlist Merge & Duplicate:** Add merge playlists, duplicate playlist, and "Add multiple songs" picker inside `PlaylistDetailScreen`.
  5. **Real-Device & Airplane-Mode Testing:** Test background playback, lock-screen controls, Bluetooth headset buttons, low-storage handling, and 10,000-track scrolling/search performance.

---

## Phase 5 — Automatic Metadata & Categorization
- **Goal:** Reduce manual organization effort while keeping user edits authoritative.
- **Planned Tasks:**
  1. **Optional Online Lookup:** Integrate MusicBrainz & Cover Art Archive suggestions when online (never required for playback).
  2. **Confidence & Source Tracking:** Display suggestion confidence and metadata source (`embedded`, `musicbrainz`, `heuristic`, `user`) and let users accept/reject/edit.
  3. **Smart Tag Suggestions:** Suggest genres, moods (`Happy`, `Sad`, `Relaxing`, `Energetic`, `Romantic`, `Focus`, `Party`, `Workout`, `Sleep`), language, and tempo (`slow`, `medium`, `fast`) in the background without re-analyzing unchanged files.

---

## Phase 6 — Advanced Player & Personalization
- **Goal:** Polish the everyday listening experience.
- **Planned Tasks:**
  1. **Sleep Timer:** Configurable countdown timer with gentle fade-out.
  2. **Gapless Playback & Crossfade:** Smooth track transitions where supported by the audio engine.
  3. **Equalizer & Playback Speed:** Android audio effects / EQ presets and variable playback speed.
  4. **Smart Playlists:** Rule-based auto-updating playlists (e.g., *Bangla + Rock*, *Added in last 30 days*, *Favorites not played recently*).
  5. **Listening Statistics:** Local-only charts for most played tracks/artists/genres, total listening time, and trends.

---

## Phase 7 — Optional Cloud & Social Layer (Supabase)
- **Goal:** Metadata-only social features that never compromise offline playback or private audio.
- **Planned Tasks:**
  1. **Supabase Auth & Profiles:** Optional sign-in with secure token storage (`flutter_secure_storage`), username, display name, avatar, bio, and privacy controls.
  2. **Friends & Blocking:** User search, friend requests, remove friends, block users.
  3. **Metadata-Only Playlist Sharing:** Share playlist links containing track references/metadata only (no copyrighted audio transfers); match tracks in friends' libraries by title, artist, and duration.
  4. **Collaborative Playlists & Sync:** Real-time collaboration with conflict resolution, role permissions, and Row Level Security (RLS) on every cloud table.

---

## Phase 8 — Advanced Ecosystem Features
- **Goal:** Expand Echo Nest into a complete personal music platform.
- **Planned Tasks:**
  1. **Lyrics Integration:** Manual lyrics entry/editing, offline storage, and licensed synchronized lyrics display.
  2. **Optional Encrypted Cloud Backup:** User-controlled backup of metadata, playlists, artwork, and authorized audio.
  3. **On-Device Recommendations & Natural-Language Assistant:** Translate requests like *"Find my Bangla rock songs"* or *"Create a 30-minute running playlist"* into validated local database queries.
  4. **Listening Together:** Synchronized playback sessions for friends who each own/have access to the same track.
