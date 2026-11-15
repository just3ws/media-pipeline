---
type: C4 Component
title: Stimulus Controller Registry
status: stable
groma:
  id: controllers-application
  parent: media-pipeline
  code:
    - scanner: javascript
      file: app/javascript/controllers/application.js
    - scanner: javascript
      file: app/javascript/controllers/index.js
  group: Browser startup
description: Starts Stimulus and eagerly loads the application controllers.
---

Owns Stimulus startup and controller discovery. The JavaScript entry point imports this module; it starts the controller application and registers the controller directory through Stimulus Loading.

## Relationships

| Source | Target | Description | Technology |
| --- | --- | --- | --- |
| [app/javascript/controllers/index.js](../../../../app/javascript/controllers/index.js) | [app/javascript/controllers/application.js](../../../../app/javascript/controllers/application.js) | Starts Stimulus runtime | Stimulus Loading |
| [app/javascript/controllers/index.js](../../../../app/javascript/controllers/index.js) | [app/javascript/controllers/hello_controller.js](../../../../app/javascript/controllers/hello_controller.js) | Eager-loads sample controller | Stimulus Loading |
