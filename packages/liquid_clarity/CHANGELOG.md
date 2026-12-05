# Changelog

## 0.1.0

- Initial release: Microsoft Clarity session replay for liquid.
  - `LiquidClarity` starts Clarity only once `ConsentCategory.sessionReplay`
    is granted, pauses it on revocation, and resumes it on a new grant.
  - `ClaritySink` labels recordings with liquid screens, events and
    (optionally) users, and forwards nothing while recording is inactive.
  - `ClarityUserIdPolicy` sends no user id by default; `hashed` sends a salted
    SHA-256 and `raw` sends the id unchanged.
  - `ClarityMessageMapper` strips ids, query strings and emails from screen
    names, forwards only allowlisted traits, and never sends event properties.
  - `ClarityRouteObserver` pauses recording while a sensitive page is shown.
  - Re-exports `ClarityConfig`, `ClarityMask`, `ClarityUnmask` and `LogLevel`.
- Requires the `liquid_analytics` release that adds
  `ConsentCategory.sessionReplay`.
