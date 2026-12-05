---
name: skip-linkhandler-tests
description: "Skip the slow rt600 link handler unit tests (all in the dsp_tests executable) only when the work doesn't touch link handler areas; run them when it does. Applies to subagent briefs too"
metadata:
  node_type: memory
  type: feedback
  originSessionId: f928b3bd-4768-4fa4-9f40-fcc971aed3d3
  modified: 2026-12-01T11:29:57.656Z
---

The rt600 link handler tests take very long. They all live in the `dsp_tests` executable (built from test_studio/sedac/opus_linkhandler.cpp plus the data channel emulation tests). ctest names do NOT all contain "linkhandler" (opus ones are e.g. `test_max_link_density_eu`, `test_arm_and_hifi_opus_*`), so `ctest -E linkhandler` does not work.

To skip them, after `build.sh --unittests` run the other executables directly from their build dirs (the PDC tests need their .bin files in the cwd):
`cd rt600/unittests/build/common/unittests && ./arm_tests` and `cd rt600/unittests/build/mt && ./mt_tests`.

Skip them only when the change doesn't touch link handler areas (the link handlers or code they use). When it does, run them (`ctest` in rt600/unittests/build). Put this rule in any subagent brief that may run tests.

**Why:** the user said (2026-12-01) they take forever and should only be skipped if we don't work on the relevant areas; they then corrected a wrong `-E linkhandler` filter.
**How to apply:** check whether the diff touches link handler code or its dependencies; if unsure, ask or run them. See [[build-with-docker]] for how tests are built.
