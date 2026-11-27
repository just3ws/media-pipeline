---
title: Media Pipeline API Reference (REST, SSE & GraphQL)
slug: api-reference
version: 1.1.0
last_updated: "2026-10-24T14:54:00-05:00"
protocols:
  rest: OpenAPI 3.1 (https://media-pipeline.localhost/api/status)
  sse: Server-Sent Events (https://media-pipeline.localhost/live/stream)
  graphql: GraphQL Ruby 2.6 (https://media-pipeline.localhost/graphql)
  graphiql_ide: GraphiQL 3.8 (https://media-pipeline.localhost/graphiql)
  mcp: Model Context Protocol (bin/mp-mcp stdio)
---

# Media Pipeline API Reference

The Media Publication Pipeline exposes three primary programmatic interfaces:

1. **REST & OpenAPI**: Lightweight JSON status queries and operational triggers.
2. **Server-Sent Events (SSE)**: Unbuffered real-time telemetry streaming for browser dashboards.
3. **GraphQL**: Strongly-typed querying and mutation schema with GraphiQL IDE.
4. **Model Context Protocol (MCP)**: JSON-RPC stdio interface for autonomous LLM agents.

## 1. GraphQL API (`/graphql`)

The GraphQL endpoint supports introspection, complex nested queries, and operational mutations.

### Interactive GraphiQL IDE

Open `https://media-pipeline.localhost/graphiql` in any browser to inspect documentation and test queries.

### Example Queries

#### Pipeline Telemetry & Queue Counts

```graphql
query GetPipelineStatus {
  pipelineStatus {
    service
    port
    host
    queues {
      pending
      processing
      blocked
      failed
      processed
    }
    targets {
      slug
      seriesName
      assetCount
    }
  }
}
```

#### Media Targets with Nested Assets

```graphql
query GetTargetsWithAssets {
  mediaTargets {
    slug
    seriesName
    playlistId
    mediaAssets {
      id
      filename
      status
      title
      videoId
    }
  }
}
```

### Example Mutations

#### Trigger Ingress Queue Scan

```graphql
mutation TriggerScan {
  triggerScan(input: {}) {
    status
    message
  }
}
```

#### Retry Failed or Blocked Asset

```graphql
mutation RetryFailedAsset {
  retryAsset(input: { id: "42" }) {
    success
    errors
    asset {
      id
      status
    }
  }
}
```

## 2. REST & SSE Endpoints

- `GET /api/capabilities`: Returns the canonical capabilities and discovery manifest (CLI commands, MCP tools/resources/prompts, HTTP endpoints, operational tenets, stages, and context docs).
- `GET /.well-known/media-pipeline-capabilities.json`: Well-known alias for `/api/capabilities` for automated discovery by external systems.
- `GET /api/datalake`: Zero-API-unit sovereign YouTube datalake summary (synced videos, playlists, snapshots, top views).
- `GET /api/drift`: Zero-API-unit local-vs-YouTube metadata drift and unlinked orphan audit.
- `GET /api/plan`: Zero-API-unit quota-aware multi-day YouTube publish schedule.
- `GET /api/taxonomy`: Zero-API-unit 3-tier playlist taxonomy, stray non-owned video audit, and approval-gated cleanup plan.
- `GET /api/status`: Returns JSON telemetry pulse conforming to `docs/schemas/status.schema.json`.
- `GET /live/stream`: Server-Sent Events stream emitting `pulse` events every 2 seconds.
- `POST /operations/scan`: Triggers immediate Maildir queue scan.
- `POST /operations/sync_targets`: Synchronizes series targets from canonical definitions.

## 3. Schema Definitions

- GraphQL SDL: [`docs/schema.graphql`](docs/schema.graphql)
- OpenAPI Specification: [`docs/openapi.yaml`](docs/openapi.yaml)
- JSON Schema Contract: [`docs/schemas/status.schema.json`](docs/schemas/status.schema.json)
