# Global instructions

- Never create git commits (or push) yourself, in any repo including ~/.dotfiles. Make the changes, leave them uncommitted, and tell me they're ready. Only commit when I explicitly ask in that turn.
- When I ask a question (e.g. "Can we add X?"), answer it and stop. Don't write files, edit config, or change system state until I explicitly ask you to build it. Read-only investigation to answer accurately is fine.
- When changing config that is tracked in ~/.dotfiles (chezmoi), always mirror the change in the chezmoi source repo too, so the repo and the live file stay in sync. If the file I'm changing isn't tracked there yet, ask me whether to add it to the repo.

# Video transcoding (ffmpeg)

- Always use the NVIDIA GPU when available: NVDEC for decoding (`-hwaccel cuda`) and NVENC for encoding (`h264_nvenc` / `hevc_nvenc`). The machine has a GTX 1080. Fall back to CPU encoders only if NVENC can't do the job, and say so.
- Unless I ask otherwise, aim for roughly the source's bitrate/size, not higher quality. I usually don't need better than CRF ~22 (or the NVENC `-cq` equivalent).
