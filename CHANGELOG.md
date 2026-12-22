# Changelog

All notable changes to Prism Music are documented here, one entry per automated alpha release.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions are `MAJOR.MINOR.PATCH` with the Flutter build number recorded per release. Every release below links to its GitHub prerelease page, which carries the signed APK, AAB and SHA-256 checksums.

## [Unreleased]

_Nothing yet._

## [1.1.20] - 2026-12-22

### Added

- Consolidate to 6 flagship layouts with lyrics and light-mode parity
- Add stereo LUFS, 4x true peak, waveform peaks, and DJ queue order

### Fixed

- Enforce Kids Mode explicit checks, fix chart labels, quality fallback, and contrast
- Harden equalizer, visualizer, crossfade, and DLNA cast services
- Use real FFT spectral signatures and honest text-search fallback

### Changed

- Match updated Find a Song sheet title in search_page_test

## [1.1.19] - 2026-12-22

### Fixed

- Align tests with hardened security/recovery guards and tokenize SongVideoToggle
- Enforce Apple Music timeouts/redirect checks and JioSaavn HTTPS/PKCS5 validation
- Strip script/style blocks, sanitize LyricWord, and bound negative cache
- Stream SHA-256 hashing, atomic backup swap, and enforce artwork/lyrics guards
- Add SearchResults Equatable, unbind PlayerBloc coordinator, and fix search/theme/library races
- Fix PrismEmptyState params and remove duplicate PrismArtwork helpers
- Remove duplicate podcast mini-player, fix light-mode contrast, artwork caching, and widget leaks
- Fix onset flux[0], silence tail remainder, crossfade cancel deadlock, and DJ 2-opt
- Harden podcast/cast SSRF, profile deletion, quota restore, charts, spotify, and lyrics ID
- Fix resolver invalidation, strict cache isolation, range watchdogs, and PlayerBloc guards
- Harden SSRF/path/PII guards, Kids PIN, Party Mode, backups, updates, and exports
- Fail on tag push errors, scope alpha trigger, and wipe signing files
- Harden Android widget/Wear/EQ/deep-link bridges and Windows runner crashes

## [1.1.18] - 2026-12-07

### Added

- Fix negative-dB curve math, add interactive Bezier EQ graph, and fix slider/lifecycle bugs

### Fixed

- Use shared LastFmService, fix Kids PIN/lockout flow, eliminate per-build I/O, and add search empty state

### Changed

- Split 75KB settings_page into modular sections and wire reactive profile header

## [1.1.17] - 2026-12-07

### Added

- Wire progressListenable, pause auto-scroll on user drag, fix light-mode contrast, and add progressive blur

### Changed

- Split home_tab widgets, memoize DailyMixes, fix light-mode Hero contrast, and refresh on settings return
- Stop mobile mini-player rebuilds, fix desktop media sync, add wide-screen queue rail, and polish nav chrome

## [1.1.16] - 2026-12-05

### Added

- Smooth 16s CustomPaint mesh backdrop, swipe-down dismiss, centered header, and live cast status

### Fixed

- Enforce WCAG error/tertiary contrast, memoize ThemeData, wire PrismLookPreset, and support high contrast

### Changed

- Use PrismRadius.pill token in PlayerPage and MiniPlayer
- Eliminate persistent mini-player rebuilds, wire progressListenable, and add swipe-up to expand

## [1.1.15] - 2026-12-05

### Fixed

- Decouple search/suggestion generations, fix stale cache and copyWith clears, and stop release logs
- Fix copyWith clears, cancel active import token, fix rollback races, and unify import flow

## [1.1.14] - 2026-12-05

### Changed

- Offload PCM acoustic scan to Isolate.run with bounded cache and harden normalization gain
- Eliminate per-frame FFT allocations, fix clamp/frame bugs, and normalize climax scoring
- Add in-place FFT, stream EBU R128 in O(1) RAM, and harden filters against NaN and invalid rates

## [1.1.13] - 2026-12-05

### Fixed

- Update core youtube_audio_source_test to use HTTPS mock client under SSRF guard
- Remove unused optional parameter in youtube_music_datasource_test
- Guard range redirects against SSRF, cap buffer OOM, coalesce manifests, and fix seek 200 bug
- Add timeouts and playlist cap, fix retry quality, share health service, and stop release log leaks
- Coalesce init, add request timeouts, harden JSON casts, and allow DI injection

## [1.1.12] - 2026-12-04

### Fixed

- Remove unused optional parameter in stream_loader_service_test
- Align timeouts with 9s budget, respect AudioQuality.medium, harden JSON parsing, and add androidVr
- Coalesce in-flight loads, inject InstanceHealthService, validate URLs, and stop release log leaks
- Bound caches with LRU, enforce HTTPS SSRF guards, and fix pre-resolve invalidation race

## [1.1.11] - 2026-12-04

### Fixed

- Fix async emit crashes, bedtime fade race, copyWith clears, and stream close guards

### Changed

- Extract widget sync, recovery, and recommendation controllers from PlayerBloc
- Extract PlaybackProgressController and PlayerQueueController from PlayerBloc

## [1.1.10] - 2026-12-04

### Changed

- Downsample artwork, offload median-cut to isolate, fix ImageInfo leak, and expose WCAG helpers
- Fix SettingsService init order, defer eager DI graph, and stop rebuilding DesktopShortcutsService

## [1.1.9] - 2026-12-03

### Fixed

- Verify Android APK signature/version before install and harden backup schema validation
- Unify PII sanitizer, enforce HTTPS Sentry DSN, and sanitize diagnostics output
- Add persistent PIN lockout, require re-auth on PIN change, and fix explicit filter checks
- Add provider consent gating, per-provider timeouts, circuit breakers, and payload caps
- Add HTTP timeouts, handle Last.fm JSON errors, and secure Spotify credential handling

## [1.1.8] - 2026-12-02

### Fixed

- Require PIN on /api/session, bind queued tracks to search cache, add rate limits and security headers
- Escape SOAP XML arguments, enforce LAN-only SSDP/control URLs, and add request timeouts
- Pin release repo URLs, stream-hash APKs, enforce downgrade checks, and sanitize CLI commands
- Add strict IP/host SSRF guards, validate prism:// IDs, and fix P2P playlist dispatch

## [1.1.7] - 2026-12-02

### Added

- Modernize HomeTab, ChartsHubPage, and ChartPage with live #1 art, freshness info, and index fix
- Integrate desktop media_kit, smtc, mpris, single-instance & ios/macos configs
- Profile snapshot card, independent Kids filters, chip scaling, and controller disposal
- Fix detail page numbering/save/mini-player and add interactive Prism Replay
- Layout modes, smart playlist refresh, swipe-to-queue, cover maker, and duplicates
- Mesh backdrop, canvas & cassette layouts, speed/versions sheets, and lyrics/EQ fixes
- Floating glass mini-player, desktop sidebar, keyboard shortcuts, and deep-link search
- Design system v3 glass tokens, look presets, and bounded theme cache
- Design language overhaul — tokens, theme, primitives, charts, home, player [minor]
- Stage 4 — layouts, lyrics and EQ on the token system
- Stage 3 — podcasts, stats, downloads, settings, onboarding
- Rethink charts and home around real artwork
- Tokenise collection heroes and genre surfaces
- Hue-tinted smart playlists and tokenised tab
- Provider tokens, text-code region badge, quiet chart cards
- Quiet tinted discovery grid and token-styled result chrome
- Add genre, rank medal and scrim foreground tokens
- Redesign top bar, hero card and section rhythm
- Floating navigation capsule and quieter mini player
- Rebuild shared primitives on the token system
- Retune type scale, accent toning and component themes
- Add contrast-safe accent roles, semantic colours and icon tokens
- Revamp album detail hero, 4-pill transport sheet, and branded share modal
- Implement dynamic 6-phase living scheduler and on-device Daily Mix 1..6 clustering
- Complete charts hub overhaul with platform tabs, country switcher, and rank movement badges
- Implement 100% certified official ingestion for Apple Music, YouTube Charts, Billboard, Spotify, and Kworb
- Detect device ABI and download smallest slice APK
- Modular 9-section settings hub and documentation overhaul
- 10-band biquad equalizer, dj sequencer, zero-key audio recognition, and kids mode
- Multi-platform streaming charts, leaderboards, and core surfaces revamp
- Bundle cover art and word lyrics with offline downloads and add verification tags
- Implement dedicated player layouts (glass, full bleed, studio, karaoke) and integrate settings
- Add interactive 48-bar waveform scrubber with best-part climax chip
- Add word-by-word lyric parser and real-time syllable sweep view
- Implement dual-player equal-power crossfade engine
- Implement InnerTube client ladder and network resolver memory
- Add disk LRU audio byte cache service with quota enforcement
- Add song scan data model and song analysis cache service
- Implement spectral flux onset detector, key estimator, and silence detector
- Implement pure-Dart audio math, EBU R128 loudness meter, and 10-band biquad EQ
- Replace fabricated signing metadata with honest attestation metadata
- Enforce signature permissions on Wear OS and widget receivers and drop MANAGE_EXTERNAL_STORAGE
- Harden party mode with rate limiting, PIN redaction, and XSS sanitization
- Add elevated glassmorphic update capsule with circular progress ring
- Add in-app APK download stream and auto-install trigger
- Add Android FileProvider and native APK installation channel
- Implement word-by-word karaoke highlight rendering in player view
- Add LyricsSourceSheet modal and custom search dialog
- Implement intelligent auto-switcher cascade and multi-provider cache
- Implement YouTube Transcripts, JioSaavn, and NetEase providers
- Implement Better Lyrics, LyricsPlus, and QQ Music karaoke providers
- Add LyricWord, LyricsSyncType, and multi-source provider contracts
- Add local audio scanner service, folder filters, and Android Auto browsing
- Add 24-hour persistent throttling and latest-release fallback to update checker
- Add robots.txt and sitemap.xml for search engine indexing
- Polish Android Auto media browsing tree and Cast device picker UX
- Add HTTP Range download resume and SHA-256 checksum integrity verification
- Add offline storage and audio guarantee explanation sheet
- Add category-specific empty states with filter reset per tab
- Add repeat mode badge and explicit queue finished state
- Add granular loading stages and user-visible failure skip notifications
- Add semantic labels and tooltips to icon-only buttons across presentation layer
- Apply unified PrismErrorState with retry pattern to all async pages
- Add shared streaming error banner component for playback failures
- Add in-app track editing, 2x2 collage artwork, and unified QR sharing hub
- Add drag-and-drop feed reordering, mood filter bar, and pinned rails
- Revamp search experience with deterministic ranking, warm-up prefetch, and refined sliver UI
- Add Chromecast and DLNA audio casting to wireless speakers
- Add import/export backup and restore for app settings across devices
- Add real-time audio visualizer on player page with multiple visualization modes
- Add Linux, macOS, and Windows desktop support with platform-specific audio handling
- Add Wear OS companion bridge and smartwatch playback controls
- Add deep linking for prism and YouTube music URLs with automatic song routing
- Add privacy-first crash reporting with local diagnostic logging and Sentry support
- Implement smart download manager with priority queue, auto-download liked songs, and storage quota
- Implement gapless playback and preloading for YouTube queue sources
- Add podcast discovery, RSS feed parsing, and episode streaming
- Add local user profiles for multi-user shared devices
- Add genre and mood browsing page with curated playlists
- Add visual crossfade transition indicator in player UI
- Add music video streaming with video player toggle and stream resolution
- Bedtime mode with gradual volume fade for sleep timer
- Configurable download audio quality selection
- Loudness normalization and replaygain support
- Local network collaborative queue party mode with web controller
- Auto-generate song radio playlist from recommendation service
- Listening activity feed with weekly recap and year in review
- Support apple music playlist import with isrc matching
- Add custom user presets and per-song equalizer memory
- Allow local manual editing and correction of mismatched lyrics
- Add peer-to-peer playlist sharing via qr code and compressed links
- Complete android home screen widget with artwork and controls
- Allow landscape orientation for player page and tablet layouts
- Geo-restriction error detection, user notification, and fallback
- Multi-client API fallback chain (androidSdkless -> android -> ios -> mweb)
- App-wide offline mode banner and automatic fallback to downloaded songs
- Notification progress seekbar, dynamic like/unlike action, and quality indicator
- Android Auto support with MediaBrowserService browse tree and playback callbacks
- Interactive re-sync UI for Spotify and YouTube imported playlists
- Reliable background queue persistence across app kills and cold-start restoration
- Full offline mode with auto-switch, download search, and offline queue
- Elevate landing page with v0.2.77 features, refreshed bento grid, and visual polish
- Add exponential backoff and rate-limit retry to playlist import pagination
- Add secondary fallback lyrics provider with cache support
- Add staggered list animations, page transitions, and reduced-motion skeleton shimmer
- Optimize adaptive tablet and landscape player layout
- Define complete TextTheme with Inter weights and offline typography in ThemeBloc
- Implement queued concurrency pool with max 3 active downloads
- Implement user-friendly error message mapper with retry snackbars
- Realistic animated vinyl turntable tonearm and rest cradle
- Fast automatic and manual app update checker with changelog dialog
- Verified artifact downloads with device choices and certificate checksum integrity
- Consent-based privacy-preserving diagnostics with sanitized local export
- Accessibility acceptance suite, screen-reader semantics and reduced-motion options
- Rich offline metadata and artwork with Wi-Fi only and data-budget controls
- Tablet and landscape adaptive layouts with split-pane player and responsive navigation
- Regional-language localization and robust Unicode search matching
- Persistent queue restore with explicit privacy controls and no surprise auto-play
- Import preview with confidence indicators and manual correction for uncertain matches
- Smart dynamic playlists from listening sessions, likes and recent additions
- Provider health diagnostics and safe verified source switching
- Seasonal and editorial content with explicit provenance and maintenance metadata
- Complete vinyl record visual style with full controls and lyrics parity
- Lightweight listening statistics export and social summary
- Personalizable clutter-free home section customization
- Lock-screen affordances and home screen playback widget
- Reliable metadata validation and shareable playlist/song cards
- Streamline first-use search and playback with honest permission disclosures
- Add portable backup export/import with merge reconciliation and restored identity
- Add explainable reasons, language preferences, not-interested feedback and queue autoplay toggle
- Add release playback benchmark matrix and diagnostics runner
- Add comprehensive build diagnostics, source links, licenses, and support details
- Bundle Inter typography locally and unify media fallback artwork
- Enhance tap-to-seek, fine-grained manual offset controls, and auto-follow toggle
- Implement temporal grouping and per-query deletion for search and listening history
- Add rename, song reordering, search filtering, and m3u/json export UI
- Expand backup management with import, export, status, and deletion controls
- Provide accurate cache accounting and granular storage cleanup
- Add interactive unmatched-track reconciliation and visible import cancellation dialog
- Support full remote playlist pagination and infinite scroll loading
- Implement download retry, cancellation notifications, and storage state reconciliation
- Add user-configurable secure credentials, validation tests, and disabled states
- Accurately represent audio transition with smooth fade curves and settings alignment
- Implement selectable Classic and Modern player layouts in PlayerPage
- Persist favorite artists in local storage with reactive library synchronization
- Implement search pagination and incremental result loading in SearchBloc
- Safe backup restore controls, structured verification and trustworthy persistence feedback (M21, M22, M25)
- Durable imported playlists, source refresh identity and matching summary (F07, M16)
- Honestly relabel search-based charts as curated discovery mixes with authentic provenance (F05)
- Complete all-filter search navigation, unified queueing and robust album playback (F09, F10)
- Implement uncapped playlist import, ISRC resolution, review sheet & cancellation (M16)
- Add glassmorphic audio provenance badge, diagnostics sheet & manual source switcher
- Support manual stream source override and prioritized resolver execution
- Unify stream caching with StreamCacheService to resolve dual-cache desync (M06)
- Implement pluggable stream resolvers and mid-playback 403 stream expiry auto-recovery
- Eliminate nested fallback loops and introduce dynamic instance health engine
- Implement match confidence engine, audio provenance & negative lyrics caching
- Introduce centralized locale-aware formatters for dates, counts, and sizes (L04)
- Redesign showcase into dual-pane stage with feature cards and full-screen lightbox
- Elevate landing page with live interactive audio demo, bento grid, and showcase
- Add history retention notices, stats semantics, and transparent onboarding disclosures
- Add error recovery banner, stream format badge, and persistent controls in lyrics mode
- Expose song metadata and album artwork in download transfer queue
- Enhance charts, library import flow, and playlist detail robustness
- Preserve full playback queue and add pagination progress indicator
- Compact editorial hero and deduplicate continue-listening recommendations
- Dock bottom navigation bar and add reliable bottom insets
- Add PrismCollectionHeader and enhance PrismSongTile with overflow actions
- Add spacing tokens, pill radius, reduced motion, and safe sheet scrolling
- Add tap-to-seek, sync correction, and manual scroll toggle for lyrics
- Preserve regional scripts, strengthen artist confidence, and enhance cache identity
- Refine stats, settings, and onboarding pages with theme-aware contrast and retention disclosures
- Enhance search taxonomy, charts hub text resilience, and remote playlist saving
- Overhaul liked songs, playlists, recently played, and downloads with persistent mini-player and actions
- Upgrade navigation bar with opaque background, accessibility semantics, and focus contract
- Secure session storage and dart-define credential gating (S10)
- Private-by-default storage with opt-in shared copy (S03)
- Brand spectrum, real screenshots, gallery, live GitHub data and copy fixes
- Stale-safe lyrics sheet with retry, refresh and attribution
- Robust LRCLIB matching with normalization and local cache
- Import music playlists, mixes and bare playlist IDs
- Richer charts hub and chart page
- Show playlist cover art and richer playlist pages
- Marketing landing page + GitHub Pages deploy
- Personalise the albums rail from listening rotation
- Experience depth — stats page, dynamic accent, onboarding
- P2 playback polish — sleep timer, real treble, quality + crossfade + cache
- P1 gaps — song actions, playlist import, theme persistence, remote playlists
- Personalised rails, album releases, hero shuffle
- Full Material 3 UI revamp — clean artwork-first design
- Add Charts hub, Aurora theme backdrops, and refine navigation
- Redesign Prism Music navigation, visual system, library, search, and player
- Overhaul Similar and Discover recommendation systems
- Modernize queue UI and fix workflow loop guard
- App-wide glassmorphic UI overhaul and stable alpha signing

### Fixed

- Pass GITHUB_TOKEN and allow graceful fallback on SBOM generation
- Resolve token_lint, pending cover timer, and ChartsHub golden images
- Replace search fallback with live-only feeds, language filtering, and Hive auto-sync
- Use --autostash during auto-version git pull --rebase
- Use osv-scanner_SHA256SUMS asset name and ignore optional play.core R8 refs
- Settle mesh backdrop animation for widget tests and preserve grid default in library
- Playlists filter pill, suggestion threshold, PrismArtwork, and hero buildWhen
- Home rails buildWhen, mood chip scaling, jump-back-in index, and section toggles
- Fix unicode search wipe, jiosaavn keys & lyrics providers
- Harden dsp analyzers, stream cache & core services
- Implement android 10-band hardware eq & volume normalization
- Resolve double history counting, copywith null clears & startup crashes
- Sanitize lan party server, p2p decompression & deep link hosts
- Harden native android permissions, backup rules & updater
- Normalize line endings in token ratchet and rebase onto main
- Preserve custom resolver order and harden parallel resolve
- Make stream resolution fast and resilient
- Enable web release fallback on all GitHub API failures
- Drop dead Vercel endpoint, prioritize primary CDN, and improve matching
- Exclude failing playback providers and fail over cleanly in PlayerBloc
- Flatten just_audio queue sources and trigger YouTube fallback on retry
- Harden GitHub release detection, lifecycle checks, and APK installer
- Harden YouTubeAudioSource range proxy and fix queue recovery
- Wire InnerTube resolvers, quarantine dead relays, and race manifests
- Keep native playback queue in sync with bloc queue
- Retry stream resolution failures instead of failing fatally
- Reject stale stream URLs and invalidated prefetch results
- Resolve chart service test regressions and update goldens for charts hub
- Point update check to releases feed, fix 24h cold-start throttle, and verify sha256
- Resolve timer leak in ambient sheet, wrap charts hub chips, and fix changelog tag range
- Add isPlatformSupported getter and graceful desktop session binding
- Abort active HTTP streams on seek/supersede and harden JioSaavn timeouts and fallback
- Isolate local_settings box to prevent data loss on cache clear
- Align Android 14+ foreground service config and enhance desktop audio handling
- Add defensive try-catch and logging to PrismAudioHandler callbacks
- Resolve offline download badges with stable playableId and multi-key matching
- Enforce scoped storage paths and add modern Android backup rules
- Unify local path and YouTube track classification across setUrl and queue methods
- Drop redundant null assertion in queue loading
- Add a watchdog for queue tracks that never start playing
- Race stream resolvers with a staggered hedge
- Pre-warm stream manifests for upcoming queue tracks
- Sync native queue when recommendations are appended
- Resolve downloaded file paths for every queue entry
- Detect local file paths before YouTube classification in queue loading
- Silence MSVC experimental coroutine deprecation for plugins
- Stop double audio when music video mode is active
- Scope cleartext policy and document DLNA socket exemption
- Resolve UPnP control URLs from device descriptions
- Classify midnight-crossing timestamps by elapsed time
- Address cleartext policy violations and visualizer animation ticker in tests
- Tighten dart_ytmusic_api constraint and wire Piped/Invidious fallbacks
- Safe artwork prefetch, audio normalization handling, and cleartext URI policy compliance
- Preserve asset mapper resolution in Inter text theme
- Proactively invalidate expired stream cache URLs before playback resume
- Migrate Spotify API credentials to hardware secure storage
- Stream YouTube audio reliably via StreamAudioSource proxy to prevent ExoPlayer skips
- Optimize YouTube stream resolution speed and prevent playback skips
- Preserve direct stream resolution without duplicate fallback
- Resolve YouTube audio streams reliably with client fallbacks and retry handling
- Ensure release APK download completes reliably from update dialog
- Correct vinyl tonearm orientation to rest at side when paused and swing to vinyl when playing
- Use initTestHive and await async persistence in player_bloc_queue_restore_test
- Activate recommendations and single-seed queue when playing from search
- Add git push retries and pause to avoid transient packfile lock on release tag
- Preserve active Hive database and lock files during cache cleanup
- Resolve static analysis warnings and unused declarations
- Improve accessibility with touch targets, text scaling, and theme contrast
- Align listening session metrics and enforce consistent history retention
- Enforce persistent mini-player across all collection and detail routes
- Enforce true end-of-track sleep timer stopping and update timer UI indicators
- Bind native equalizer and audio session on playback initiation and persist presets
- Persist layout mode in SettingsService and unify settings ownership
- Prevent grid card horizontal layout overflow on small devices
- Enforce reliable play/pause/stop concurrency and visible error recovery (F01, F02, F03)
- Respect requested audio quality and resolve genuine match confidence
- Eliminate fake lossless badges and permanent fast-start quality degradation (M08)
- Enhance a11y, keyboard screenshot navigation, release tag parsing, and reduced motion (L11)
- Dispose dialog text controllers and guard async setState calls (L05)
- Eliminate duplicate queue-source append in AudioPlayerService (L02)
- Resolve mobile layout breakdown, prevent horizontal overflow, and polish responsive drawer
- Resolve comparison table layout, restore release notes banner and changelog feed
- Seed queue with single song so recommendation service appends new tracks
- Remove unused constants in home_page and unused import in test
- Resolve single-track repeat socket EOF and queue loop-around (RepeatMode.one & all)
- Add startup recovery, macos entitlements, monotonic versioning, and release gates (M27-M32)
- Version hive schema, serialize writes, accurate stats, backup sync, and cache clean (M21-M26)
- Reuse resolved streams, atomic files, live download queue, and offline UX (M17-M20)
- Refine search state, typed ytmusic parser, artist browse identity, new releases, and spotify import (M11-M16)
- Add autoplay setting, fix sleep timer track completion, seek dragging, and theme palette (M07, M09, M10, M33)
- Enforce resolution budget, circuit breakers, cache policy, and quality labels (M05, M06, M08)
- Bind native equalizer session, correct treble units, fix crossfade and audio focus (M01-M04)
- Resolve playback lifecycle, command concurrency, native errors, and queue coherence (F01, F02, F03, F08)
- Route album browse IDs to native album API instead of playlist endpoint (F10)
- Score and validate stream candidates to prevent mismatch (F04)
- Relabel search fallbacks as discovery mixes and prevent fake ranks (F05)
- Resolve partial load failures and durably persist imported playlists (F06, F07)
- Prevent filter state race condition on query submission (F09)
- Preserve regional Unicode scripts during text normalization (F11)
- Fail closed on unsigned release builds and skip publish (S02)
- Request notification, storage and battery permissions just-in-time (S11)
- Strip queries and disable verbose logging in release builds (S05)
- Exact-host validation for links and redirects (S09)
- Enforce HTTPS-only traffic via network security config (S04)
- Validate schema, size and count limits on restore and imports (S06)
- Sanitize download filenames and validate stream URLs (S07)
- Restrict deletions to app-owned roots (S01)
- Write library backup to public storage so it survives uninstall
- Sign releases with a stable keystore so updates install
- Make the Auto Shuffle setting actually shuffle
- Correct labels, restore dialog state, drop dead dialogs
- Fetch playlist tracks via Invidious when youtube_explode comes up empty
- Refresh imported playlists instead of duplicating them
- Harden playlist storage ids, removals and persistence
- Persist imported playlists and await import completion
- Match imported Spotify tracks in parallel and keep metadata
- Parse playlists from public embed pages so import works
- Preserve media notification in release builds
- Skip blocked streams without duplicate fallback
- Prevent device crash and restore media notification
- Media cards overflowed rails by 19px at playback
- Adaptive compact action indices prevents play crash
- Remove merge conflict markers left in pubspec.yaml
- Reliable skip/retry on failing songs + working media notification
- Resolve search failure and fix recommendation flow from search
- Serve fresh recommendations instead of stale search results
- Prevent recommendation starvation and auto-advance playback on failure
- Prevent stream loader from hanging on JioSaavn api timeouts
- Correctly parse numeric durations from YouTube Music API
- Address critical and high priority UI audit findings
- Resolve 403 download error and UI glitches
- Use getByName for debug signing config

### Changed

- Mirror split-ABI obfuscation/compression, 7-20MB gate, and sync version 1.1.6+154
- Update keystore integrity test after removing debug.keystore
- Re-enable Android Gradle lint and add strict Dart async lint rules
- Split Android APKs by ABI, enable symbol splitting, and enforce 20MB size budget
- Add opt-in jniLibs compression, tighten R8 rules, and fix Android <=11 backup rules
- Replace media_kit_libs_audio with desktop-only libs to drop Android libmpv
- Stop tracking keystores and use default Gradle debug keystore
- Add fixture-driven parser and widget tests for live-only charts
- Add WCAG contrast, 360dp responsive overflow, and 8-layout player test suites
- Replace dummy assertions and extend cleartext policy checks to Apple Info.plists
- Enable android r8 shrinking, pin ci action shas, harden website csp, and prune dead code
- Final token polish — zero raw hexes in the presentation layer
- Lower token ratchet to stage 2 counts
- Add token lint ratchet for raw colours, sizes and radii
- Rollback PR #10 playback changes causing CI test failures
- Upgrade compatible dependencies (bloc 9.2.2, equatable 3.0.0)
- Refresh dependencies to latest compatible versions
- Document living time scheduler, daily mixes, and 100% certified official charts
- Adjust cross-platform rasterization tolerance to 2.5% for Linux CI parity
- Update supported versions table and fix polish defects
- Add buildWhen to song list tiles to eliminate position rebuild storm
- Unblock cold start by deferring AudioService and restore to post-frame
- Rename AudioQuality.lossless to ultra (320 kbps) and add MusicSource.appleMusic
- Prune dead dependencies and update lockfile
- Clarify that Obtainium is Android-only with usage tips
- Automate Linux and Windows release asset packaging and publication
- Add fastlane android metadata for IzzyOnDroid and F-Droid listings
- Add Obtainium one-click install badge to readme and website
- Automate stable releases with dynamic prerelease flag and split-abi apks
- Organize internal documentation into docs and scripts
- Add desktop Linux build and wire playback latency benchmark into CI
- Add regression tests for offline queue, recommendation sync, and local source resolution
- Tighten tolerant golden comparator tolerance threshold to 1.5%
- Optimize widget artwork sync with in-memory caching and single-call dispatch
- Offload download listing and existence checks from UI thread to async
- Remove legacy getStreamUrl to unify on StreamLoaderService pipeline
- Inject SettingsService into PlayerBloc and DownloadService
- Remove dead PlaybackBloc and QueueBloc parallel state machines
- Add keystore integrity check preventing non-debug keys
- Correct database privacy claims, audit credentials and document pins
- Update goldens for bundled typography and resolve sheet flex bounds
- Use bundled Inter font natively and remove dead google_fonts dependency
- Vendor color extraction and remove discontinued palette_generator dependency
- Document staggered hedging and race resolver architecture in StreamLoaderService
- Parallelize CDN candidate probes on cold stream resolution
- Dedupe manifest-fetch fallback chain into shared resolver helper
- Attach the Windows build to every GitHub release
- Build and package the Windows desktop app
- Make bedtime fade test deterministic under load
- Migrate from unmaintained dartz to fpdart ^1.2.0
- Upgrade pointycastle to ^4.0.0 and add 3DES decryption test
- Remove unused darttubefix and encrypt packages
- Sync landing page with v0.2.85 features and interactive deep-link demo
- Optimize tab lifecycle in IndexedStack and eliminate excessive PlayerPage rebuilds
- Provision gradle 8.14 via setup-gradle and add wrapper prefetch retry loop
- Use binary gradle wrapper distribution and add retry to osv-scanner download
- Increase gradle http socket and connection timeout to prevent artifact download read timeouts
- Aggressive queue artwork prefetching and caching
- Stabilize download concurrency timing for busy test runners
- Update documentation and architecture overview in README
- Run instance health sync and probes as non-blocking background tasks
- Consolidate playback and stream source circuit breaker into PlaybackReliabilityService
- Update README to v0.2.77 with latest features, architecture, and open-source guides
- Debounce search queries and throttle pagination in SearchBloc
- Register PlayerBloc and sub-blocs as lazy singletons
- Split player bloc into playback bloc, queue bloc, and feature mixins
- Gate audio player debug prints behind kDebugMode and logDebug
- Split library tab into focused sub-views and dedicated import components
- Extract player monolith into modular widgets and targeted bloc builders
- Add modular provider architecture guide, isolation tests and issue templates
- Set cross-platform font rasterization tolerance to 5% for Linux CI
- Update reference snapshots for bundled Inter typography and unified artwork
- Update search mock signature and refresh golden baselines for mini-player
- Stage tag publication after build verification and enforce APK integrity regression gates (M31, M32)
- Decouple HomePage tabs with tabBuilders and resolve test timeout
- Lazily construct IndexedStack tabs and eliminate redundant full-screen blur shader (L12)
- Output reviewable image diffs on failure and tighten golden tolerance (L10)
- Align security versions, stream timeouts, and background playback docs with implementation (L09)
- Remove obsolete proxy startup scripts and cleanup find-ip instructions (L08)
- Consolidate collection headers and standardize song rows with overflow actions (L06, L07)
- Improve Album and Playlist equality semantics and copyWith sentinel clearing (L03)
- Remove unused AudioDownloaderService and CobaltDataSource (L01)
- Hide background prism beam illustration behind phone on mobile screens
- Modernize README with feature matrix, architecture diagram, and badges
- Update README with audio engine, offline resilience, and architectural enhancements
- Run OSV scanner via standalone binary in security scan job
- Fix workflow action commit SHAs with verified commit hashes
- Add PRIVACY.md and qualify privacy claims in README and website (S13)
- Pin actions and Flutter version, scope permissions, add SBOM, provenance and OSV scans (S12)
- Remove unused StreamProxyService (S08)
- Generate release notes and update CHANGELOG automatically
- Rebuild CHANGELOG from release history
- Redesign README with banner and framed screenshots
- Tolerate cross-platform font rasterization diffs
- Move waitFor into shared helpers, temp-dir Hive for remaining suites
- Testing guide with device matrix and manual release checklist
- Search → play → background → next-track flow
- Dark/light golden coverage at common phone sizes
- Cover player, library, search, charts, home and lyrics
- Shared fakes plus library, search, theme and services coverage
- Clean up analyzer warnings in yt music service and tests
- Drop invalid administration permission and self-enablement
- Self-enable GitHub Pages on first deploy
- Prepare version 0.2.11+47
- Pass commit message to release script via env, not interpolation
- Rewrite README to match current app and pipeline
- Fix release failing on already-existing version tag
- Redesign UI with artwork-led Prism shell and immersive experiences
- Simplify workflow bot filter
- Fix workflow loop guard logic
- Completely modernize and restructure the settings page

## [1.1.5] - 2026-11-30

### Fixed

- Use --autostash during auto-version git pull --rebase
- Use osv-scanner_SHA256SUMS asset name and ignore optional play.core R8 refs

### Changed

- Add WCAG contrast, 360dp responsive overflow, and 8-layout player test suites
- Replace dummy assertions and extend cleartext policy checks to Apple Info.plists
- Enable android r8 shrinking, pin ci action shas, harden website csp, and prune dead code

## [1.1.4] - 2026-11-30

### Added

- Integrate desktop media_kit, smtc, mpris, single-instance & ios/macos configs

## [1.1.3] - 2026-11-29

### Added

- Profile snapshot card, independent Kids filters, chip scaling, and controller disposal
- Fix detail page numbering/save/mini-player and add interactive Prism Replay
- Layout modes, smart playlist refresh, swipe-to-queue, cover maker, and duplicates
- Mesh backdrop, canvas & cassette layouts, speed/versions sheets, and lyrics/EQ fixes
- Floating glass mini-player, desktop sidebar, keyboard shortcuts, and deep-link search
- Design system v3 glass tokens, look presets, and bounded theme cache

### Fixed

- Settle mesh backdrop animation for widget tests and preserve grid default in library
- Playlists filter pill, suggestion threshold, PrismArtwork, and hero buildWhen
- Home rails buildWhen, mood chip scaling, jump-back-in index, and section toggles

## [1.1.2] - 2026-11-28

### Fixed

- Fix unicode search wipe, jiosaavn keys & lyrics providers
- Harden dsp analyzers, stream cache & core services
- Implement android 10-band hardware eq & volume normalization

## [1.1.1] - 2026-11-28

### Fixed

- Resolve double history counting, copywith null clears & startup crashes
- Sanitize lan party server, p2p decompression & deep link hosts
- Harden native android permissions, backup rules & updater

## [1.1.0] - 2026-11-27

### Added

- Design language overhaul — tokens, theme, primitives, charts, home, player [minor]
- Stage 4 — layouts, lyrics and EQ on the token system
- Stage 3 — podcasts, stats, downloads, settings, onboarding
- Rethink charts and home around real artwork
- Tokenise collection heroes and genre surfaces
- Hue-tinted smart playlists and tokenised tab
- Provider tokens, text-code region badge, quiet chart cards
- Quiet tinted discovery grid and token-styled result chrome
- Add genre, rank medal and scrim foreground tokens
- Redesign top bar, hero card and section rhythm
- Floating navigation capsule and quieter mini player
- Rebuild shared primitives on the token system
- Retune type scale, accent toning and component themes
- Add contrast-safe accent roles, semantic colours and icon tokens

### Fixed

- Normalize line endings in token ratchet and rebase onto main

### Changed

- Final token polish — zero raw hexes in the presentation layer
- Lower token ratchet to stage 2 counts
- Add token lint ratchet for raw colours, sizes and radii

## [1.0.14] - 2026-11-25

### Fixed

- Preserve custom resolver order and harden parallel resolve
- Make stream resolution fast and resilient

### Changed

- Rollback PR #10 playback changes causing CI test failures

## [1.0.13] - 2026-11-25

### Fixed

- Enable web release fallback on all GitHub API failures
- Drop dead Vercel endpoint, prioritize primary CDN, and improve matching
- Exclude failing playback providers and fail over cleanly in PlayerBloc
- Flatten just_audio queue sources and trigger YouTube fallback on retry

## [1.0.12] - 2026-11-25

### Fixed

- Harden GitHub release detection, lifecycle checks, and APK installer
- Harden YouTubeAudioSource range proxy and fix queue recovery
- Wire InnerTube resolvers, quarantine dead relays, and race manifests

### Changed

- Upgrade compatible dependencies (bloc 9.2.2, equatable 3.0.0)

## [1.0.11] - 2026-11-24

### Fixed

- Keep native playback queue in sync with bloc queue
- Retry stream resolution failures instead of failing fatally
- Reject stale stream URLs and invalidated prefetch results

### Changed

- Refresh dependencies to latest compatible versions

## [1.0.10] - 2026-11-23

### Added

- Revamp album detail hero, 4-pill transport sheet, and branded share modal
- Implement dynamic 6-phase living scheduler and on-device Daily Mix 1..6 clustering
- Complete charts hub overhaul with platform tabs, country switcher, and rank movement badges
- Implement 100% certified official ingestion for Apple Music, YouTube Charts, Billboard, Spotify, and Kworb
- Detect device ABI and download smallest slice APK

### Fixed

- Resolve chart service test regressions and update goldens for charts hub

### Changed

- Document living time scheduler, daily mixes, and 100% certified official charts

## [1.0.9] - 2026-11-23

### Fixed

- Point update check to releases feed, fix 24h cold-start throttle, and verify sha256

## [1.0.8] - 2026-11-23

### Added

- Modular 9-section settings hub and documentation overhaul
- 10-band biquad equalizer, dj sequencer, zero-key audio recognition, and kids mode
- Multi-platform streaming charts, leaderboards, and core surfaces revamp
- Bundle cover art and word lyrics with offline downloads and add verification tags
- Implement dedicated player layouts (glass, full bleed, studio, karaoke) and integrate settings
- Add interactive 48-bar waveform scrubber with best-part climax chip
- Add word-by-word lyric parser and real-time syllable sweep view
- Implement dual-player equal-power crossfade engine
- Implement InnerTube client ladder and network resolver memory
- Add disk LRU audio byte cache service with quota enforcement
- Add song scan data model and song analysis cache service
- Implement spectral flux onset detector, key estimator, and silence detector
- Implement pure-Dart audio math, EBU R128 loudness meter, and 10-band biquad EQ
- Replace fabricated signing metadata with honest attestation metadata
- Enforce signature permissions on Wear OS and widget receivers and drop MANAGE_EXTERNAL_STORAGE
- Harden party mode with rate limiting, PIN redaction, and XSS sanitization

### Fixed

- Resolve timer leak in ambient sheet, wrap charts hub chips, and fix changelog tag range
- Add isPlatformSupported getter and graceful desktop session binding
- Abort active HTTP streams on seek/supersede and harden JioSaavn timeouts and fallback
- Isolate local_settings box to prevent data loss on cache clear

### Changed

- Adjust cross-platform rasterization tolerance to 2.5% for Linux CI parity
- Update supported versions table and fix polish defects
- Add buildWhen to song list tiles to eliminate position rebuild storm
- Unblock cold start by deferring AudioService and restore to post-frame
- Rename AudioQuality.lossless to ultra (320 kbps) and add MusicSource.appleMusic
- Prune dead dependencies and update lockfile

## [1.0.7] - 2026-11-22

### Added

- Multi-source karaoke lyrics ecosystem and elevated in-app auto-update engine
- Add local audio scanner service, folder filters, and Android Auto browsing
- Add 24-hour persistent throttling and latest-release fallback to update checker
- Add robots.txt and sitemap.xml for search engine indexing

### Fixed

- Enforce https for kugou, fix fallback cache key, and eliminate footer overflow

### Changed

- Clarify that Obtainium is Android-only with usage tips
- Automate Linux and Windows release asset packaging and publication
- Add fastlane android metadata for IzzyOnDroid and F-Droid listings
- Add Obtainium one-click install badge to readme and website
- Automate stable releases with dynamic prerelease flag and split-abi apks
- Organize internal documentation into docs and scripts

## [1.0.6] - 2026-11-22

### Added

- Add local audio scanner service, folder filters, and Android Auto browsing
- Add 24-hour persistent throttling and latest-release fallback to update checker
- Add robots.txt and sitemap.xml for search engine indexing

### Changed

- Automate Linux and Windows release asset packaging and publication
- Add fastlane android metadata for IzzyOnDroid and F-Droid listings
- Add Obtainium one-click install badge to readme and website
- Automate stable releases with dynamic prerelease flag and split-abi apks
- Organize internal documentation into docs and scripts

## [1.0.5] - 2026-11-22

### Added

- Polish Android Auto media browsing tree and Cast device picker UX

### Fixed

- Align Android 14+ foreground service config and enhance desktop audio handling
- Add defensive try-catch and logging to PrismAudioHandler callbacks

### Changed

- Add desktop Linux build and wire playback latency benchmark into CI
- Add regression tests for offline queue, recommendation sync, and local source resolution
- Tighten tolerant golden comparator tolerance threshold to 1.5%
- Optimize widget artwork sync with in-memory caching and single-call dispatch

## [1.0.4] - 2026-11-21

### Added

- Add HTTP Range download resume and SHA-256 checksum integrity verification

### Fixed

- Resolve offline download badges with stable playableId and multi-key matching

### Changed

- Offload download listing and existence checks from UI thread to async
- Remove legacy getStreamUrl to unify on StreamLoaderService pipeline
- Inject SettingsService into PlayerBloc and DownloadService
- Remove dead PlaybackBloc and QueueBloc parallel state machines

## [1.0.3] - 2026-11-20

### Fixed

- Enforce scoped storage paths and add modern Android backup rules

### Changed

- Add keystore integrity check preventing non-debug keys
- Correct database privacy claims, audit credentials and document pins

## [1.0.2] - 2026-11-20

### Added

- Add granular loading stages and user-visible failure skip notifications

## [1.0.1] - 2026-11-20

### Added

- Add semantic labels and tooltips to icon-only buttons across presentation layer
- Apply unified PrismErrorState with retry pattern to all async pages
- Add shared streaming error banner component for playback failures

### Fixed

- Unify local path and YouTube track classification across setUrl and queue methods
- Drop redundant null assertion in queue loading
- Add a watchdog for queue tracks that never start playing
- Race stream resolvers with a staggered hedge
- Pre-warm stream manifests for upcoming queue tracks
- Sync native queue when recommendations are appended
- Resolve downloaded file paths for every queue entry
- Detect local file paths before YouTube classification in queue loading

### Changed

- Update goldens for bundled typography and resolve sheet flex bounds
- Use bundled Inter font natively and remove dead google_fonts dependency
- Vendor color extraction and remove discontinued palette_generator dependency
- Document staggered hedging and race resolver architecture in StreamLoaderService
- Parallelize CDN candidate probes on cold stream resolution
- Dedupe manifest-fetch fallback chain into shared resolver helper

## [1.0.0] - 2026-11-19

### Fixed

- Drop redundant null assertion in queue loading
- Add a watchdog for queue tracks that never start playing
- Race stream resolvers with a staggered hedge
- Pre-warm stream manifests for upcoming queue tracks
- Sync native queue when recommendations are appended
- Resolve downloaded file paths for every queue entry
- Detect local file paths before YouTube classification in queue loading

### Changed

- Add 2026-11-19 full-app audit report

## [0.2.96] - 2026-11-16

### Added

- Add in-app track editing, 2x2 collage artwork, and unified QR sharing hub
- Add drag-and-drop feed reordering, mood filter bar, and pinned rails

## [0.2.95] - 2026-11-16

### Added

- Revamp search experience with deterministic ranking, warm-up prefetch, and refined sliver UI

## [0.2.94] - 2026-11-15

### Changed

- Attach the Windows build to every GitHub release

## [0.2.93] - 2026-11-15

### Changed

- Build and package the Windows desktop app

## [0.2.92] - 2026-11-15

### Fixed

- Classify midnight-crossing timestamps by elapsed time

## [0.2.91] - 2026-11-14

### Added

- Add Chromecast and DLNA audio casting to wireless speakers

### Fixed

- Address cleartext policy violations and visualizer animation ticker in tests

## [0.2.90] - 2026-11-14

### Added

- Add Wear OS companion bridge and smartwatch playback controls

## [0.2.89] - 2026-11-11

### Fixed

- Tighten dart_ytmusic_api constraint and wire Piped/Invidious fallbacks

## [0.2.88] - 2026-11-11

### Changed

- Migrate from unmaintained dartz to fpdart ^1.2.0

## [0.2.87] - 2026-11-11

### Changed

- Upgrade pointycastle to ^4.0.0 and add 3DES decryption test

## [0.2.86] - 2026-11-11

### Changed

- Remove unused darttubefix and encrypt packages
- Sync landing page with v0.2.85 features and interactive deep-link demo

## [0.2.85] - 2026-11-09

### Added

- Add deep linking for prism and YouTube music URLs with automatic song routing

## [0.2.84] - 2026-11-09

### Changed

- Optimize tab lifecycle in IndexedStack and eliminate excessive PlayerPage rebuilds

## [0.2.83] - 2026-11-09

### Added

- Implement gapless playback and preloading for YouTube queue sources

## [0.2.82] - 2026-11-08

### Added

- Add podcast discovery, RSS feed parsing, and episode streaming
- Add local user profiles for multi-user shared devices
- Add genre and mood browsing page with curated playlists
- Add visual crossfade transition indicator in player UI
- Add music video streaming with video player toggle and stream resolution

### Changed

- Provision gradle 8.14 via setup-gradle and add wrapper prefetch retry loop
- Use binary gradle wrapper distribution and add retry to osv-scanner download
- Increase gradle http socket and connection timeout to prevent artifact download read timeouts

## [0.2.81] - 2026-11-05

### Added

- Bedtime mode with gradual volume fade for sleep timer
- Configurable download audio quality selection
- Loudness normalization and replaygain support
- Local network collaborative queue party mode with web controller
- Auto-generate song radio playlist from recommendation service
- Listening activity feed with weekly recap and year in review

### Fixed

- Safe artwork prefetch, audio normalization handling, and cleartext URI policy compliance

### Changed

- Aggressive queue artwork prefetching and caching

## [0.2.80] - 2026-11-04

### Added

- Support apple music playlist import with isrc matching
- Add custom user presets and per-song equalizer memory
- Allow local manual editing and correction of mismatched lyrics
- Add peer-to-peer playlist sharing via qr code and compressed links
- Complete android home screen widget with artwork and controls
- Allow landscape orientation for player page and tablet layouts

### Changed

- Update documentation and architecture overview in README

## [0.2.79] - 2026-11-02

### Added

- Geo-restriction error detection, user notification, and fallback
- Multi-client API fallback chain (androidSdkless -> android -> ios -> mweb)
- App-wide offline mode banner and automatic fallback to downloaded songs

### Changed

- Run instance health sync and probes as non-blocking background tasks
- Consolidate playback and stream source circuit breaker into PlaybackReliabilityService

## [0.2.78] - 2026-11-01

### Added

- Notification progress seekbar, dynamic like/unlike action, and quality indicator
- Android Auto support with MediaBrowserService browse tree and playback callbacks
- Interactive re-sync UI for Spotify and YouTube imported playlists
- Reliable background queue persistence across app kills and cold-start restoration
- Full offline mode with auto-switch, download search, and offline queue
- Elevate landing page with v0.2.77 features, refreshed bento grid, and visual polish

### Changed

- Update README to v0.2.77 with latest features, architecture, and open-source guides

## [0.2.77] - 2026-10-31

### Added

- Add exponential backoff and rate-limit retry to playlist import pagination

## [0.2.76] - 2026-10-31

### Added

- Add secondary fallback lyrics provider with cache support

## [0.2.75] - 2026-10-31

### Added

- Add staggered list animations, page transitions, and reduced-motion skeleton shimmer

## [0.2.74] - 2026-10-31

### Added

- Optimize adaptive tablet and landscape player layout

## [0.2.73] - 2026-10-31

### Added

- Define complete TextTheme with Inter weights and offline typography in ThemeBloc

### Fixed

- Preserve asset mapper resolution in Inter text theme

## [0.2.72] - 2026-10-31

### Added

- Implement queued concurrency pool with max 3 active downloads

## [0.2.71] - 2026-10-31

### Fixed

- Proactively invalidate expired stream cache URLs before playback resume

## [0.2.70] - 2026-10-31

### Changed

- Debounce search queries and throttle pagination in SearchBloc

## [0.2.69] - 2026-10-31

### Changed

- Register PlayerBloc and sub-blocs as lazy singletons

## [0.2.68] - 2026-10-29

### Changed

- Split player bloc into playback bloc, queue bloc, and feature mixins

## [0.2.67] - 2026-10-29

### Changed

- Gate audio player debug prints behind kDebugMode and logDebug

## [0.2.66] - 2026-10-29

### Fixed

- Migrate Spotify API credentials to hardware secure storage

## [0.2.65] - 2026-10-29

### Added

- Implement user-friendly error message mapper with retry snackbars

## [0.2.64] - 2026-10-29

### Changed

- Split library tab into focused sub-views and dedicated import components

## [0.2.63] - 2026-10-27

### Changed

- Extract player monolith into modular widgets and targeted bloc builders

## [0.2.62] - 2026-10-26

### Fixed

- Stream YouTube audio reliably via StreamAudioSource proxy to prevent ExoPlayer skips

## [0.2.61] - 2026-10-26

### Fixed

- Optimize YouTube stream resolution speed and prevent playback skips

## [0.2.60] - 2026-10-26

### Fixed

- Preserve direct stream resolution without duplicate fallback
- Resolve YouTube audio streams reliably with client fallbacks and retry handling

## [0.2.59] - 2026-10-26

### Fixed

- Ensure release APK download completes reliably from update dialog

## [0.2.58] - 2026-10-26

### Fixed

- Correct vinyl tonearm orientation to rest at side when paused and swing to vinyl when playing

## [0.2.57] - 2026-10-26

### Added

- Realistic animated vinyl turntable tonearm and rest cradle

### Fixed

- Use initTestHive and await async persistence in player_bloc_queue_restore_test

## [0.2.56] - 2026-10-26

### Added

- Fast automatic and manual app update checker with changelog dialog

## [0.2.55] - 2026-10-26

### Fixed

- Activate recommendations and single-seed queue when playing from search

## [0.2.54] - 2026-10-25

### Added

- Verified artifact downloads with device choices and certificate checksum integrity
- Consent-based privacy-preserving diagnostics with sanitized local export

### Fixed

- Add git push retries and pause to avoid transient packfile lock on release tag

## [0.2.53] - 2026-10-25

### Added

- Verified artifact downloads with device choices and certificate checksum integrity
- Consent-based privacy-preserving diagnostics with sanitized local export

## [0.2.52] - 2026-10-25

### Added

- Accessibility acceptance suite, screen-reader semantics and reduced-motion options

## [0.2.51] - 2026-10-25

### Added

- Rich offline metadata and artwork with Wi-Fi only and data-budget controls
- Tablet and landscape adaptive layouts with split-pane player and responsive navigation
- Regional-language localization and robust Unicode search matching
- Persistent queue restore with explicit privacy controls and no surprise auto-play
- Import preview with confidence indicators and manual correction for uncertain matches
- Smart dynamic playlists from listening sessions, likes and recent additions
- Provider health diagnostics and safe verified source switching

## [0.2.50] - 2026-10-24

### Added

- Seasonal and editorial content with explicit provenance and maintenance metadata
- Complete vinyl record visual style with full controls and lyrics parity
- Lightweight listening statistics export and social summary
- Personalizable clutter-free home section customization
- Lock-screen affordances and home screen playback widget
- Reliable metadata validation and shareable playlist/song cards

## [0.2.49] - 2026-10-22

### Changed

- Add modular provider architecture guide, isolation tests and issue templates

## [0.2.48] - 2026-10-22

### Added

- Streamline first-use search and playback with honest permission disclosures

## [0.2.47] - 2026-10-22

### Added

- Add portable backup export/import with merge reconciliation and restored identity

## [0.2.46] - 2026-10-22

### Added

- Add explainable reasons, language preferences, not-interested feedback and queue autoplay toggle

## [0.2.45] - 2026-10-22

### Added

- Add release playback benchmark matrix and diagnostics runner

## [0.2.44] - 2026-10-22

### Added

- Add comprehensive build diagnostics, source links, licenses, and support details
- Bundle Inter typography locally and unify media fallback artwork
- Enhance tap-to-seek, fine-grained manual offset controls, and auto-follow toggle
- Implement temporal grouping and per-query deletion for search and listening history
- Add rename, song reordering, search filtering, and m3u/json export UI

### Changed

- Set cross-platform font rasterization tolerance to 5% for Linux CI
- Update reference snapshots for bundled Inter typography and unified artwork

## [0.2.43] - 2026-10-22

### Added

- Expand backup management with import, export, status, and deletion controls
- Provide accurate cache accounting and granular storage cleanup
- Add interactive unmatched-track reconciliation and visible import cancellation dialog
- Support full remote playlist pagination and infinite scroll loading
- Implement download retry, cancellation notifications, and storage state reconciliation
- Add user-configurable secure credentials, validation tests, and disabled states
- Accurately represent audio transition with smooth fade curves and settings alignment
- Implement selectable Classic and Modern player layouts in PlayerPage
- Persist favorite artists in local storage with reactive library synchronization
- Implement search pagination and incremental result loading in SearchBloc

### Fixed

- Preserve active Hive database and lock files during cache cleanup
- Resolve static analysis warnings and unused declarations
- Improve accessibility with touch targets, text scaling, and theme contrast
- Align listening session metrics and enforce consistent history retention
- Enforce persistent mini-player across all collection and detail routes
- Enforce true end-of-track sleep timer stopping and update timer UI indicators
- Bind native equalizer and audio session on playback initiation and persist presets
- Persist layout mode in SettingsService and unify settings ownership

### Changed

- Update search mock signature and refresh golden baselines for mini-player

## [0.2.42] - 2026-10-21

### Added

- Safe backup restore controls, structured verification and trustworthy persistence feedback (M21, M22, M25)
- Durable imported playlists, source refresh identity and matching summary (F07, M16)
- Honestly relabel search-based charts as curated discovery mixes with authentic provenance (F05)
- Complete all-filter search navigation, unified queueing and robust album playback (F09, F10)

### Fixed

- Prevent grid card horizontal layout overflow on small devices
- Enforce reliable play/pause/stop concurrency and visible error recovery (F01, F02, F03)
- Respect requested audio quality and resolve genuine match confidence

### Changed

- Stage tag publication after build verification and enforce APK integrity regression gates (M31, M32)

## [0.2.41] - 2026-10-14

### Added

- Implement uncapped playlist import, ISRC resolution, review sheet & cancellation (M16)

## [0.2.40] - 2026-10-14

### Added

- Add glassmorphic audio provenance badge, diagnostics sheet & manual source switcher
- Support manual stream source override and prioritized resolver execution

### Fixed

- Eliminate fake lossless badges and permanent fast-start quality degradation (M08)

## [0.2.39] - 2026-10-14

### Added

- Unify stream caching with StreamCacheService to resolve dual-cache desync (M06)

## [0.2.38] - 2026-10-14

### Added

- Implement pluggable stream resolvers and mid-playback 403 stream expiry auto-recovery
- Eliminate nested fallback loops and introduce dynamic instance health engine
- Implement match confidence engine, audio provenance & negative lyrics caching

## [0.2.37] - 2026-10-14

### Added

- Introduce centralized locale-aware formatters for dates, counts, and sizes (L04)
- Redesign showcase into dual-pane stage with feature cards and full-screen lightbox
- Elevate landing page with live interactive audio demo, bento grid, and showcase

### Fixed

- Enhance a11y, keyboard screenshot navigation, release tag parsing, and reduced motion (L11)
- Dispose dialog text controllers and guard async setState calls (L05)
- Eliminate duplicate queue-source append in AudioPlayerService (L02)
- Resolve mobile layout breakdown, prevent horizontal overflow, and polish responsive drawer
- Resolve comparison table layout, restore release notes banner and changelog feed

### Changed

- Decouple HomePage tabs with tabBuilders and resolve test timeout
- Lazily construct IndexedStack tabs and eliminate redundant full-screen blur shader (L12)
- Output reviewable image diffs on failure and tighten golden tolerance (L10)
- Align security versions, stream timeouts, and background playback docs with implementation (L09)
- Remove obsolete proxy startup scripts and cleanup find-ip instructions (L08)
- Consolidate collection headers and standardize song rows with overflow actions (L06, L07)
- Improve Album and Playlist equality semantics and copyWith sentinel clearing (L03)
- Remove unused AudioDownloaderService and CobaltDataSource (L01)
- Hide background prism beam illustration behind phone on mobile screens
- Modernize README with feature matrix, architecture diagram, and badges

## [0.2.36] - 2026-10-11

### Fixed

- Seed queue with single song so recommendation service appends new tracks

## [0.2.35] - 2026-10-11

### Added

- Add history retention notices, stats semantics, and transparent onboarding disclosures
- Add error recovery banner, stream format badge, and persistent controls in lyrics mode
- Expose song metadata and album artwork in download transfer queue
- Enhance charts, library import flow, and playlist detail robustness
- Preserve full playback queue and add pagination progress indicator
- Compact editorial hero and deduplicate continue-listening recommendations
- Dock bottom navigation bar and add reliable bottom insets
- Add PrismCollectionHeader and enhance PrismSongTile with overflow actions
- Add spacing tokens, pill radius, reduced motion, and safe sheet scrolling

### Fixed

- Remove unused constants in home_page and unused import in test

## [0.2.34] - 2026-10-11

### Added

- Add tap-to-seek, sync correction, and manual scroll toggle for lyrics
- Preserve regional scripts, strengthen artist confidence, and enhance cache identity

## [0.2.33] - 2026-10-10

### Added

- Refine stats, settings, and onboarding pages with theme-aware contrast and retention disclosures
- Enhance search taxonomy, charts hub text resilience, and remote playlist saving
- Overhaul liked songs, playlists, recently played, and downloads with persistent mini-player and actions
- Upgrade navigation bar with opaque background, accessibility semantics, and focus contract

### Fixed

- Resolve single-track repeat socket EOF and queue loop-around (RepeatMode.one & all)

## [0.2.32] - 2026-10-09

### Fixed

- Add startup recovery, macos entitlements, monotonic versioning, and release gates (M27-M32)
- Version hive schema, serialize writes, accurate stats, backup sync, and cache clean (M21-M26)
- Reuse resolved streams, atomic files, live download queue, and offline UX (M17-M20)
- Refine search state, typed ytmusic parser, artist browse identity, new releases, and spotify import (M11-M16)
- Add autoplay setting, fix sleep timer track completion, seek dragging, and theme palette (M07, M09, M10, M33)
- Enforce resolution budget, circuit breakers, cache policy, and quality labels (M05, M06, M08)
- Bind native equalizer session, correct treble units, fix crossfade and audio focus (M01-M04)

### Changed

- Update README with audio engine, offline resilience, and architectural enhancements

## [0.2.31] - 2026-10-08

### Fixed

- Resolve playback lifecycle, command concurrency, native errors, and queue coherence (F01, F02, F03, F08)
- Route album browse IDs to native album API instead of playlist endpoint (F10)
- Score and validate stream candidates to prevent mismatch (F04)
- Relabel search fallbacks as discovery mixes and prevent fake ranks (F05)
- Resolve partial load failures and durably persist imported playlists (F06, F07)
- Prevent filter state race condition on query submission (F09)
- Preserve regional Unicode scripts during text normalization (F11)

## [0.2.30] - 2026-10-08

### Changed

- Run OSV scanner via standalone binary in security scan job

## [0.2.29] - 2026-10-08

### Fixed

- Fail closed on unsigned release builds and skip publish (S02)

### Changed

- Fix workflow action commit SHAs with verified commit hashes
- Add PRIVACY.md and qualify privacy claims in README and website (S13)
- Pin actions and Flutter version, scope permissions, add SBOM, provenance and OSV scans (S12)

## [0.2.28] - 2026-10-07

### Added

- Secure session storage and dart-define credential gating (S10)
- Private-by-default storage with opt-in shared copy (S03)

### Fixed

- Request notification, storage and battery permissions just-in-time (S11)
- Strip queries and disable verbose logging in release builds (S05)
- Exact-host validation for links and redirects (S09)
- Enforce HTTPS-only traffic via network security config (S04)
- Validate schema, size and count limits on restore and imports (S06)
- Sanitize download filenames and validate stream URLs (S07)
- Restrict deletions to app-owned roots (S01)

### Changed

- Remove unused StreamProxyService (S08)

## [0.2.27] - 2026-10-01

### Added

- Brand spectrum, real screenshots, gallery, live GitHub data and copy fixes

### Changed

- Generate release notes and update CHANGELOG automatically
- Rebuild CHANGELOG from release history
- Redesign README with banner and framed screenshots

## [0.2.26] - 2026-10-01

### Changed

- Tolerate cross-platform font rasterization diffs

## [0.2.25] - 2026-10-01

### Changed

- Move waitFor into shared helpers, temp-dir Hive for remaining suites
- Testing guide with device matrix and manual release checklist
- Search → play → background → next-track flow
- Dark/light golden coverage at common phone sizes
- Cover player, library, search, charts, home and lyrics
- Shared fakes plus library, search, theme and services coverage

## [0.2.24] - 2026-10-01

### Added

- Stale-safe lyrics sheet with retry, refresh and attribution
- Robust LRCLIB matching with normalization and local cache
- Import music playlists, mixes and bare playlist IDs

## [0.2.23] - 2026-09-30

### Fixed

- Write library backup to public storage so it survives uninstall

## [0.2.22] - 2026-09-30

### Fixed

- Sign releases with a stable keystore so updates install

## [0.2.21] - 2026-09-30

### Fixed

- Make the Auto Shuffle setting actually shuffle
- Correct labels, restore dialog state, drop dead dialogs

## [0.2.20] - 2026-09-30

### Added

- Richer charts hub and chart page
- Show playlist cover art and richer playlist pages

### Fixed

- Fetch playlist tracks via Invidious when youtube_explode comes up empty
- Refresh imported playlists instead of duplicating them
- Harden playlist storage ids, removals and persistence

## [0.2.18] - 2026-09-30

### Fixed

- Persist imported playlists and await import completion
- Match imported Spotify tracks in parallel and keep metadata
- Parse playlists from public embed pages so import works

### Changed

- Clean up analyzer warnings in yt music service and tests

## [0.2.17] - 2026-09-20

### Fixed

- Preserve media notification in release builds

## [0.2.16] - 2026-09-19

### Fixed

- Skip blocked streams without duplicate fallback

## [0.2.15] - 2026-09-19

### Fixed

- Prevent device crash and restore media notification

## [0.2.14] - 2026-09-19

### Fixed

- Media cards overflowed rails by 19px at playback

## [0.2.13] - 2026-09-19

### Fixed

- Adaptive compact action indices prevents play crash

## [0.2.12] - 2026-09-19

### Changed

- Drop invalid administration permission and self-enablement
- Self-enable GitHub Pages on first deploy

## [0.2.11] - 2026-09-19

### Added

- Marketing landing page + GitHub Pages deploy

### Fixed

- Remove merge conflict markers left in pubspec.yaml
- Reliable skip/retry on failing songs + working media notification

### Changed

- Prepare version 0.2.11+47

## [0.2.10] - 2026-09-16

### Fixed

- Resolve search failure and fix recommendation flow from search

## [0.2.9] - 2026-09-16

### Fixed

- Serve fresh recommendations instead of stale search results

### Changed

- Pass commit message to release script via env, not interpolation

## [0.2.8] - 2026-09-15

### Added

- Personalise the albums rail from listening rotation

## [0.2.7] - 2026-09-15

### Added

- Experience depth — stats page, dynamic accent, onboarding

## [0.2.6] - 2026-09-15

### Added

- P2 playback polish — sleep timer, real treble, quality + crossfade + cache

### Changed

- Rewrite README to match current app and pipeline

## [0.2.5] - 2026-09-15

### Added

- P1 gaps — song actions, playlist import, theme persistence, remote playlists

## [0.2.4] - 2026-09-15

### Added

- Personalised rails, album releases, hero shuffle

### Changed

- Merge branch 'main' of https://github.com/Jeswanth-009/Prism-Music

## [0.2.3] - 2026-09-15

### Added

- Full Material 3 UI revamp — clean artwork-first design

### Changed

- Fix release failing on already-existing version tag
- Merge branch 'main' of https://github.com/Jeswanth-009/Prism-Music

## [0.2.2] - 2026-09-13

### Added

- Add Charts hub, Aurora theme backdrops, and refine navigation

## [0.2.1] - 2026-09-13

### Changed

- Redesign UI with artwork-led Prism shell and immersive experiences

## [0.2.0] - 2026-09-13

### Added

- Redesign Prism Music navigation, visual system, library, search, and player

## [0.1.43] - 2026-09-13

### Fixed

- Prevent recommendation starvation and auto-advance playback on failure

## [0.1.42] - 2026-09-02

### Added

- Overhaul Similar and Discover recommendation systems

## [0.1.41] - 2026-08-26

### Added

- Modernize queue UI and fix workflow loop guard

### Changed

- Simplify workflow bot filter
- Fix workflow loop guard logic

## [0.1.40] - 2026-08-26

### Fixed

- Prevent stream loader from hanging on JioSaavn api timeouts

## [0.1.39] - 2026-08-24

### Changed

- Completely modernize and restructure the settings page

## [0.1.38] - 2026-08-24

### Fixed

- Correctly parse numeric durations from YouTube Music API

## [0.1.37] - 2026-08-24

### Fixed

- Address critical and high priority UI audit findings

## [0.1.36] - 2026-08-23

### Fixed

- Resolve 403 download error and UI glitches

## [0.1.35] - 2026-08-23

### Fixed

- Use getByName for debug signing config

## [0.1.34] - 2026-08-23

### Added

- App-wide glassmorphic UI overhaul and stable alpha signing

## [0.1.33] - 2026-08-23

### Added

- Implement dynamic CDN fallback rotation

## [0.1.32] - 2026-08-23

### Added

- Integrate JioSaavn as primary streaming backend

## [0.1.31] - 2026-08-22

### Fixed

- Prioritize unthrottled ratebypass streams for uninterrupted playback without 403

## [0.1.30] - 2026-08-22

### Fixed

- Bypass web watch page rate limits by setting requireWatchPage: false

## [0.1.29] - 2026-08-22

### Fixed

- Restore pure high-bitrate audio streaming and throttle prefetching

## [0.1.28] - 2026-08-22

### Fixed

- Select unthrottled ratebypass streams to fix ExoPlayer 403 playback error

## [0.1.27] - 2026-08-22

### Fixed

- Invalidate cache on playback 403 and enable audio fallback resolution
- Add missing import for PipedDataSource
- Switch to androidSdkless client and add Piped fallback to restore audio playback

## [0.1.26] - 2026-08-22

### Fixed

- Remove undefined 'web' YoutubeApiClient to resolve compilation error
- Update YouTube clients to bypass bot detection

## [0.1.25] - 2026-08-22

### Fixed

- Restore correct Android namespace to prevent ClassNotFoundException on startup

## [0.1.24] - 2026-08-22

### Fixed

- Set compileSdk to 36 for backward compatibility with older Flutter plugins

## [0.1.23] - 2026-08-22

### Fixed

- Pin permission_handler_android below v14 to maintain AGP 8.x compatibility

## [0.1.22] - 2026-08-22

### Fixed

- Revert to AGP 8.9.1 and Gradle 8.12.1 to fix Flutter SDK NullPointerException

## [0.1.21] - 2026-08-22

### Fixed

- Remove kotlin-android plugin because AGP 9.0+ uses built-in Kotlin

## [0.1.20] - 2026-08-22

### Fixed

- Entirely disable Android Lint globally to prevent third-party plugin crashes

## [0.1.19] - 2026-08-22

### Fixed

- Disable Android Lint on CI to prevent JVM compatibility crash

## [0.1.18] - 2026-08-22

### Fixed

- Resolve compileSdk, NDK version, and IconData final class errors

## [0.1.17] - 2026-08-22

### Fixed

- Upgrade to AGP 9.3.0 and Gradle 9.5.0

## [0.1.16] - 2026-08-22

### Fixed

- Revert AGP and Kotlin to stable versions (8.9.1 and 2.1.0)

## [0.1.15] - 2026-08-22

### Fixed

- Restore working gradle version and skip CI dependency checks

## [0.1.14] - 2026-08-22

### Fixed

- Resolve remaining CI warnings and ambiguous imports

## [0.1.13] - 2026-08-22

### Fixed

- Permanently resolve all CI analyze failures + AGP version

## [0.1.12] - 2026-08-22

### Fixed

- Resolve all CI analyze errors and Gradle version requirement

## [0.1.11] - 2026-08-22

### Fixed

- Resolve CI failures — dependency conflicts and deprecated action versions

## [0.1.10] - 2026-08-22

### Added

- Auto-versioning + song info dialog + local data fixes
- Add library stats, recently played, backups, and release versioning
- Auto-publish alpha release with guaranteed APK asset

### Fixed

- Auto-version workflow defaults to patch bump
- Add ignore battery optimizations permission for background audio
- Background audio playback stops when screen off / app backgrounded

### Changed

- Overhaul CI/CD pipeline — auto-version, conflict-free APK builds, audio service migration
- Bump pubspec version metadata to fix Android build-number parsing in CI
- Update app version and refine YouTube Music service, repository, and player page integration
- Audio and YouTube Music integration; improve player, settings, and repository layers
- Add vulnerability reporting policy

## [0.1.0] - 2026-04-06

_Initial public alpha. ([release](https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.0-build6))_

### Added
- GitHub Actions CI workflow for analyze, test, and debug APK artifact generation.
- GitHub Actions alpha release workflow for tagged prereleases with APK/AAB + checksum artifacts.
- MIT License and contribution guide for open-source readiness.
- Optional Android signed release support through GitHub Secrets.
- GitHub issue templates and pull request template for collaboration quality.
- README media placeholders, badges, feature comparison table, and roadmap table.

### Changed
- Set app version baseline to 0.1.0+6 for the next alpha build.
- Updated release workflow to auto-publish alpha prereleases on main pushes with APK always attached.

[Unreleased]: https://github.com/Jeswanth-009/Prism-Music/compare/alpha-v0.2.26-build62...HEAD
[0.1.0]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.0-build6
[0.1.10]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.10-build2
[0.1.11]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.11-build3
[0.1.12]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.12-build4
[0.1.13]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.13-build5
[0.1.14]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.14-build6
[0.1.15]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.15-build7
[0.1.16]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.16-build8
[0.1.17]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.17-build9
[0.1.18]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.18-build10
[0.1.19]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.19-build11
[0.1.20]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.20-build12
[0.1.21]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.21-build13
[0.1.22]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.22-build14
[0.1.23]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.23-build15
[0.1.24]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.24-build16
[0.1.25]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.25-build17
[0.1.26]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.26-build18
[0.1.27]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.27-build19
[0.1.28]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.28-build20
[0.1.29]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.29-build21
[0.1.30]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.30-build22
[0.1.31]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.31-build23
[0.1.32]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.32-build24
[0.1.33]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.33-build25
[0.1.34]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.34-build26
[0.1.35]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.35-build27
[0.1.36]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.36-build28
[0.1.37]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.37-build29
[0.1.38]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.38-build30
[0.1.39]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.39-build31
[0.1.40]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.40-build32
[0.1.41]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.41-build33
[0.1.42]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.42-build34
[0.1.43]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.1.43-build35
[0.2.0]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.0-build36
[0.2.1]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.1-build37
[0.2.2]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.2-build38
[0.2.3]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.3-build39
[0.2.4]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.4-build40
[0.2.5]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.5-build41
[0.2.6]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.6-build42
[0.2.7]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.7-build43
[0.2.8]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.8-build44
[0.2.9]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.9-build45
[0.2.10]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.10-build46
[0.2.11]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.11-build47
[0.2.12]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.12-build48
[0.2.13]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.13-build49
[0.2.14]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.14-build50
[0.2.15]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.15-build51
[0.2.16]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.16-build52
[0.2.17]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.17-build53
[0.2.18]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.18-build54
[0.2.20]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.20-build56
[0.2.21]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.21-build57
[0.2.22]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.22-build58
[0.2.23]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.23-build59
[0.2.24]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.24-build60
[0.2.25]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.25-build61
[0.2.26]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.26-build62
[0.2.27]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.27-build63
[0.2.28]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.28-build64
[0.2.29]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.29-build65
[0.2.30]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.30-build66
[0.2.31]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.31-build67
[0.2.32]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.32-build68
[0.2.33]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.33-build69
[0.2.34]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.34-build70
[0.2.35]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.35-build71
[0.2.36]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.36-build72
[0.2.37]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.37-build73
[0.2.38]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.38-build74
[0.2.39]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.39-build75
[0.2.40]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.40-build76
[0.2.41]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.41-build77
[0.2.42]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.42-build78
[0.2.43]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.43-build79
[0.2.44]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.44-build80
[0.2.45]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.45-build81
[0.2.46]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.46-build82
[0.2.47]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.47-build83
[0.2.48]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.48-build84
[0.2.49]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.49-build85
[0.2.50]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.50-build86
[0.2.51]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.51-build87
[0.2.52]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.52-build88
[0.2.53]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.53-build89
[0.2.54]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.54-build90
[0.2.55]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.55-build91
[0.2.56]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.56-build92
[0.2.57]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.57-build93
[0.2.58]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.58-build94
[0.2.59]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.59-build95
[0.2.60]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.60-build96
[0.2.61]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.61-build97
[0.2.62]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.62-build98
[0.2.63]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.63-build99
[0.2.64]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.64-build100
[0.2.65]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.65-build101
[0.2.66]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.66-build102
[0.2.67]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.67-build103
[0.2.68]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.68-build104
[0.2.69]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.69-build105
[0.2.70]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.70-build106
[0.2.71]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.71-build107
[0.2.72]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.72-build108
[0.2.73]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.73-build109
[0.2.74]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.74-build110
[0.2.75]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.75-build111
[0.2.76]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.76-build112
[0.2.77]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.77-build113
[0.2.78]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.78-build114
[0.2.79]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.79-build115
[0.2.80]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.80-build116
[0.2.81]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.81-build117
[0.2.82]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.82-build118
[0.2.83]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.83-build119
[0.2.84]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.84-build120
[0.2.85]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.85-build121
[0.2.86]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.86-build122
[0.2.87]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.87-build123
[0.2.88]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.88-build124
[0.2.89]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.89-build125
[0.2.90]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.90-build126
[0.2.91]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.91-build127
[0.2.92]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.92-build128
[0.2.93]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.93-build129
[0.2.94]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.94-build130
[0.2.95]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.95-build131
[0.2.96]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v0.2.96-build132
[1.0.0]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v1.0.0-build133
[1.0.1]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v1.0.1-build134
[1.0.2]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v1.0.2-build135
[1.0.3]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v1.0.3-build136
[1.0.4]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v1.0.4-build137
[1.0.5]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/alpha-v1.0.5-build138
[1.0.6]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.0.6
[1.0.7]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.0.7
[1.0.8]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.0.8
[1.0.9]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.0.9
[1.0.10]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.0.10
[1.0.11]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.0.11
[1.0.12]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.0.12
[1.0.13]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.0.13
[1.0.14]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.0.14
[1.1.0]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.0
[1.1.1]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.1
[1.1.2]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.2
[1.1.3]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.3
[1.1.4]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.4
[1.1.5]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.5
[1.1.7]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.7
[1.1.8]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.8
[1.1.9]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.9
[1.1.10]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.10
[1.1.11]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.11
[1.1.12]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.12
[1.1.13]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.13
[1.1.14]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.14
[1.1.15]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.15
[1.1.16]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.16
[1.1.17]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.17
[1.1.18]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.18
[1.1.19]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.19
[1.1.20]: https://github.com/Jeswanth-009/Prism-Music/releases/tag/v1.1.20
