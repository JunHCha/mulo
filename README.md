# Mulo

*English · [한국어](README.ko.md)*

A macOS menu bar app that routes **only your browser's audio** to spare playback
channels on an audio interface, leaving the system default output untouched.

Say your interface has channels 1-2 going to your monitors and channels 3-4 sitting
unused. Mulo sends Safari's audio to 3-4 while Slack, Music, and everything else keep
playing through 1-2. It covers the one thing many people buy
[Loopback](https://rogueamoeba.com/loopback/) ($99) for.

- **No virtual audio driver, no kernel extension, no admin password.** Nothing to
  install besides the app itself.
- Built on the Core Audio **Process Tap** API (macOS 14.4+; this project targets 15+).
- Per-browser channel assignment — Safari to 3-4, Chrome to 5-6.

Tested with a Topping E-series interface.

## Usage

```bash
./build.sh --run
```

1. Click the waveform icon in the menu bar.
2. Pick your interface under **출력 장치** (output device). A multichannel USB
   interface is selected automatically on first launch.
3. Toggle Safari or Chrome on and choose a channel pair such as `3-4`.
4. Approve the **Screen & System Audio Recording** prompt on first activation.
   If you dismissed it: System Settings → Privacy & Security → Screen & System
   Audio Recording.

Turning off `기본 출력 음소거` (mute original) plays the browser on both the default
output and the chosen channels at once, which is useful for monitoring.

Routing recovers on its own when you quit and reopen a browser, open new tabs, or
unplug and reconnect the interface.

> The user interface is currently Korean-only.

## How it works

1. Browsers don't play audio from their main process — Safari plays through
   `com.apple.WebKit.GPU` and Chrome through `com.google.Chrome.helper`. Mulo finds
   these helpers by bundle ID prefix in the Core Audio process list.
2. `CATapDescription(stereoMixdownOfProcesses:)` plus `AudioHardwareCreateProcessTap`
   captures just those processes. With `mutedWhenTapped`, the audio stops coming out
   of the default output, so it moves rather than duplicates.
3. A private **non-stacked** aggregate device wraps the target output and includes
   the tap. Its IOProc callback copies the tap's stereo frames onto the chosen
   channel pair and leaves every other channel silent, so the interface's main output
   is unaffected. Stacking would collapse a multichannel device down to a single
   stereo pair, which is why non-stacked matters.
4. Hardware input streams on the aggregate are marked unused through
   `kAudioDevicePropertyIOProcStreamUsage`. Without this, wrapping a duplex interface
   makes macOS treat it as microphone use and prompt for permission.

See [docs/domain/architecture.md](docs/domain/architecture.md) and
[ADR-001](docs/domain/decisions/001-core-audio-process-tap.md) for the full design.

## Development

```bash
swift build        # build
swift test         # unit tests (channel mixing, bundle matching)
./build.sh         # produce build/Mulo.app, ad-hoc signed
```

`swift run` will not work. The Process Tap API needs an `Info.plist` with
`NSAudioCaptureUsageDescription` and a code signature, so the app has to be built as
a bundle. See [docs/domain/build-test.md](docs/domain/build-test.md).

The audio logic lives in `MuloCore` and has no SwiftUI dependency. Sample-copy math
is isolated in `ChannelMixer` as pure functions so it can be tested without hardware.

## Known limitations

- Safari matching covers all `com.apple.WebKit.*` helpers, so audio from other
  WebKit-based apps may be routed along with it.
- Sample rate changes on the device are not handled automatically. Toggle the rule
  off and on to rebuild.

## Prior art

- [insidegui/AudioCap](https://github.com/insidegui/AudioCap) (BSD-2) — the reference
  implementation for this API. Process tap setup code is adapted from it; see
  [ThirdPartyLicenses.md](ThirdPartyLicenses.md).
- [ronitsingh10/FineTune](https://github.com/ronitsingh10/FineTune) (GPL-3) — studied
  for its multichannel routing approach. No code was copied; see
  [ADR-002](docs/domain/decisions/002-gpl-reference-boundary.md) for where that line
  was drawn.

## License

[MIT](LICENSE). Code adapted from AudioCap remains under BSD-2 and its notice must be
retained ([ThirdPartyLicenses.md](ThirdPartyLicenses.md)).
