# Transcribe

A small macOS app that transcribes audio files on-device and plays them back with the spoken word highlighted. App version of [swift-transcribe](https://github.com/cprecioso/swift-transcribe).

- Click a word to jump to it. Space plays and pauses.
- Change a file's language from the dropdown in its window, or the default one in Settings.
- Export the transcript as plain text or SRT.

Requires macOS 26 and Xcode 27 or later (the project uses its JSON format). Open `Transcribe.xcodeproj` and run. Language models are downloaded on first use.

## Development

Tools are managed with [mise](https://mise.jdx.dev).

- `mise run test` runs the unit tests.
- `mise run beta` sends a build to TestFlight. CI does this on every push to `main`.

[release-please](https://github.com/googleapis/release-please) keeps a release PR open with the next version, based on [Conventional Commits](https://www.conventionalcommits.org).
