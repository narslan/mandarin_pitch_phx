# MandarinPitchPhx

MandarinPitchPhx is a Phoenix LiveView application for vocal pitch extraction and Mandarin tone contour visualization.
It extracts fundamental frequency (F0) contours from live microphone capture or `.mp3` audio files using [mandarin_pitch](https://github.com/narslan/mandarin_pitch) (aubio NIFs) and renders real-time charts with [blendend](https://github.com/narslan/blendend) (Blend2D).

## Related Projects

- [Fèngmò (凤墨 / 鳳墨)](https://github.com/narslan/fengmo) — A companion local-first Mandarin dictionary and calligraphy studio built with Elixir, Phoenix LiveView, and `blendend`. While MandarinPitchPhx focuses on Mandarin tone pronunciation, Fèngmò renders stroke-by-stroke character cards, radical decomposition, native audio playback, and dictionary definitions.
- [blendend](https://github.com/narslan/blendend) — Elixir NIF bindings for the Blend2D 2D vector graphics engine.

## Prerequisites

- Elixir (`~> 1.18`)

## Installation

```sh
git clone https://github.com/narslan/mandarin_pitch_phx.git
cd mandarin_pitch_phx
mix setup
mix phx.server
# Open http://localhost:4000 in your browser
```

<p align="center">
  <img src="docs/images/screen.png" alt="Running instance of the project" width="700">
</p>
