---
name: build-with-docker
description: "rt600 firmware builds go through build.sh --docker; unit tests are built natively (build.sh --unittests), by design"
metadata:
  node_type: memory
  type: feedback
  originSessionId: f928b3bd-4768-4fa4-9f40-fcc971aed3d3
  modified: 2026-12-01T10:51:32.593Z
---

Firmware builds in the rt600 repo must use `rt600/build.sh --docker`, never a native firmware build. Unit tests are the exception: `rt600/build.sh --unittests` builds them natively on the host by design, and `--docker` is intentionally ignored there. This also applies to subagents: put it in their brief.

**Why:** the user said so explicitly (2026-12-01): first "use build.sh --docker", then "the unit tests shouldn't be built in docker, that's by design".
**How to apply:** firmware build → `build.sh --docker`; unit tests → `build.sh --unittests` (native). Don't report `--unittests` ignoring `--docker` as a bug.
