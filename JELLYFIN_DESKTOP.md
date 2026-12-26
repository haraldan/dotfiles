# Jellyfin Desktop settings

Reference only: Jellyfin Desktop keeps its settings in a per-machine profile it rewrites itself
(Linux: ~/.local/share/jellyfin-desktop/profiles/<id>/jellyfin-desktop.conf), so they are entered
by hand in the client's settings, on Linux and Windows alike. Repo only: listed in .chezmoiignore,
never deployed.

## Speech-friendly stereo downmix

Jellyfin Desktop direct-plays through its built-in mpv, so the client downmixes surround audio, not
the server. The server's "Stereo Downmix Algorithm" only applies when it transcodes.

Settings → Client Settings:

- **Audio → Normalize:** off. On, mpv rescales the mix so no output exceeds 1, which cancels the
  dialogue boost.
- **Manual MPV Configuration:**

  ```
  audio-swresample-o="center_mix_level=2,surround_mix_level=0.6"
  ```

Resulting gains, relative to the source (measured with mpv 0.42 / FFmpeg 9.1):

| channel                    | gain    |
| -------------------------- | ------- |
| Front L/R                  | 1.0     |
| Centre (dialogue)          | 2.0     |
| Surrounds (side and back)  | 0.6     |
| LFE                        | dropped |

- Close to the server's NightmodeDialogue with a 2× downmix boost (front 0.6, centre 2.0,
  surround 0.6), except front L/R stays at 1.0.
- Don't add `rematrix_volume`: it scales everything that passes through the resampler, including
  stereo and mono tracks that are only resampled or format-converted, not downmixed.
- Without `rematrix_volume`, stereo and mono play unchanged. Normalize off means loud downmixed
  scenes can clip, as on the server.
- The client's own default is `surround_mix_level=1` (surrounds as loud as the fronts). The manual
  setting is applied after it and again at each playback start.

Check: the client log (profiles/<id>/logs/jellyfin-desktop.log) should show
`Set property: audio-swresample-o="center_mix_level=2,surround_mix_level=0.6" -> 1`,
`audio-normalize-downmix="no"` and, when downmixing, `swresample: Remix: 5.1(side) -> stereo`.
