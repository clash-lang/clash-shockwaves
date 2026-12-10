
# GIT setup
Development happens on `main`. From here, major releases branch off.
Development branches are squashed when merging to `main`.

# Releasing
Check whether all changes have been merged!

## Major version
Create a major version branch from `main`, called `<X>.<Y>`.
Continue with a minor release.

## Minor version
Create a branch `release/<X>.<Y>.<Z>` off of `<X>.<Y>`.
- Update the version numbers:
    - `clash-shockwaves/clash-shockwaves.cabal`
    - `surfer-shockwaves/Cargo.toml`
    - `surfer-shockwaves/VERSION`
    - `flake.nix`
    - `.github/workflows/haskell-release-build.yml` (in the nix cache section)
- In a single, separate commit, aggregate the changelog entries.
- Create a PR to `<X>.<Y>`. Wait for the checks to pass, then merge.
- Create an official release on `<X>.<Y>` with tag `v<X>.<Y>.<Z>`. This triggers the
  release CI.
- Upload the artefact that is created to Stackage.
- On `main`, create `changelog/<X>.<Y>.<Z>` and cherry pick the changelog commit.
  Create a PR to `main` and merge it.

# Backporting fixes
Cherry-pick bugfix commits into the version branch. Do a minor release.

