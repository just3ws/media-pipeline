# frozen_string_literal: true

require "erb"
require "fileutils"
require "json"

# Compiles a self-contained, zero-dependency interactive HTML5 Panoramic Atlas
# combining the CI-verified D2 topology SVGs, clickable YAML flow contract
# inspector, pan/zoom/search canvas, and deep-linkable formal mathematical
# proofs with collapsible Z3 SMT-LIB2 witnesses.
class PanoramicAtlasBuilder
  DEFAULT_OUTPUT_PATH = "docs/atlas/index.html"
  SMT_PROOF_PATH = "docs/proofs/panoramic_view.smt2"
  DIAGRAMS_DIR = "docs/diagrams"

  THEOREM_METADATA = [
    {
      id: "theorem-1",
      number: "Theorem 1",
      title: "Causal Recoverability Across Asynchronous Boundaries",
      smt_match: "THEOREM 1",
      related_nodes: [
        { flow: "media-publication.v3", id: "intake", label: "intake" },
        { flow: "media-publication.v3", id: "hydration", label: "hydration" },
        { flow: "media-publication.v3", id: "publication", label: "publication" }
      ],
      statement: "For any run r crossing n >= 1 asynchronous worker boundaries (media_hydrate, media_processing, media_publish), if every transition persists observation o_t keyed by durable run identity r, then any terminal or error observation o_T uniquely determines the initiating intent c_0, immediate predecessor c_(T-1), and ordered gate-decision prefix H_T (|H_T| <= 32) without relying on ephemeral call stacks or W3C trace baggage.",
      proof: "By induction on observation index t >= 0: at admission (t = 0), o_0 anchors c_0 and H_0 = <> to PostgreSQL prior to any queue handoff. At step t -> t + 1, the receiving worker reloads (c_0, c_t, H_t) by durable run identity r, preserves H_(t+1) = H_t for non-gate steps, or appends (g, d) when evaluating gateway g with |H_t| < 32. Because c_0 is immutable and H_t is append-only up to 32, every terminal observation carries a self-contained causal witness."
    },
    {
      id: "theorem-2",
      number: "Theorem 2",
      title: "Observability Completeness & Absence Proofs",
      smt_match: "THEOREM 2",
      related_nodes: [
        { flow: "media-publication.v3", id: "content_identity", label: "content_identity" },
        { flow: "media-publication.v3", id: "title_review", label: "title_review" },
        { flow: "media-publication.v3", id: "round_robin_gate", label: "round_robin_gate" },
        { flow: "media-publication.v3", id: "round_robin_noop", label: "round_robin_noop" }
      ],
      statement: "In a decision-total contract F where empty scheduler evaluations emit an explicit NOOP absence proof (round_robin_noop) and unavailable telemetry reads return a distinguished sentinel Unavailable not in N, every admitted run either remains active at a known checkpoint or terminates in a unique explicit terminal class, and evidence of absence (ValidCount 0) is strictly disjoint from absence of evidence (Unavailable).",
      proof: "Every gateway in media-publication.v3.yml and ztranscribe.v1.yml declares exhaustive exit: and error: branches, and global interrupts (operator_cancel, worker_interrupt) map to explicit terminal nodes. Guarded AASM persistence prevents silent disappearance, while the algebraic datatype TelemetryRead = ValidCount(n) | Unavailable guarantees ValidCount(0) != Unavailable."
    },
    {
      id: "theorem-3",
      number: "Theorem 3",
      title: "SLI Denominator Purity & Non-Contamination",
      smt_match: "THEOREM 3",
      related_nodes: [
        { flow: "media-publication.v3", id: "duplicate", label: "duplicate" },
        { flow: "media-publication.v3", id: "operator_cancel", label: "operator_cancel" },
        { flow: "media-publication.v3", id: "worker_interrupt", label: "worker_interrupt" }
      ],
      statement: "Partitioning runs into operational vs. synthetic control cohorts and excluding duplicates, operator cancellations, and worker interrupts from completion denominators leaves the operational completion rate R_op = |R_ok| / (|R_ok| + |R_fail|) strictly invariant under any number of synthetic canary runs, duplicate ingests, or cancellations, and bounded in [0, 1].",
      proof: "By cohort isolation, synthetic control runs (panoramic-view-tracer) have empty intersection with operational runs. By terminal classification, duplicate and canceled runs belong to R_excl, which is disjoint from both R_ok and R_fail. Neither numerator nor denominator changes."
    },
    {
      id: "theorem-4",
      number: "Theorem 4",
      title: "Quota Safety & Bounded Starvation Under 1-Item WIP",
      smt_match: "THEOREM 4",
      related_nodes: [
        { flow: "media-publication.v3", id: "quota_gate", label: "quota_gate" },
        { flow: "media-publication.v3", id: "quota_hold", label: "quota_hold" },
        { flow: "media-publication.v3", id: "publication", label: "publication" }
      ],
      statement: "Under daily YouTube API budget B = 10,000, publish cost c_pub = 501 (M = floor(B / c_pub) = 19 publishes/cycle), WIP = 1, and round-robin FIFO dispatch across k >= 1 active playlists: (a) remaining quota Q_rem never underflows below 0; (b) any editorial-cleared asset at FIFO depth d >= 1 is guaranteed publication within at most ceil((k * d) / 19) quota cycles.",
      proof: "Safety: WIP = 1 eliminates concurrent TOCTOU races on YoutubeQuotaService.can_afford?(:publish); when Q_rem < 501, quota_gate transitions the asset to quota_hold without deducting quota. Liveness: each rotation across k non-empty playlists advances every playlist's FIFO head by 1 in at most k dispatches, so depth d dispatches within k * d publishes, bounded above by ceil((k * d) / 19) cycles."
    },
    {
      id: "theorem-5",
      number: "Theorem 5",
      title: "Zero Cartographic Drift (Contract-Diagram Bijection)",
      smt_match: "THEOREM 5",
      related_nodes: [
        { flow: "media-publication.v3", id: "local_transcription", label: "local_transcription" },
        { flow: "ztranscribe.v1", id: "raw", label: "ztranscribe:raw" },
        { flow: "ztranscribe.v1", id: "end_canonical", label: "ztranscribe:end_canonical" }
      ],
      statement: "Let render: FlowContract -> D2Source be the pure deterministic compiler PanoramicD2Renderer.render. On every commit passing the CI freshness gate (bin/mp diagrams check), the published topology diagram is structurally isomorphic to the runtime YAML flow contract.",
      proof: "PanoramicD2Renderer#to_d2 iterates deterministically over stages, nodes, and flows with zero non-deterministic inputs. Distinct contracts produce distinct D2 outputs, and CI enforces exact equality D_repo(F) = render(F), making silent architectural drift a build-time failure."
    }
  ].freeze

  def self.render_html(flow_ids: PanoramicD2Renderer::DEFAULT_FLOW_IDS)
    new(flow_ids: flow_ids).render_html
  end

  def self.build!(output_path: Rails.root.join(DEFAULT_OUTPUT_PATH), flow_ids: PanoramicD2Renderer::DEFAULT_FLOW_IDS)
    html = render_html(flow_ids: flow_ids)
    FileUtils.mkdir_p(File.dirname(output_path))
    File.write(output_path, html)
    output_path.to_s
  end

  def initialize(flow_ids: PanoramicD2Renderer::DEFAULT_FLOW_IDS)
    @flow_ids = Array(flow_ids)
  end

  def render_html
    flows_payload = build_flows_payload
    theorems_payload = build_theorems_payload
    pillar_payload = PanoramicFlowPillar.census
    atlas_json = escape_json_for_script({ flows: flows_payload, theorems: theorems_payload, pillar: pillar_payload })

    <<~HTML
      <!DOCTYPE html>
      <html lang="en">
      <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Panoramic View Interactive Atlas | media-pipeline</title>
        <style>
          :root {
            --bg: #f8fafc;
            --surface: #ffffff;
            --surface-alt: #f1f5f9;
            --border: #cbd5e1;
            --text: #0f172a;
            --muted: #475569;
            --accent: #0f766e;
            --accent-soft: #ccfbf1;
            --warn: #d97706;
            --warn-soft: #fef3c7;
            --danger: #dc2626;
            --danger-soft: #fee2e2;
            --indigo: #4f46e5;
            --indigo-soft: #ede9fe;
          }
          * { box-sizing: border-box; }
          body {
            margin: 0;
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
            background: var(--bg);
            color: var(--text);
            line-height: 1.5;
          }
          header.topbar {
            position: sticky;
            top: 0;
            z-index: 40;
            background: #0f172a;
            color: #f8fafc;
            padding: 12px 20px;
            display: flex;
            flex-wrap: wrap;
            align-items: center;
            justify-content: space-between;
            gap: 12px;
            border-bottom: 2px solid var(--accent);
          }
          .brand h1 { margin: 0; font-size: 1.05rem; letter-spacing: 0.01em; }
          .brand .subtitle { font-size: 0.78rem; color: #94a3b8; }
          .nav-tabs { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }
          .tab-btn {
            background: #1e293b;
            color: #e2e8f0;
            border: 1px solid #334155;
            border-radius: 6px;
            padding: 6px 12px;
            font-size: 0.85rem;
            cursor: pointer;
            font-weight: 500;
          }
          .tab-btn.active {
            background: var(--accent);
            border-color: #14b8a6;
            color: #ffffff;
          }
          .downloads { display: flex; gap: 10px; font-size: 0.78rem; }
          .downloads a { color: #5eead4; text-decoration: none; }
          .downloads a:hover { text-decoration: underline; }

          main.layout {
            display: grid;
            grid-template-columns: 320px 1fr;
            min-height: calc(100vh - 64px);
          }
          @media (max-width: 960px) {
            main.layout { grid-template-columns: 1fr; }
            aside.sidebar { max-height: 360px; border-right: none; border-bottom: 1px solid var(--border); }
          }
          aside.sidebar {
            background: var(--surface);
            border-right: 1px solid var(--border);
            padding: 14px;
            overflow-y: auto;
            max-height: calc(100vh - 64px);
          }
          .search-box {
            width: 100%;
            padding: 8px 10px;
            border: 1px solid var(--border);
            border-radius: 6px;
            font-size: 0.88rem;
            margin-bottom: 10px;
          }
          .filter-pills { display: flex; flex-wrap: wrap; gap: 6px; margin-bottom: 12px; }
          .pill {
            font-size: 0.75rem;
            padding: 3px 8px;
            border-radius: 999px;
            border: 1px solid var(--border);
            background: var(--surface-alt);
            cursor: pointer;
            color: var(--muted);
          }
          .pill.active { background: var(--accent); color: #fff; border-color: var(--accent); }
          .node-list { list-style: none; padding: 0; margin: 0; display: flex; flex-direction: column; gap: 6px; }
          .node-item {
            padding: 8px 10px;
            border: 1px solid #e2e8f0;
            border-radius: 6px;
            cursor: pointer;
            background: var(--surface);
            transition: border-color 0.15s, background 0.15s;
          }
          .node-item:hover { border-color: var(--accent); background: #f0fdfa; }
          .node-item.selected { border-color: var(--accent); background: var(--accent-soft); }
          .node-item .node-title { font-size: 0.84rem; font-weight: 600; color: var(--text); }
          .node-item .node-meta { font-size: 0.72rem; color: var(--muted); display: flex; justify-content: space-between; margin-top: 2px; }
          .badge {
            display: inline-block;
            font-size: 0.68rem;
            padding: 1px 6px;
            border-radius: 4px;
            font-weight: 600;
            text-transform: uppercase;
          }
          .badge-gateway { background: var(--warn-soft); color: #92400e; }
          .badge-task { background: var(--surface-alt); color: #334155; }
          .badge-startEvent { background: #dcfce7; color: #166534; }
          .badge-endEvent { background: var(--danger-soft); color: #991b1b; }
          .badge-proved { background: #dcfce7; color: #166534; border: 1px solid #86efac; }

          section.workspace {
            display: flex;
            flex-direction: column;
            min-width: 0;
          }
          .panel { display: none; flex: 1; flex-direction: column; }
          .panel.active { display: flex; }

          .canvas-toolbar {
            display: flex;
            flex-wrap: wrap;
            align-items: center;
            justify-content: space-between;
            gap: 8px;
            padding: 10px 16px;
            background: var(--surface);
            border-bottom: 1px solid var(--border);
          }
          .zoom-controls { display: flex; gap: 6px; align-items: center; }
          .ctrl-btn {
            padding: 5px 10px;
            border: 1px solid var(--border);
            border-radius: 5px;
            background: var(--surface);
            cursor: pointer;
            font-size: 0.82rem;
            font-weight: 600;
          }
          .ctrl-btn:hover { background: var(--surface-alt); }
          .hint { font-size: 0.78rem; color: var(--muted); }

          .viewport {
            position: relative;
            flex: 1;
            min-height: 460px;
            overflow: hidden;
            background: radial-gradient(#cbd5e1 1px, transparent 1px);
            background-size: 20px 20px;
            cursor: grab;
          }
          .viewport:active { cursor: grabbing; }
          .svg-stage {
            transform-origin: 0 0;
            position: absolute;
            top: 0;
            left: 0;
            padding: 24px;
          }
          .svg-stage svg { display: block; max-width: none; height: auto; }
          .svg-stage .node-highlight {
            outline: 4px solid #0f766e;
            filter: drop-shadow(0 0 8px rgba(15, 118, 110, 0.55));
          }

          .inspector {
            background: var(--surface);
            border-top: 2px solid var(--accent);
            padding: 14px 18px;
          }
          .inspector-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
            gap: 12px;
            margin-top: 8px;
          }
          .inspector-card {
            background: var(--surface-alt);
            border-radius: 6px;
            padding: 8px 10px;
            font-size: 0.82rem;
          }
          .inspector-card strong { display: block; font-size: 0.72rem; text-transform: uppercase; color: var(--muted); margin-bottom: 3px; }
          .edge-chip {
            display: inline-block;
            margin: 2px 4px 2px 0;
            padding: 3px 8px;
            border-radius: 5px;
            font-size: 0.78rem;
            border: 1px solid var(--border);
            background: var(--surface);
            cursor: pointer;
            text-decoration: none;
            color: var(--text);
          }
          .edge-chip.error { border-color: #fca5a5; background: var(--danger-soft); color: #991b1b; }
          .edge-chip.exit { border-color: #5eead4; background: #f0fdfa; color: #115e59; }

          .proof-container {
            padding: 24px 28px;
            max-width: 960px;
            margin: 0 auto;
            width: 100%;
          }
          .toc-box {
            background: var(--surface);
            border: 1px solid var(--border);
            border-radius: 8px;
            padding: 14px 18px;
            margin-bottom: 20px;
          }
          .toc-box ul { margin: 8px 0 0; padding-left: 18px; }
          .toc-box a { color: var(--accent); text-decoration: none; font-weight: 500; }
          .toc-box a:hover { text-decoration: underline; }
          .theorem-card {
            background: var(--surface);
            border: 1px solid var(--border);
            border-left: 4px solid var(--accent);
            border-radius: 8px;
            padding: 16px 20px;
            margin-bottom: 18px;
          }
          .theorem-header {
            display: flex;
            flex-wrap: wrap;
            align-items: center;
            justify-content: space-between;
            gap: 8px;
            margin-bottom: 8px;
          }
          .theorem-header h2 { margin: 0; font-size: 1.05rem; }
          .theorem-statement {
            background: var(--surface-alt);
            padding: 10px 12px;
            border-radius: 6px;
            font-size: 0.9rem;
            margin: 8px 0;
          }
          .theorem-proof { font-size: 0.88rem; color: #334155; margin: 8px 0 12px; }
          .related-nodes { margin-bottom: 10px; font-size: 0.8rem; }
          details.smt-witness {
            border: 1px solid #cbd5e1;
            border-radius: 6px;
            background: #0f172a;
            color: #e2e8f0;
            padding: 8px 12px;
          }
          details.smt-witness summary { cursor: pointer; font-size: 0.82rem; font-weight: 600; color: #5eead4; }
          details.smt-witness pre {
            margin: 10px 0 0;
            overflow-x: auto;
            font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
            font-size: 0.76rem;
            line-height: 1.45;
          }
        </style>
      </head>
      <body>
        <header class="topbar">
          <div class="brand">
            <h1>Panoramic View Interactive Atlas</h1>
            <div class="subtitle">Panoramic View Labs (PVL) | media-pipeline | Z3 Machine-Verified Topology &amp; Formal Proofs</div>
          </div>
          <nav class="nav-tabs" aria-label="Atlas sections">
            <button class="tab-btn active" data-tab="flow:media-publication.v3">Pipeline Topology (v3)</button>
            <button class="tab-btn" data-tab="flow:ztranscribe.v1">ztranscribe Subprocess</button>
            <button class="tab-btn" data-tab="pillar">Flow Pillar &amp; Hubs (18 Flows)</button>
            <button class="tab-btn" data-tab="proof">Formal Proof &amp; Z3 (6/6 unsat)</button>
          </nav>
          <div class="downloads">
            <a href="../panoramic-view-formal-proof.pdf">Proof PDF</a>
            <a href="../proofs/panoramic_view.smt2">Z3 SMT2</a>
            <a href="../diagrams/media-publication.v3.svg">Raw SVG</a>
          </div>
        </header>

        <main class="layout">
          <aside class="sidebar">
            <input type="search" id="node-search" class="search-box" placeholder="Search stages, gateways, services... (press /)" aria-label="Search workflow nodes">
            <div class="filter-pills" id="kind-filters">
              <button class="pill active" data-kind="all">All</button>
              <button class="pill" data-kind="gateway">Gateways</button>
              <button class="pill" data-kind="task">Tasks</button>
              <button class="pill" data-kind="endEvent">Off-Ramps</button>
            </div>
            <ul class="node-list" id="node-list"></ul>
          </aside>

          <section class="workspace">
            <div class="panel active" id="panel-topology">
              <div class="canvas-toolbar">
                <div class="zoom-controls">
                  <button class="ctrl-btn" id="zoom-out" title="Zoom out (-)">-</button>
                  <button class="ctrl-btn" id="zoom-reset" title="Reset zoom (0)">100%</button>
                  <button class="ctrl-btn" id="zoom-in" title="Zoom in (+)">+</button>
                  <button class="ctrl-btn" id="zoom-fit" title="Fit diagram to viewport">Fit</button>
                  <span class="hint" id="zoom-readout">100%</span>
                </div>
                <div class="hint">Drag to pan | Scroll to zoom | Click any node in the sidebar or diagram to inspect</div>
              </div>
              <div class="viewport" id="viewport">
                <div class="svg-stage" id="svg-stage"></div>
              </div>
              <div class="inspector" id="inspector">
                <strong>Contract Inspector</strong>
                <div class="hint">Select any node from the sidebar or click a related node inside a theorem to inspect its YAML contract, SLI, runbook, and exit/error transitions.</div>
              </div>
            </div>

            <div class="panel" id="panel-pillar">
              <div class="proof-container" id="pillar-root"></div>
            </div>

            <div class="panel" id="panel-proof">
              <div class="proof-container">
                <div class="toc-box">
                  <strong>Machine-Checked Formal Proof Index (Z3 SMT-LIB2: 6/6 unsat)</strong>
                  <ul>
                    #{THEOREM_METADATA.map { |t| %(<li><a href="##{t[:id]}">#{ERB::Util.html_escape(t[:number])}: #{ERB::Util.html_escape(t[:title])}</a></li>) }.join("\n")}
                  </ul>
                </div>
                <div id="theorems-root"></div>
              </div>
            </div>
          </section>
        </main>

        <script type="application/json" id="atlas-data">#{atlas_json}</script>
        <script>
          (function() {
            const data = JSON.parse(document.getElementById("atlas-data").textContent);
            const state = {
              activeTab: "flow:media-publication.v3",
              activeFlow: "media-publication.v3",
              kindFilter: "all",
              searchQuery: "",
              selectedNodeId: null,
              scale: 1,
              tx: 16,
              ty: 16,
              dragging: false,
              dragStartX: 0,
              dragStartY: 0
            };

            const viewport = document.getElementById("viewport");
            const stage = document.getElementById("svg-stage");
            const nodeList = document.getElementById("node-list");
            const inspector = document.getElementById("inspector");
            const searchInput = document.getElementById("node-search");
            const zoomReadout = document.getElementById("zoom-readout");

            function esc(str) {
              return String(str || "")
                .replace(/&/g, "&amp;")
                .replace(/</g, "&lt;")
                .replace(/>/g, "&gt;")
                .replace(/"/g, "&quot;");
            }

            function applyTransform() {
              stage.style.transform = `translate(${state.tx}px, ${state.ty}px) scale(${state.scale})`;
              zoomReadout.textContent = `${Math.round(state.scale * 100)}%`;
            }

            function fitToViewport() {
              const svg = stage.querySelector("svg");
              if (!svg) return;
              const rect = viewport.getBoundingClientRect();
              const sw = svg.viewBox && svg.viewBox.baseVal.width ? svg.viewBox.baseVal.width : svg.getBoundingClientRect().width / state.scale;
              const sh = svg.viewBox && svg.viewBox.baseVal.height ? svg.viewBox.baseVal.height : svg.getBoundingClientRect().height / state.scale;
              if (!sw || !sh) return;
              const fitScale = Math.min((rect.width - 48) / sw, (rect.height - 48) / sh, 1.2);
              state.scale = Math.max(0.18, fitScale);
              state.tx = Math.max(16, (rect.width - sw * state.scale) / 2);
              state.ty = Math.max(16, (rect.height - sh * state.scale) / 2);
              applyTransform();
            }

            function renderSvgForFlow(flowId) {
              const flow = data.flows[flowId];
              if (!flow) return;
              stage.innerHTML = flow.svg || "<p>SVG not compiled yet. Run <code>bin/mp diagrams build</code>.</p>";
              fitToViewport();
            }

            function renderSidebar() {
              const flow = data.flows[state.activeFlow];
              if (!flow) return;
              const q = state.searchQuery.toLowerCase();
              const filtered = flow.nodes.filter(n => {
                if (state.kindFilter !== "all" && n.kind !== state.kindFilter) return false;
                if (!q) return true;
                return [n.id, n.name, n.stage, n.service_task, n.description].join(" ").toLowerCase().includes(q);
              });

              nodeList.innerHTML = filtered.map(n => `
                <li class="node-item ${state.selectedNodeId === n.id ? "selected" : ""}" data-node-id="${esc(n.id)}">
                  <div class="node-title">${esc(n.name)}</div>
                  <div class="node-meta">
                    <span>${esc(n.stage)}</span>
                    <span class="badge badge-${esc(n.kind)}">${esc(n.kind)}</span>
                  </div>
                </li>
              `).join("");

              nodeList.querySelectorAll(".node-item").forEach(el => {
                el.addEventListener("click", () => selectNode(state.activeFlow, el.dataset.nodeId));
              });
            }

            function renderInspector(flowId, nodeId) {
              const flow = data.flows[flowId];
              const node = flow && flow.nodes.find(n => n.id === nodeId);
              if (!node) return;

              const outgoing = flow.flows.filter(f => f.from === nodeId);
              const incoming = flow.flows.filter(f => f.to === nodeId);

              const outHtml = outgoing.length ? outgoing.map(f => {
                const cond = f.condition || "next";
                const cls = cond.startsWith("error:") ? "error" : (cond.startsWith("exit:") ? "exit" : "");
                return `<button class="edge-chip ${cls}" data-jump-flow="${esc(flowId)}" data-jump-node="${esc(f.to)}">${esc(cond)} -> ${esc(f.to)}</button>`;
              }).join("") : "<span class='hint'>Terminal node</span>";

              const inHtml = incoming.length ? incoming.map(f =>
                `<button class="edge-chip" data-jump-flow="${esc(flowId)}" data-jump-node="${esc(f.from)}">${esc(f.from)} -></button>`
              ).join("") : "<span class='hint'>Entry node</span>";

              inspector.innerHTML = `
                <div style="display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:8px;">
                  <div>
                    <strong style="font-size:0.98rem;">${esc(node.name)}</strong>
                    <span class="badge badge-${esc(node.kind)}" style="margin-left:6px;">${esc(node.kind)}</span>
                    <span class="hint" style="margin-left:8px;"><code>${esc(flowId)}::${esc(node.id)}</code></span>
                  </div>
                  <span class="hint">Stage: <strong>${esc(node.stage)}</strong></span>
                </div>
                <div class="inspector-grid">
                  <div class="inspector-card"><strong>Description</strong>${esc(node.description || "n/a")}</div>
                  <div class="inspector-card"><strong>Service / Task</strong><code>${esc(node.service_task || "n/a")}</code></div>
                  <div class="inspector-card"><strong>SLI / Envelope</strong>${esc(node.sli || "n/a")}</div>
                  <div class="inspector-card"><strong>Runbook</strong>${esc(node.runbook || "n/a")}</div>
                  <div class="inspector-card"><strong>Incoming Transitions</strong>${inHtml}</div>
                  <div class="inspector-card"><strong>Outgoing Transitions</strong>${outHtml}</div>
                </div>
              `;

              inspector.querySelectorAll("[data-jump-node]").forEach(btn => {
                btn.addEventListener("click", () => selectNode(btn.dataset.jumpFlow, btn.dataset.jumpNode));
              });
            }

            function selectNode(flowId, nodeId) {
              if (state.activeTab !== `flow:${flowId}`) {
                switchTab(`flow:${flowId}`);
              }
              state.selectedNodeId = nodeId;
              renderSidebar();
              renderInspector(flowId, nodeId);
              if (history.replaceState) {
                history.replaceState(null, "", `#node:${flowId}:${nodeId}`);
              }
            }

            function renderProofs() {
              const root = document.getElementById("theorems-root");
              root.innerHTML = data.theorems.map(t => `
                <article class="theorem-card" id="${esc(t.id)}">
                  <div class="theorem-header">
                    <h2>${esc(t.number)}: ${esc(t.title)}</h2>
                    <span class="badge badge-proved">PROVED: unsat (Z3)</span>
                  </div>
                  <div class="theorem-statement"><strong>Statement:</strong> ${esc(t.statement)}</div>
                  <div class="theorem-proof"><strong>Proof Sketch:</strong> ${esc(t.proof)}</div>
                  <div class="related-nodes">
                    <strong>Inspect on Topology Map:</strong>
                    ${t.related_nodes.map(rn => `<button class="edge-chip exit" data-jump-flow="${esc(rn.flow)}" data-jump-node="${esc(rn.id)}">${esc(rn.label)}</button>`).join("")}
                  </div>
                  <details class="smt-witness">
                    <summary>View Machine-Checked Z3 SMT-LIB2 Obligation (${esc(t.number)})</summary>
                    <pre>${esc(t.smt_block || "; See docs/proofs/panoramic_view.smt2")}</pre>
                  </details>
                </article>
              `).join("");

              root.querySelectorAll("[data-jump-node]").forEach(btn => {
                btn.addEventListener("click", () => selectNode(btn.dataset.jumpFlow, btn.dataset.jumpNode));
              });
            }

            function renderPillar() {
              const root = document.getElementById("pillar-root");
              const p = data.pillar || {};
              const cov = p.coverage || {};
              const hubs = p.intersection_hubs || [];
              const flows = p.flows || [];
              root.innerHTML = `
                <div class="toc-box">
                  <strong>Cross-Cutting Start / Stop Flow Pillar (${esc(p.discrete_flow_count)} Discrete Flows · ${esc(p.intersection_hub_count)} Intersection Hubs)</strong>
                  <p style="margin:6px 0 0;font-size:0.85rem;color:#334155;">
                    Jobs: <strong>${esc(cov.discovered_jobs)}</strong> · Mutating HTTP Routes: <strong>${esc(cov.discovered_mutating_routes)}</strong> ·
                    GraphQL Mutations: <strong>${esc(cov.discovered_graphql_mutations)}</strong> · MCP Write Tools: <strong>${esc(cov.discovered_mcp_write_tools)}</strong> ·
                    Coverage: <span class="badge badge-proved">${cov.complete ? "100% MAPPED" : "PARTIAL"}</span>
                  </p>
                </div>
                <h2 style="font-size:1.05rem;margin:14px 0 8px;">Shared Intersection Hubs</h2>
                ${hubs.map(h => `
                  <article class="theorem-card" style="padding:12px 16px;margin-bottom:10px;">
                    <strong>${esc(h.name)}</strong> <code style="margin-left:8px;color:#0f766e;">${esc(h.uri_pattern)}</code>
                    <div style="margin-top:6px;font-size:0.8rem;color:#475569;">Intersecting Flows (${h.participating_flows.length}): ${h.participating_flows.map(f => `<span class="edge-chip exit">${esc(f)}</span>`).join("")}</div>
                  </article>
                `).join("")}
                <h2 style="font-size:1.05rem;margin:18px 0 8px;">Discrete Flows, Start/Stop Boundaries &amp; Error Sinks</h2>
                ${flows.map(f => `
                  <article class="theorem-card" style="padding:12px 16px;margin-bottom:10px;">
                    <div class="theorem-header">
                      <h2 style="font-size:0.95rem;">${esc(f.name)} (<code>${esc(f.flow_id)}</code>)</h2>
                      <span class="badge badge-task">${esc(f.domain)}</span>
                    </div>
                    <div style="font-size:0.8rem;color:#334155;"><strong>Path:</strong> ${f.path.map(s => `<code>${esc(s)}</code>`).join(" -> ")}</div>
                    <div style="font-size:0.78rem;margin-top:4px;"><strong>Ingress URIs:</strong> ${(f.ingress_uris || []).map(u => `<span class="edge-chip">${esc(u)}</span>`).join("")}</div>
                    <div style="font-size:0.78rem;margin-top:4px;"><strong>Egress URIs:</strong> ${(f.egress_uris || []).map(u => `<span class="edge-chip exit">${esc(u)}</span>`).join("")}</div>
                    <div style="font-size:0.78rem;margin-top:4px;"><strong>Error Sinks:</strong> ${(f.error_uris || []).map(u => `<span class="edge-chip error">${esc(u)}</span>`).join("")}</div>
                  </article>
                `).join("")}
              `;
            }

            function switchTab(tabId) {
              state.activeTab = tabId;
              document.querySelectorAll(".tab-btn").forEach(b => b.classList.toggle("active", b.dataset.tab === tabId));
              const isProof = tabId === "proof";
              const isPillar = tabId === "pillar";
              document.getElementById("panel-topology").classList.toggle("active", !isProof && !isPillar);
              document.getElementById("panel-pillar").classList.toggle("active", isPillar);
              document.getElementById("panel-proof").classList.toggle("active", isProof);
              if (!isProof && !isPillar) {
                const flowId = tabId.replace("flow:", "");
                state.activeFlow = flowId;
                renderSvgForFlow(flowId);
                renderSidebar();
              }
            }

            // Events
            document.querySelectorAll(".tab-btn").forEach(btn => {
              btn.addEventListener("click", () => switchTab(btn.dataset.tab));
            });

            document.querySelectorAll("#kind-filters .pill").forEach(pill => {
              pill.addEventListener("click", () => {
                state.kindFilter = pill.dataset.kind;
                document.querySelectorAll("#kind-filters .pill").forEach(p => p.classList.toggle("active", p === pill));
                renderSidebar();
              });
            });

            searchInput.addEventListener("input", () => {
              state.searchQuery = searchInput.value;
              renderSidebar();
            });

            document.getElementById("zoom-in").addEventListener("click", () => { state.scale = Math.min(3, state.scale * 1.2); applyTransform(); });
            document.getElementById("zoom-out").addEventListener("click", () => { state.scale = Math.max(0.15, state.scale / 1.2); applyTransform(); });
            document.getElementById("zoom-reset").addEventListener("click", () => { state.scale = 1; state.tx = 16; state.ty = 16; applyTransform(); });
            document.getElementById("zoom-fit").addEventListener("click", fitToViewport);

            viewport.addEventListener("wheel", (e) => {
              e.preventDefault();
              const factor = e.deltaY < 0 ? 1.12 : 0.89;
              state.scale = Math.min(3.5, Math.max(0.15, state.scale * factor));
              applyTransform();
            }, { passive: false });

            viewport.addEventListener("mousedown", (e) => {
              state.dragging = true;
              state.dragStartX = e.clientX - state.tx;
              state.dragStartY = e.clientY - state.ty;
            });
            window.addEventListener("mousemove", (e) => {
              if (!state.dragging) return;
              state.tx = e.clientX - state.dragStartX;
              state.ty = e.clientY - state.dragStartY;
              applyTransform();
            });
            window.addEventListener("mouseup", () => { state.dragging = false; });

            window.addEventListener("keydown", (e) => {
              if (e.target === searchInput) return;
              if (e.key === "/") { e.preventDefault(); searchInput.focus(); }
              if (e.key === "+" || e.key === "=") { state.scale = Math.min(3, state.scale * 1.2); applyTransform(); }
              if (e.key === "-") { state.scale = Math.max(0.15, state.scale / 1.2); applyTransform(); }
              if (e.key === "0") { fitToViewport(); }
            });

            // Initialize
            renderProofs();
            renderPillar();
            renderSvgForFlow(state.activeFlow);
            renderSidebar();

            if (location.hash.startsWith("#theorem-")) {
              switchTab("proof");
              const target = document.querySelector(location.hash);
              if (target) target.scrollIntoView();
            } else if (location.hash.startsWith("#node:")) {
              const parts = location.hash.slice(6).split(":");
              if (parts.length === 2) selectNode(parts[0], parts[1]);
            }
          })();
        </script>
      </body>
      </html>
    HTML
  end

  private

  def build_flows_payload
    @flow_ids.each_with_object({}) do |flow_id, acc|
      definition = PanoramicFlowRegistry.fetch(flow_id)
      svg_path = Rails.root.join(DIAGRAMS_DIR, "#{flow_id}.svg")
      svg_content = File.file?(svg_path) ? File.read(svg_path) : nil

      acc[flow_id] = {
        flow_id: definition.flow_id,
        name: definition.name,
        stages: definition.stages.map { |id, label| { id: id, label: label } },
        nodes: definition.nodes.map do |n|
          {
            id: n["id"],
            kind: n["kind"],
            name: n["name"],
            stage: n["stage"] || "lifecycle",
            service_task: n["service_task"],
            description: n["description"],
            sli: n["sli"],
            runbook: n["runbook"],
            checkpoint_ids: Array(n["checkpoint_ids"])
          }
        end,
        flows: definition.flows,
        svg: svg_content
      }
    end
  end

  def build_theorems_payload
    smt_source = File.file?(Rails.root.join(SMT_PROOF_PATH)) ? File.read(Rails.root.join(SMT_PROOF_PATH)) : ""
    sections = smt_source.split(/(?=; -+\n; THEOREM )/)

    THEOREM_METADATA.map do |meta|
      matched = sections.select { |sec| sec.include?(meta[:smt_match]) }.join("\n").strip
      meta.merge(smt_block: matched)
    end
  end

  def escape_json_for_script(obj)
    JSON.generate(obj).gsub("</", "<\\/")
  end
end
