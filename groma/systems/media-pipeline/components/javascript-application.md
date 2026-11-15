---
type: C4 Component
title: Browser Application Entry Point
status: stable
groma:
  id: javascript-application
  parent: media-pipeline
  code:
    - scanner: javascript
      file: app/javascript/application.js
  group: Browser startup
description: Loads Turbo, Stimulus controllers, and charting libraries for the cockpit.
---

This import-map entry point loads Turbo, the Stimulus controller registry, Chart.js, and Chartkick. It starts the browser-side interface used by the Rails cockpit.

## Relationships

| Source | Target | Description | Technology |
| --- | --- | --- | --- |
| [app/javascript/application.js](../../../../app/javascript/application.js) | [app/javascript/controllers/index.js](../../../../app/javascript/controllers/index.js) | Loads controller registry | Import map ES module |
