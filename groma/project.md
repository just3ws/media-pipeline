---
type: Groma Project
title: Media Pipeline Architecture
groma:
  profile: architecture
description: Architecture notes for the local-first media intake and publication system.
---

The system accepts operator-curated recordings, verifies and hydrates sources, transcribes and enriches media, and coordinates YouTube delivery and archival. It is implemented primarily as a Rails application with Solid Queue and integrations to Google Drive File Provider, ztranscribe, YouTube, and a canonical site. See docs/architecture.md and docs/workflow-map.md for the full application topology. Groma currently maps only the browser JavaScript/PWA source because no Ruby scanner is configured.
