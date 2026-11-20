---
name: media-pipeline-auditor
description: Audits sync drift between local SQLite assets and YouTube Data API v3, extracts and maps ISO 6709 EXIF geolocation tracks, verifies schema parity, and monitors telemetry metrics.
---

# Media Pipeline Auditor

The `media-pipeline-auditor` verifies synchronization accuracy, historical recording locations, and data integrity across the `media-pipeline` catalog.

## Verification Checklist

1. **Remote Sync State Validation**:
   - Compares local SQLite metadata against live YouTube API response:
     - `title_drift`: Title differs from live YouTube snippet.
     - `description_drift`: Description differs from live YouTube snippet.
     - `privacy_drift`: Local privacy does not match remote privacy.
     - `remote_missing`: Video ID not found on YouTube.
   - Run verification via CLI:
     ```bash
     bin/rails runner "MediaAsset.find_each { |a| SyncValidatorService.validate_asset(a) }"
     ```
   - Or click **Validate Sync** on any asset page (`/media_assets/<id>`).

2. **EXIF & Geolocation Metadata Audits**:
   - Inspects ISO 6709 location coordinates parsed from QuickTime/MP4 `location` boxes.
   - Verifies latitude, longitude, and altitude values:
     ```bash
     bin/rails runner "puts MediaAsset.where.not(latitude: nil).pluck(:id, :title, :latitude, :longitude)"
     ```
   - Correlates recording timestamps (`recorded_at`) against personal timeline logs.

3. **Telemetry & Log Inspection**:
   - Monitor OpenTelemetry traces in Jaeger: `http://127.0.0.1:16686`
   - Monitor structured JSON logs in OpenObserve: `http://127.0.0.1:5080`
   - Monitor Ahoy visits and events cross-correlated with `trace_id` and `span_id`.

4. **Database Performance & N+1 Audits**:
   - Inspect query execution in Bullet logs: `log/bullet.log`
   - Inspect index recommendations and query statistics in PgHero: `https://media-pipeline.localhost/pghero`

## Weighted duplicates and blockage overrides

Audit duplicate evidence from catalog to stored metadata, filesystem, media metadata, and budgeted SHA-256; record evidence weights and distinguish same-media confidence from byte identity. `mp blockages --json` classifies active reasons and remediation without transcript excerpts, GPS values, or source paths. A per-asset transcript or paired no-audio/transcript exception is valid only when it is the sole active blocker and must have a rationale and audit event. Editorial/rights, title, identity, cancellation, and uncertain-upload holds are not bypassable. See `docs/duplicate-evidence-and-blockages.md`.
