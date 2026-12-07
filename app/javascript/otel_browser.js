// Lightweight browser OpenTelemetry tracer for Media Pipeline Cockpit.
// Propagates W3C traceparent headers on same-origin fetch requests and emits
// OTLP/HTTP JSON spans to the local collector without external bundle deps.

const TRACEPARENT_RE = /^00-([0-9a-f]{32})-([0-9a-f]{16})-[0-9a-f]{2}$/i;

function randomHex(bytes) {
  const arr = new Uint8Array(bytes);
  crypto.getRandomValues(arr);
  return Array.from(arr, (b) => b.toString(16).padStart(2, "0")).join("");
}

function nowNs() {
  const ms = performance.timeOrigin + performance.now();
  return String(Math.round(ms * 1e6));
}

function metaContent(name) {
  const el = document.querySelector(`meta[name="${name}"]`);
  return el ? el.getAttribute("content") : null;
}

function readCookie(name) {
  const prefix = `${name}=`;
  const parts = document.cookie ? document.cookie.split("; ") : [];
  for (const part of parts) {
    if (part.startsWith(prefix)) {
      return decodeURIComponent(part.slice(prefix.length));
    }
  }
  return null;
}

function ahoyAttributes() {
  const attrs = [];
  const visitToken =
    window.ahoy?.getVisitId?.() || readCookie("ahoy_visit") || null;
  const visitorToken =
    window.ahoy?.getVisitorId?.() || readCookie("ahoy_visitor") || null;
  if (visitToken) {
    attrs.push({
      key: "ahoy.visit_token",
      value: { stringValue: String(visitToken) },
    });
  }
  if (visitorToken) {
    attrs.push({
      key: "ahoy.visitor_token",
      value: { stringValue: String(visitorToken) },
    });
  }
  return attrs;
}

function emitBrowserSpan(endpoint, span) {
  if (!endpoint) return;
  const mergedSpan = {
    ...span,
    attributes: [...(span.attributes || []), ...ahoyAttributes()],
  };
  const payload = JSON.stringify({
    resourceSpans: [
      {
        resource: {
          attributes: [
            {
              key: "service.name",
              value: { stringValue: "media-pipeline-web" },
            },
          ],
        },
        scopeSpans: [{ spans: [mergedSpan] }],
      },
    ],
  });

  try {
    if (navigator.sendBeacon) {
      const blob = new Blob([payload], { type: "application/json" });
      navigator.sendBeacon(`${endpoint}/v1/traces`, blob);
    }
  } catch {
    // Best-effort telemetry; never block UI interactions.
  }
}

function initBrowserOtel() {
  if (typeof window === "undefined" || !window.crypto?.getRandomValues) return;

  const otelEndpoint = metaContent("otel-endpoint");
  if (!otelEndpoint) return;

  const pageTraceparent = metaContent("traceparent");
  const match = pageTraceparent ? pageTraceparent.match(TRACEPARENT_RE) : null;
  if (match) {
    const startNs = String(Math.round(performance.timeOrigin * 1e6));
    const emitPageLoad = () => {
      emitBrowserSpan(otelEndpoint, {
        traceId: match[1],
        spanId: randomHex(8),
        parentSpanId: match[2],
        name: `browser.page_load ${window.location.pathname}`,
        kind: 1,
        startTimeUnixNano: startNs,
        endTimeUnixNano: nowNs(),
        attributes: [
          { key: "url.path", value: { stringValue: window.location.pathname } },
        ],
        status: { code: 1 },
      });
    };
    if (document.readyState === "complete") {
      emitPageLoad();
    } else {
      window.addEventListener("load", emitPageLoad, { once: true });
    }
  }

  const origFetch = window.fetch.bind(window);
  window.fetch = async function tracedFetch(input, init = {}) {
    const urlStr = typeof input === "string" ? input : input?.url || "";
    let parsed;
    try {
      parsed = new URL(urlStr, window.location.origin);
    } catch {
      return origFetch(input, init);
    }

    const isSameOrigin = parsed.origin === window.location.origin;
    const isHealthCheck = parsed.pathname === "/up";
    if (!isSameOrigin || isHealthCheck) {
      return origFetch(input, init);
    }

    const traceId = randomHex(16);
    const spanId = randomHex(8);
    const headers = new Headers(
      init.headers || (input instanceof Request ? input.headers : undefined),
    );
    if (!headers.has("traceparent")) {
      headers.set("traceparent", `00-${traceId}-${spanId}-01`);
    }

    const method = (
      init.method || (input instanceof Request ? input.method : "GET")
    ).toUpperCase();
    const startNs = nowNs();

    try {
      const response = await origFetch(input, { ...init, headers });
      emitBrowserSpan(otelEndpoint, {
        traceId,
        spanId,
        name: `HTTP ${method} ${parsed.pathname}`,
        kind: 3,
        startTimeUnixNano: startNs,
        endTimeUnixNano: nowNs(),
        attributes: [
          { key: "http.request.method", value: { stringValue: method } },
          { key: "url.path", value: { stringValue: parsed.pathname } },
          {
            key: "http.response.status_code",
            value: { intValue: response.status },
          },
        ],
        status: { code: response.status >= 500 ? 2 : 1 },
      });
      return response;
    } catch (err) {
      emitBrowserSpan(otelEndpoint, {
        traceId,
        spanId,
        name: `HTTP ${method} ${parsed.pathname}`,
        kind: 3,
        startTimeUnixNano: startNs,
        endTimeUnixNano: nowNs(),
        attributes: [
          { key: "http.request.method", value: { stringValue: method } },
          { key: "url.path", value: { stringValue: parsed.pathname } },
          {
            key: "error.message",
            value: { stringValue: String(err?.message || err) },
          },
        ],
        status: { code: 2 },
      });
      throw err;
    }
  };

  const emitJsError = (errType, message, stack) => {
    const ts = nowNs();
    emitBrowserSpan(otelEndpoint, {
      traceId: match ? match[1] : randomHex(16),
      spanId: randomHex(8),
      parentSpanId: match ? match[2] : undefined,
      name: `browser.error ${errType}`,
      kind: 1,
      startTimeUnixNano: ts,
      endTimeUnixNano: ts,
      attributes: [
        { key: "error", value: { boolValue: true } },
        { key: "exception.type", value: { stringValue: String(errType) } },
        {
          key: "exception.message",
          value: { stringValue: String(message).slice(0, 500) },
        },
        {
          key: "exception.stacktrace",
          value: { stringValue: String(stack || "").slice(0, 1500) },
        },
        { key: "url.path", value: { stringValue: window.location.pathname } },
      ],
      status: { code: 2 },
    });
  };

  window.addEventListener("error", (event) => {
    emitJsError(
      event.error?.name || "Error",
      event.message || "Unhandled window error",
      event.error?.stack || `${event.filename}:${event.lineno}:${event.colno}`,
    );
  });

  window.addEventListener("unhandledrejection", (event) => {
    const reason = event.reason;
    emitJsError(
      reason?.name || "UnhandledRejection",
      reason?.message || String(reason || "Unhandled promise rejection"),
      reason?.stack || "",
    );
  });

  window.__otelWrapAhoy = function wrapAhoy(ahoyInstance) {
    if (!ahoyInstance || typeof ahoyInstance.track !== "function") return;
    if (ahoyInstance.__otelWrapped) return;
    const origTrack = ahoyInstance.track.bind(ahoyInstance);
    ahoyInstance.track = function tracedAhoyTrack(name, properties = {}) {
      const ts = nowNs();
      const traceId = match ? match[1] : randomHex(16);
      const spanId = randomHex(8);
      emitBrowserSpan(otelEndpoint, {
        traceId,
        spanId,
        parentSpanId: match ? match[2] : undefined,
        name: `ahoy.event ${name}`,
        kind: 1,
        startTimeUnixNano: ts,
        endTimeUnixNano: ts,
        attributes: [
          { key: "ahoy.event_name", value: { stringValue: String(name) } },
        ],
        status: { code: 1 },
      });
      return origTrack(name, properties);
    };
    ahoyInstance.__otelWrapped = true;
  };

  if (window.ahoy) {
    window.__otelWrapAhoy(window.ahoy);
  }
}

initBrowserOtel();
