---
name: build-install
description: Change Espresso, check it and install it on this Mac - build, self-test, look at the menu without switching the displays off, install into /Applications, verify that it keeps the Mac awake. Use after any change to Sources/, support/ or design/logo/.
---

# Change, check, install

1. Change the code. New rule in `AwakeKeeper`: add a line to `SelfTest.swift` first.
2. `scripts/build-app.sh` — every line `ok`, then "all passed", no compiler warning.
3. Menu changed? Look at it (docs/testing.md, "the menu"): with and without `--minutes`, long German texts not cut off.
4. Commit.
5. `scripts/install-local.sh` replaces the running app; mode and period survive.
6. Verify: `pmset -g assertions | grep Espresso` shows "Mac bleibt wach" when active; the last lines of
   `~/Library/Logs/Espresso.log` say "keeping awake".
7. Bring docs/ in line, commit, push.

This build is signed but not notarised: for this Mac only. For others use the skill `release`.
