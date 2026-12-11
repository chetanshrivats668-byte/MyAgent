# Mybot

Mybot is a Flutter AI assistant with chat personas, web research, image and file tools, voice features, projects, reminders, and scheduled automations. The default theme is light; dark and system themes are also available. Video generation and video-file analysis are not supported.

## Requirements

- Flutter 3.44.4 and Dart 3.12.2 (the current project toolchain; see `pubspec.yaml`)
- Internet access for the AI gateway, search, and image services
- Android is the primary target. The repository also contains Flutter platform projects for iOS, macOS, Linux, Windows, and web; plugin and feature availability varies by platform.

## Run

```bash
flutter pub get
flutter run
```

For AI chat and other model-backed features, add the Gateway API key in the app's Settings. The configured backend requires this key; provider credentials are not embedded in the Dart source. Optional integrations can be configured in Settings:

- Tavily key for Tavily web search; DuckDuckGo works without a key.
- Pollinations key for its authenticated image-generation endpoint; the public image endpoint is used by default.
- Groq Whisper key for audio-file transcription. On-device speech recognition for the microphone does not use this key.
- Gmail address and App Password for automatic SMTP email.
- A SearXNG instance URL when using SearXNG search.

## Features

### Chat and research

- Eight personas: Study Helper, Coder, Researcher, Business Master, Device Agent, Writer, Translator, and Creative.
- Selectable chat models, image-aware model routing, reasoning effort, custom instructions, and automatic live search.
- Web search providers: DuckDuckGo by default, with optional Tavily and configurable SearXNG. Search results are shown as links in chat.
- Research commands include `/search`, `/deep`, `/news`, `/x`, `/factcheck`, and `/multi`.
- Long-term memory, reminders, project notes, and conversation history are stored locally with Hive.

### Images, files, and exports

- Generate images with Pollinations; edit, replace backgrounds, or create image variations. Images can also be attached for vision analysis.
- Attach images, PDF and office documents, text/Markdown, spreadsheets, source code, web files, ZIP archives, and audio files for analysis. Video formats are deliberately rejected.
- PDF text extraction, spreadsheet/document text extraction, code and archive reading, and audio transcription are handled by the file intake service.
- Generate and share files such as text, PDF reports, PowerPoint presentations, HTML, and CSV spreadsheets. HTML, CSV, and slide decks have in-app previews.
- Export and share chat content; save generated results into projects.

### Voice and device actions

- Microphone input uses the device's speech-recognition service; text-to-speech uses the device's installed voices. Language, voice, rate, and pitch can be configured.
- Optional hands-free chat combines speech input and spoken responses.
- Device tools include flashlight, battery and device information, Bluetooth-related actions, hotspot controls, and opening system connectivity controls. Availability depends on platform and OS permissions; restricted settings may open a system panel instead of changing directly.
- Contact-based calling searches contacts and opens the phone dialer for confirmation. The app does not place calls directly.

### Plugins, reminders, and jobs

- Built-in tools cover web search, image generation, slide and spreadsheet building, file analysis, memory, reminders, notifications, calendar files, email, the dialer, and device actions.
- Tool auto-run is controlled per plugin. Side-effecting actions such as automatic email require explicit user consent; manual email opens the user's mail app.
- Create one-time, daily, or repeating automation jobs with `/job`; review them with `/jobs`. Reminders can be scheduled with `/remind`.
- Android background jobs use WorkManager with a 15-minute minimum interval. The operating system may defer work due to battery or background-execution limits; iOS background execution is OS-controlled.

### Chat commands

Common commands include:

```text
/search /deep /news /x /factcheck /multi /plan /tool
/image /edit /bg /img2img /file /pdf /report /ppt /html /sheet
/translate /write /rewrite /summarize /explain /math /joke
/remember /forget /skill /remind /job /jobs /plugin
/canvas /terminal /skills /reminders /teammates /share /export
```

Some image and file tasks can also be requested in natural language.

## Project structure

```text
lib/
  config/     API/model registry, app settings, and themes
  models/     personas, messages, conversations, projects, and search results
  screens/    home, chat, history, projects, settings, jobs, reminders,
              skills, canvas, terminal, login, splash, and previews
  services/   AI gateway, search, files, voice, storage, plugins,
              projects, reminders, jobs, exports, and device integrations
  widgets/    shared chat, persona, code, image, and status widgets
test/         unit and widget tests
assets/       app assets
android/, ios/, macos/, linux/, windows/, web/
              Flutter platform projects
```

Key implementation files:

- `lib/config/api_config.dart` - backend endpoint, model choices, and per-feature model registry.
- `lib/services/nvidia_service.dart` - chat and vision requests through the configured AI gateway.
- `lib/services/plugin_service.dart` - built-in tool registry and per-tool auto-run consent.
- `lib/services/file_intake_service.dart` - supported file types and text extraction.
- `lib/services/storage_service.dart` - local Hive-backed app data.
- `lib/screens/chat_screen.dart` - chat flow and slash-command routing.

## Checks

```bash
dart format .
flutter analyze
flutter test
flutter build apk --debug
```

## Privacy and security

Chat history, settings, projects, and saved app data are stored on the device unless you share or export them. Model prompts are sent to the configured AI gateway; search queries go to the selected search provider; image prompts go to Pollinations; audio files go to Groq when remote transcription is used. Review those providers' policies before sending sensitive content.

The local unlock screen is only a convenience gate; it is not account authentication or encryption. API keys saved in Settings are kept in local app storage. Do not treat either the unlock screen or local storage as a secure vault.
