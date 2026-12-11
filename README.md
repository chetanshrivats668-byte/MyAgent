# Mybot — Personal Flutter AI Assistant

Light theme by default, dark theme via toggle. Same layout, palette swap.

Video generation is intentionally excluded (no video models, deps, or UI).

## Requirements
- Flutter 3.44.4, Dart 3.12.2
- Android with Internet

## Install
```bash
cd mybot
flutter pub get
flutter run
```

## Models per feature (`lib/config/api_config.dart`)
Every feature has an explicit model in `featureModels`:
- Chat/reasoning/math/science/explain: `nvidia/nemotron-3-nano-omni-30b-a3b-reasoning`
- Coding/code-file: `nvidia/nemotron-3-ultra-550b-a55b` (+ `codestral-latest`, `qwen/qwen3.8-27b` failover)
- Writing/summarize/rewrite/canvas/fileGen: same nano reasoning model (registry alias)
- Translation/humor/styles: same nano model (registry alias)
- Research/deep/fact-check/follow-up/multi-agent/news/x-posts/planner/tools/memory: same nano model
- Vision/photo/diagram/visualQA: `meta/muse-glimmer-30b`
- Image gen/edit/bg/img2img: `flux.2-klein-4b` via Pollinations Flux URL
- STT/TTS: on-device `speech_to_text` / `flutter_tts`
- Audio transcription: Groq `whisper-large-v3-turbo`
- Optional Grok Bot hook: `xaiApiKey` + `grok-4` (empty by default; teammates work without it)

Endpoints: NVIDIA chat, Groq, Mistral, Gemini, Tavily, SearXNG, Groq Whisper.

## Search + research
- DuckDuckGo (default) + Tavily + SearXNG with fallback chain.
- `/search`, `/deep` (multi-round), `/news`, `/x` (site:x.com), `/factcheck`, `/multi` (3-agent fan-out).
- Follow-up question chips after every answer. Sources persisted + clickable.

## Features (all except video)
- 8 personas: Study, Coder, Researcher, Business, Device, Writer, Translator, Creative.
- Reasoning effort (low/medium/high), creativity slider, custom instructions, long-term memory (`/remember`, `/forget`).
- Images: `/image`, `/edit`, `/bg`, `/img2img`. Gallery + live camera vision. Diagram/chart-aware prompts.
- Voice: mic STT, per-message TTS, auto-speak, hands-free loop (mic auto-send + auto-read + camera vision), multiple voices (name/locale), language/rate/pitch sliders. iOS mic/camera/speech keys added.
- Files: attach via path dialog (PDF/TXT/MD/CSV/XLSX/code/MP3/WAV/M4A/JSON). PDF printable-string extraction, xlsx sharedStrings extraction, csv preview, code read, audio via Whisper, long-doc map-reduce chunking. `/file <name> <content>` generation + share.
- Canvas screen (rewrite/expand/shorten/summarize/polish + PDF/share). Terminal screen (sandboxed echo/date/calc/open/clear; no system shell). Skills (`/skill save/list`, `/<skill>` reuse + Skills screen). Reminders (`/remind in 10m|at 21:30`, Reminders screen, auto-fire on launch).
- Agents: `/plan` (decompose + approval + stepwise run), `/tool` (LLM TOOL lines + approval for web_search/deep/fact-check/image/pdf/file/email/calendar/dialer/memory/remind), email `mailto:`, calendar `.ics`, dialer `tel:` prefill-only, browser open.
- Sharing: text share, PDF, JSON export. Cross-device sync via `/export` JSON + file-attach import. Context transfer parses mybot/ChatGPT/Claude exports. History: search/pin/rename/fork-branch/JSON/share/delete.
- Teammates: `/teammates` (persistent + memory; Grok backend optional via `xaiApiKey`).

## Commands
`/report /flashcard /flowchart /pdf /image /ppt /html /sheet /plugin /job /jobs /edit /bg /img2img /search /deep /news /x /factcheck /multi /plan /tool /translate /write /rewrite /summarize /explain /joke /math /remember /forget /skill /remind /file /email /calendar /share /export /canvas /terminal /skills /reminders /teammates`

## Autonomy: plugins + jobs + background
- **Plugins** (`lib/services/plugin_service.dart`): 12 built-ins — web_search, generate_image, build_pptx, build_sheet, send_email (auto SMTP), compose_email (manual), open_dialer, remember, remind, notify, create_event, analyze_file. **Adding one = one class + one line in `PluginService.all()`** — the LLM router learns it automatically via `describeForLLM()`.
- **Auto email**: Settings → Gmail address + App Password (Google → 2-Step Verification → App passwords). Then `/plugin auto send_email on` and mail sends with zero taps — including from jobs. Without credentials it tells you how to configure (or use `/email` for one-tap manual send).
- **Jobs** (`/job <plugin> | key=value | in 10m|at 21:30|daily 09:00|every 30m`, `/jobs` screen): persistent schedules with run logs. Example: `/job send_email | to=boss@x.com subject=Standup body=Done X | daily 09:00` — builds nothing, just sends. `/job build_pptx | topic=Weekly review | every 7d` — wait, `every` supports m/h only; daily/once cover the rest.
- **Background**: Workmanager every 15 min (Android, needs internet; Doze/battery-saver apply) + catch-up on launch + notifications for every run. iOS background is opportunistic (~30s, OS-decided).
- **Completion notifications**: every scheduled job notifies with its result; reminders notify when they fire; long chat tasks (image, edit, PPTX, HTML, sheet, plan, tools, research) notify if they finish while the app is backgrounded. `AppState` lifecycle tracking suppresses them in foreground. Android 13+ permission is requested at startup and on first job schedule.
- **Full device control** (Android; 7 new plugins: `device_rename`, `hotspot`, `internet_status`, `flashlight`, `battery`, `device_info`, `bluetooth`): "rename my device to X" (Bluetooth name), "turn on hotspot" (local-only + shows SSID/password), "turn off wifi" (opens system Internet panel — OS blocks direct toggles), "flashlight on", "battery percentage", "phone model". System-visible changes ask once; read-only queries run instantly. Honest limits: Settings device-name, internet-sharing hotspot, and Wi-Fi/data toggles have no public API — the bot says so and does the closest real action.
- **Phone OFF truth**: nothing on-device can run with power off. For that you need a tiny server that replays jobs: it reads the same job JSON (`exportJson`-style), runs the same plugin semantics (python: smtplib for mail, python-pptx for decks), and pushes results via FCM. The `JobService` log format (`ISO [name] ok/fail: message`) is designed to be server-compatible. Server code is not included — say the word and it's the next build.

## New in this update (Grok-style UX)
1. **Grok-style UI**: animated blob splash, blob sign-in, homepage with agent blobs + recents + projects, pill chat header with back + monitor icon, gray/black bubbles.
2. **Confident tone**: every persona + helper answers straight, direct, no hedging or apologies.
3. **New tab per personality**: tapping any agent (home or drawer) opens a fresh chat tab.
4. **Projects**: `+` on homepage/drawer/Projects screen creates projects.
5. **Long-press save**: long-press any AI output (image, code, file, ppt, excel…) to save it into a project.
6. **Universal files, model-gated**: img, pdf, txt, md, html, js, css, zip, ppt/pptx, xls/xlsx, csv, code, mp3/wav/m4a/ogg/flac — each mapped to a model in `featureModels`. Video (mp4/mov/…) is blocked: no video model by design.
7. **Startup animation**: floating-blob splash with fade/slide (always plays on launch).
8. **Study Helper**: Class 1–12 (all boards), college, JEE/NEET/UPSC — level auto-detected.
9. **Contact calling**: "call mom" / "phone Rahul Sharma" searches phone contacts, confirms, then dials (`flutter_contacts` + `READ_CONTACTS`).
- **Code blocks**: fenced code renders as a dark editor card (`#1E1E1E`, `lib/widgets/code_block.dart`) with syntax highlighting (red tags/keywords, green strings/attrs, orange functions, blue links), language label, and horizontal scroll. Inline code keeps bubble styling.
- **Image loading**: generated/edited images show the "Creating image" dot-matrix animation (`ImageGenAnimation`: diagonal blue reveal + shimmer + % pill) until bytes arrive.
- **Thinking indicator**: a `Thinking...` bubble with animated dots (`ThinkingBubble`) sits at the end of the chat while any response generates, and vanishes when the reply lands.
- **Voice**: every persona shares the natural human-like base (`_humanBase` in `agent_persona.dart`): warm/expressive tone, energy mirroring, 1–4 earned emojis, mobile-friendly formatting, honesty-first (correctness over confidence, no invented facts/actions). Helper commands (`/write`, `/translate`, …) use the same voice.
- **Artifact previews**: PPTX opens a swipeable slide preview, HTML opens a live in-app WebView, CSV opens a table — each with title bar, Share button, and tap-for-fullscreen (`PreviewScreen`). "Everything works right now, no setup."
- **Real file builders**: "make a pptx on…" builds a valid 16:9 `.pptx` (`PptxService`, opens in PowerPoint/Slides); "make an html page…" builds + previews + shares a page; "make an excel sheet…" builds CSV; image triggers broadened (`make/draw/create/generate image|picture|logo|poster`). Personas now list file powers and never refuse file generation (video still unsupported).

## Permissions
INTERNET, RECORD_AUDIO, CAMERA, READ_MEDIA_IMAGES/VIDEO/AUDIO, POST_NOTIFICATIONS, READ_CONTACTS. No CALL permission — dialer only.

## Tests / build
```bash
flutter pub get
dart format .
flutter analyze
flutter test
flutter build apk --debug
```
16 tests: personas, models registry (no video), tools, files, reminders, export/import, live AI + image.

## Security + privacy limits
- Embedded keys extractable from APK. Personal testing only.
- Never log keys. Access code is a local gate, not encryption.
- Prompts go to NVIDIA/Groq/Mistral/search providers; they may retain per policies.
