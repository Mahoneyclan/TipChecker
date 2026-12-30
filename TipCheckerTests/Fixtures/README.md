# Test fixtures

Made-up API responses replayed by `StubURLProtocol`, so tests never call the
network.

| Files | Source |
|---|---|
| `puntersedge-*.json` | Made-up samples with the same shape as the live Punters Edge feed. They started as trimmed live captures (2026-10-23 and 2026-11-02, `Scripts/capture_puntersedge_samples.sh`); on 2026-12-06 every horse, jockey and trainer name, race name, id and link was replaced with an invented one and every price was scaled by 1.1, so no recorded data from the feed is republished. Venues, dates and the feed's quirks are kept: barriers sent as strings, a null `race_name` and `distance_m`, and a last race in `puntersedge-results.json` with `race_id` set to null. |

Never add a credential, token, personal detail or recorded feed data to a fixture.
