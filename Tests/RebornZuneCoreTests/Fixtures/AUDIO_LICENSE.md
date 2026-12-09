# Audio fixtures — license

## `silence.m4a`

- **Content:** 5.000 seconds of pure digital silence (AAC LC, 44.1 kHz mono,
  ~64 kbps), synthesized with `AVAssetWriter` from zero-valued samples.
- **License:** Public domain. Pure silence is not a copyrightable work of
  authorship.
- **Used for:** `PlaybackEngineTests`, which need a real `AVPlayerItem` to open.
