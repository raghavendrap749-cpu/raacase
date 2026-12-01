## Semantic version bump

Before merging to `main`, add exactly one label in the `semver` scope:

- `semver::major` — breaking or incompatible change
- `semver::minor` — backward-compatible feature
- `semver::patch` — backward-compatible fix

The main pipeline calculates the next version from the latest Git version tag,
creates that tag, and publishes both Docker images with the version. If this MR
does not need a production release, do not merge it to `main` without an
approved version bump.
