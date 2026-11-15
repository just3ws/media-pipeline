---
type: C4 System
title: Media Publication Pipeline
status: stable
groma:
  id: media-pipeline
description: Moves recordings from controlled intake through enrichment, publication, archival, and site synchronization.
---

A local-first Rails application that coordinates recording intake, on-demand source hydration, ztranscribe enrichment, YouTube publication, archival, and related site synchronization. Solid Queue runs the lifecycle work; the cockpit and CLI support operator review and recovery. The current Groma source map covers only the browser JavaScript and PWA files. The core Ruby application, database, background jobs, integrations, and storage flow are not represented because this project has only the JavaScript scanner enabled.
