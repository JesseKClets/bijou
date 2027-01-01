# Bijou

A media app for Apple TV, and later iPhone. Early work in progress: it shows titles and plays direct links from the add-ons you add. It does not play torrents, and it does not remember where you were yet.

Bijou ships with no stream sources.

- **Install:** download `Bijou-tvOS.ipa` from [Releases](../../releases). It is unsigned, so sign it yourself, for example with [atvloadly](https://github.com/bitxeno/atvloadly). Needs tvOS 17.4 or newer.
- **Add-ons:** go to Settings > Add-ons and scan the QR code with your phone. The link travels over your home network without encryption (plain HTTP), from your phone straight to the Apple TV. It can contain a key, so only do this on a network you trust. The Apple TV keeps it in the Keychain.
- **Plan:** [PLAN.md](PLAN.md)
- **License:** [GPL-3.0](LICENSE). Playback by [AetherEngine](https://github.com/superuser404notfound/AetherEngine) (LGPL-3.0) and FFmpeg (LGPL-2.1). All license texts are in the app under Licenses.
