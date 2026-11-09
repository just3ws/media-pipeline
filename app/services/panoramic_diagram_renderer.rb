# frozen_string_literal: true

class PanoramicDiagramRenderer
  attr_reader :definition

  def initialize(definition: PanoramicFlowRegistry.default)
    @definition = definition
  end

  def to_mermaid
    definition.to_mermaid
  end

  def gate_decision_matrix
    definition.gate_decision_map
  end

  def client_nodes_data
    definition.nodes.each_with_object({}) do |node, hash|
      node_id = node["id"]
      kind = node["kind"]
      checkpoints = Array(node["checkpoint_ids"])
      gate_decisions = definition.gate_decisions_for(node_id) if kind == "gateway"

      hash[node_id] = {
        "id" => node_id,
        "name" => node["name"],
        "kind" => kind,
        "stage" => node["stage"].presence || "lifecycle",
        "description" => node["description"],
        "checkpoints" => checkpoints,
        "service_task" => node["service_task"],
        "sli" => node["sli"],
        "runbook" => node["runbook"],
        "gate_decisions" => gate_decisions
      }
    end
  end

  def to_svg
    <<~SVG
      <svg id="bpmn-svg-canvas" viewBox="0 0 1180 540" style="width: 100%; min-width: 1050px; height: auto; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;" role="img" aria-label="Authoritative BPMN 2.0 Architectural Flow with Panoramic Gate Decisions">
        <defs>
          <marker id="arrow" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
            <path d="M 0 0 L 10 5 L 0 10 z" fill="#64748b" />
          </marker>
          <marker id="arrow-exit" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
            <path d="M 0 0 L 10 5 L 0 10 z" fill="#0f766e" />
          </marker>
          <marker id="arrow-error" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
            <path d="M 0 0 L 10 5 L 0 10 z" fill="#dc2626" />
          </marker>
        </defs>

        <!-- Lane 1: Ingress & Hydration Airlock -->
        <rect x="10" y="10" width="1160" height="112" rx="6" fill="#ffffff" stroke="#e2e8f0" stroke-width="1.5" />
        <rect x="10" y="10" width="1160" height="24" rx="6" fill="#f8fafc" />
        <text x="25" y="26" font-size="11" font-weight="700" fill="#475569" letter-spacing="0.5">LANE 1: INGRESS &amp; HYDRATION AIRLOCK (QUOTA-FREE SHA256 IDENTITY CHECK)</text>

        <!-- Lane 2: Quota-Free Metal GPU Enrichment & Title Quality Gate -->
        <rect x="10" y="132" width="1160" height="115" rx="6" fill="#ffffff" stroke="#e2e8f0" stroke-width="1.5" />
        <rect x="10" y="132" width="1160" height="24" rx="6" fill="#f0fdfa" />
        <text x="25" y="148" font-size="11" font-weight="700" fill="#0f766e" letter-spacing="0.5">LANE 2: LOCAL METAL GPU STT &amp; ENRICHMENT (TITLE REVIEW GATE)</text>

        <!-- Lane 3: Priority Ring Dispatch & Quota Ledger -->
        <rect x="10" y="257" width="1160" height="120" rx="6" fill="#ffffff" stroke="#e2e8f0" stroke-width="1.5" />
        <rect x="10" y="257" width="1160" height="24" rx="6" fill="#faf5ff" />
        <text x="25" y="273" font-size="11" font-weight="700" fill="#6d28d9" letter-spacing="0.5">LANE 3: MULTI-PLAYLIST ROUND-ROBIN DISPATCH &amp; DAILY QUOTA PREFLIGHT</text>

        <!-- Lane 4: Quota-Gated Publishing & Sovereign Archive -->
        <rect x="10" y="387" width="1160" height="140" rx="6" fill="#ffffff" stroke="#e2e8f0" stroke-width="1.5" />
        <rect x="10" y="387" width="1160" height="24" rx="6" fill="#f0fdf4" />
        <text x="25" y="403" font-size="11" font-weight="700" fill="#15803d" letter-spacing="0.5">LANE 4: QUOTA-GATED PUBLISHING, SOVEREIGN ARCHIVE &amp; CANONICAL TRANSLATION</text>

        <!-- Sequence Connectors: Lane 1 -->
        <line x1="66" y1="70" x2="93" y2="70" stroke="#94a3b8" stroke-width="2" marker-end="url(#arrow)" />
        <line x1="225" y1="70" x2="253" y2="70" stroke="#94a3b8" stroke-width="2" marker-end="url(#arrow)" />
        <line x1="390" y1="70" x2="418" y2="70" stroke="#94a3b8" stroke-width="2" marker-end="url(#arrow)" />

        <!-- Gate 1 (content_identity) Error Path to duplicate -->
        <line x1="462" y1="70" x2="518" y2="70" stroke="#dc2626" stroke-width="1.8" stroke-dasharray="4,3" marker-end="url(#arrow-error)" />
        <rect x="466" y="52" width="46" height="14" rx="3" fill="#fee2e2" />
        <text x="489" y="62" font-size="8" font-weight="700" fill="#991b1b" text-anchor="middle">error</text>

        <!-- Gate 1 (content_identity) Exit Path down to audio_extract in Lane 2 -->
        <path d="M 440 92 L 440 114 L 160 114 L 160 166" fill="none" stroke="#0f766e" stroke-width="2" marker-end="url(#arrow-exit)" />
        <rect x="250" y="106" width="130" height="16" rx="3" fill="#f0fdfa" stroke="#99f6e4" stroke-width="1" />
        <text x="315" y="117" font-size="8.5" font-weight="700" fill="#0f766e" text-anchor="middle">exit: unique content</text>

        <!-- Start to Global Offramps -->
        <path d="M 50 54 L 50 40 L 745 40 L 745 48" fill="none" stroke="#dc2626" stroke-width="1.5" stroke-dasharray="4,3" marker-end="url(#arrow-error)" />
        <path d="M 50 40 L 920 40 L 920 48" fill="none" stroke="#dc2626" stroke-width="1.5" stroke-dasharray="4,3" marker-end="url(#arrow-error)" />

        <!-- Sequence Connectors: Lane 2 -->
        <line x1="225" y1="190" x2="253" y2="190" stroke="#94a3b8" stroke-width="2" marker-end="url(#arrow)" />
        <line x1="400" y1="190" x2="428" y2="190" stroke="#94a3b8" stroke-width="2" marker-end="url(#arrow)" />
        <line x1="575" y1="190" x2="611" y2="190" stroke="#94a3b8" stroke-width="2" marker-end="url(#arrow)" />

        <!-- Gate 2 (title_review) Error Path to review_hold -->
        <line x1="657" y1="190" x2="718" y2="190" stroke="#dc2626" stroke-width="1.8" stroke-dasharray="4,3" marker-end="url(#arrow-error)" />
        <rect x="664" y="172" width="46" height="14" rx="3" fill="#fee2e2" />
        <text x="687" y="182" font-size="8" font-weight="700" fill="#991b1b" text-anchor="middle">error</text>

        <!-- Gate 2 (title_review) Exit Path down to round_robin_gate in Lane 3 -->
        <path d="M 635 212 L 635 238 L 170 238 L 170 296" fill="none" stroke="#0f766e" stroke-width="2" marker-end="url(#arrow-exit)" />
        <rect x="350" y="230" width="120" height="16" rx="3" fill="#f0fdfa" stroke="#99f6e4" stroke-width="1" />
        <text x="410" y="241" font-size="8.5" font-weight="700" fill="#0f766e" text-anchor="middle">exit: title approved</text>

        <!-- Sequence Connectors: Lane 3 -->
        <!-- Gate 3 (round_robin_gate) Error Path to round_robin_noop -->
        <line x1="192" y1="320" x2="258" y2="320" stroke="#dc2626" stroke-width="1.8" stroke-dasharray="4,3" marker-end="url(#arrow-error)" />
        <rect x="198" y="302" width="52" height="14" rx="3" fill="#fee2e2" />
        <text x="224" y="312" font-size="8" font-weight="700" fill="#991b1b" text-anchor="middle">error/noop</text>

        <!-- Gate 3 (round_robin_gate) Exit Path to quota_gate -->
        <path d="M 170 342 L 170 365 L 520 365 L 520 344" fill="none" stroke="#0f766e" stroke-width="2" marker-end="url(#arrow-exit)" />
        <rect x="270" y="357" width="160" height="16" rx="3" fill="#f0fdfa" stroke="#99f6e4" stroke-width="1" />
        <text x="350" y="368" font-size="8.5" font-weight="700" fill="#0f766e" text-anchor="middle">exit: candidate selected (FIFO)</text>

        <!-- Gate 4 (quota_gate) Error Path to quota_hold -->
        <line x1="542" y1="320" x2="618" y2="320" stroke="#dc2626" stroke-width="1.8" stroke-dasharray="4,3" marker-end="url(#arrow-error)" />
        <rect x="548" y="302" width="60" height="14" rx="3" fill="#fee2e2" />
        <text x="578" y="312" font-size="8" font-weight="700" fill="#991b1b" text-anchor="middle">error: quota</text>

        <!-- Gate 4 (quota_gate) Exit Path down to publication in Lane 4 -->
        <path d="M 520 342 L 520 375 L 180 375 L 180 433" fill="none" stroke="#0f766e" stroke-width="2" marker-end="url(#arrow-exit)" />
        <rect x="300" y="367" width="130" height="16" rx="3" fill="#f0fdfa" stroke="#99f6e4" stroke-width="1" />
        <text x="365" y="378" font-size="8.5" font-weight="700" fill="#0f766e" text-anchor="middle">exit: quota available</text>

        <!-- Sequence Connectors: Lane 4 -->
        <line x1="275" y1="458" x2="318" y2="458" stroke="#94a3b8" stroke-width="2" marker-end="url(#arrow)" />
        <line x1="520" y1="458" x2="560" y2="458" stroke="#0f766e" stroke-width="2" marker-end="url(#arrow-exit)" />

        <!-- ==================== LANE 1 NODES ==================== -->
        <!-- Start Event -->
        <g id="node-start" class="bpmn-node" onclick="inspectBpmnNode('start')" style="cursor: pointer;">
          <circle cx="50" cy="70" r="16" fill="#f0fdf4" stroke="#16a34a" stroke-width="2.5" class="node-box" />
          <polygon points="46,63 58,70 46,77" fill="#16a34a" />
          <text x="50" y="98" font-size="9" font-weight="700" fill="#16a34a" text-anchor="middle">Arrival</text>
        </g>

        <!-- Task: intake -->
        <g id="node-intake" class="bpmn-node" onclick="inspectBpmnNode('intake')" style="cursor: pointer;">
          <rect x="95" y="48" width="130" height="44" rx="6" fill="#ffffff" stroke="#cbd5e1" stroke-width="2" class="node-box" />
          <text x="160" y="65" font-size="10.5" font-weight="700" fill="#0f172a" text-anchor="middle">1. Intake Ingress</text>
          <text x="160" y="80" font-size="8" fill="#64748b" text-anchor="middle">pending/ 120s scan</text>
        </g>

        <!-- Task: hydration -->
        <g id="node-hydration" class="bpmn-node" onclick="inspectBpmnNode('hydration')" style="cursor: pointer;">
          <rect x="255" y="48" width="135" height="44" rx="6" fill="#ffffff" stroke="#cbd5e1" stroke-width="2" class="node-box" />
          <text x="322" y="65" font-size="10.5" font-weight="700" fill="#0f172a" text-anchor="middle">2. Hydration &amp; Check</text>
          <text x="322" y="80" font-size="8" fill="#64748b" text-anchor="middle">NVMe stage + ffprobe</text>
        </g>

        <!-- Gateway 1: content_identity -->
        <g id="node-content_identity" class="bpmn-node" onclick="inspectBpmnNode('content_identity')" style="cursor: pointer;">
          <polygon points="440,48 462,70 440,92 418,70" fill="#faf5ff" stroke="#7c3aed" stroke-width="2.2" class="node-box" />
          <text x="440" y="74" font-size="11" font-weight="800" fill="#6d28d9" text-anchor="middle">◇</text>
          <text x="440" y="42" font-size="8" font-weight="700" fill="#6d28d9" text-anchor="middle">entry: content_identity</text>
          <text x="440" y="104" font-size="7.5" font-weight="600" fill="#475569" text-anchor="middle">SHA256 Unique?</text>
        </g>

        <!-- End Event: duplicate -->
        <g id="node-duplicate" class="bpmn-node" onclick="inspectBpmnNode('duplicate')" style="cursor: pointer;">
          <rect x="520" y="48" width="135" height="44" rx="6" fill="#fef2f2" stroke="#dc2626" stroke-width="2" class="node-box" />
          <text x="587" y="65" font-size="10" font-weight="700" fill="#991b1b" text-anchor="middle">Duplicate Offramp</text>
          <text x="587" y="80" font-size="7.5" fill="#dc2626" text-anchor="middle">Linked to canonical asset</text>
        </g>

        <!-- Global Offramp: operator_cancel -->
        <g id="node-operator_cancel" class="bpmn-node" onclick="inspectBpmnNode('operator_cancel')" style="cursor: pointer;">
          <rect x="680" y="48" width="130" height="44" rx="6" fill="#fef2f2" stroke="#dc2626" stroke-width="1.8" class="node-box" />
          <text x="745" y="65" font-size="9.5" font-weight="700" fill="#991b1b" text-anchor="middle">Operator Cancel</text>
          <text x="745" y="80" font-size="7.5" fill="#dc2626" text-anchor="middle">Explicit offramp</text>
        </g>

        <!-- Global Offramp: worker_interrupt -->
        <g id="node-worker_interrupt" class="bpmn-node" onclick="inspectBpmnNode('worker_interrupt')" style="cursor: pointer;">
          <rect x="850" y="48" width="140" height="44" rx="6" fill="#fef2f2" stroke="#dc2626" stroke-width="1.8" class="node-box" />
          <text x="920" y="65" font-size="9.5" font-weight="700" fill="#991b1b" text-anchor="middle">Worker Interrupt</text>
          <text x="920" y="80" font-size="7.5" fill="#dc2626" text-anchor="middle">POSIX signal recovery</text>
        </g>

        <!-- ==================== LANE 2 NODES ==================== -->
        <!-- Task: audio_extract -->
        <g id="node-audio_extract" class="bpmn-node" onclick="inspectBpmnNode('audio_extract')" style="cursor: pointer;">
          <rect x="95" y="168" width="130" height="44" rx="6" fill="#ffffff" stroke="#cbd5e1" stroke-width="2" class="node-box" />
          <text x="160" y="185" font-size="10.5" font-weight="700" fill="#0f172a" text-anchor="middle">3. Extract Audio</text>
          <text x="160" y="200" font-size="8" fill="#64748b" text-anchor="middle">16kHz Mono WAV</text>
        </g>

        <!-- Task: local_transcription -->
        <g id="node-local_transcription" class="bpmn-node" onclick="inspectBpmnNode('local_transcription')" style="cursor: pointer;">
          <rect x="255" y="168" width="145" height="44" rx="6" fill="#ffffff" stroke="#cbd5e1" stroke-width="2" class="node-box" />
          <text x="327" y="185" font-size="10.5" font-weight="700" fill="#0f172a" text-anchor="middle">4. Metal Whisper STT</text>
          <text x="327" y="200" font-size="8" fill="#64748b" text-anchor="middle">RTF &lt; 0.15 Apple GPU</text>
        </g>

        <!-- Task: enrichment -->
        <g id="node-enrichment" class="bpmn-node" onclick="inspectBpmnNode('enrichment')" style="cursor: pointer;">
          <rect x="430" y="168" width="145" height="44" rx="6" fill="#ffffff" stroke="#cbd5e1" stroke-width="2" class="node-box" />
          <text x="502" y="185" font-size="10.5" font-weight="700" fill="#0f172a" text-anchor="middle">5. Metadata &amp; Cadence</text>
          <text x="502" y="200" font-size="8" fill="#64748b" text-anchor="middle">Zero em dash clean</text>
        </g>

        <!-- Gateway 2: title_review -->
        <g id="node-title_review" class="bpmn-node" onclick="inspectBpmnNode('title_review')" style="cursor: pointer;">
          <polygon points="635,168 657,190 635,212 613,190" fill="#faf5ff" stroke="#7c3aed" stroke-width="2.2" class="node-box" />
          <text x="635" y="194" font-size="11" font-weight="800" fill="#6d28d9" text-anchor="middle">◇</text>
          <text x="635" y="162" font-size="8" font-weight="700" fill="#6d28d9" text-anchor="middle">entry: title_review_gate</text>
          <text x="635" y="224" font-size="7.5" font-weight="600" fill="#475569" text-anchor="middle">Approved Title?</text>
        </g>

        <!-- End Event: review_hold -->
        <g id="node-review_hold" class="bpmn-node" onclick="inspectBpmnNode('review_hold')" style="cursor: pointer;">
          <rect x="720" y="168" width="140" height="44" rx="6" fill="#fffbeb" stroke="#d97706" stroke-width="2" class="node-box" />
          <text x="790" y="185" font-size="10" font-weight="700" fill="#b45309" text-anchor="middle">Review Hold</text>
          <text x="790" y="200" font-size="7.5" fill="#d97706" text-anchor="middle">Awaiting operator review</text>
        </g>

        <!-- ==================== LANE 3 NODES ==================== -->
        <!-- Gateway 3: round_robin_gate -->
        <g id="node-round_robin_gate" class="bpmn-node" onclick="inspectBpmnNode('round_robin_gate')" style="cursor: pointer;">
          <polygon points="170,296 194,320 170,344 146,320" fill="#faf5ff" stroke="#7c3aed" stroke-width="2.2" class="node-box" />
          <text x="170" y="324" font-size="11" font-weight="800" fill="#6d28d9" text-anchor="middle">◇</text>
          <text x="170" y="290" font-size="8" font-weight="700" fill="#6d28d9" text-anchor="middle">entry: round_robin_gate</text>
          <text x="170" y="356" font-size="7.5" font-weight="600" fill="#475569" text-anchor="middle">Priority Ring Ready?</text>
        </g>

        <!-- End Event: round_robin_noop -->
        <g id="node-round_robin_noop" class="bpmn-node" onclick="inspectBpmnNode('round_robin_noop')" style="cursor: pointer;">
          <rect x="260" y="298" width="170" height="44" rx="6" fill="#f8fafc" stroke="#64748b" stroke-width="1.8" stroke-dasharray="4,2" class="node-box" />
          <text x="345" y="315" font-size="9.5" font-weight="700" fill="#475569" text-anchor="middle">Deterministic NOOP</text>
          <text x="345" y="330" font-size="7.5" fill="#64748b" text-anchor="middle">Empty playlist proof stored</text>
        </g>

        <!-- Gateway 4: quota_gate -->
        <g id="node-quota_gate" class="bpmn-node" onclick="inspectBpmnNode('quota_gate')" style="cursor: pointer;">
          <polygon points="520,296 544,320 520,344 496,320" fill="#faf5ff" stroke="#7c3aed" stroke-width="2.2" class="node-box" />
          <text x="520" y="324" font-size="11" font-weight="800" fill="#6d28d9" text-anchor="middle">◇</text>
          <text x="520" y="290" font-size="8" font-weight="700" fill="#6d28d9" text-anchor="middle">entry: quota_gate</text>
          <text x="520" y="356" font-size="7.5" font-weight="600" fill="#475569" text-anchor="middle">Quota Ledger OK?</text>
        </g>

        <!-- End Event: quota_hold -->
        <g id="node-quota_hold" class="bpmn-node" onclick="inspectBpmnNode('quota_hold')" style="cursor: pointer;">
          <rect x="620" y="298" width="150" height="44" rx="6" fill="#faf5ff" stroke="#7c3aed" stroke-width="2" class="node-box" />
          <text x="695" y="315" font-size="10" font-weight="700" fill="#6d28d9" text-anchor="middle">Quota Deferred</text>
          <text x="695" y="330" font-size="7.5" fill="#7c3aed" text-anchor="middle">Halted until 00:00 PT reset</text>
        </g>

        <!-- ==================== LANE 4 NODES ==================== -->
        <!-- Task: publication -->
        <g id="node-publication" class="bpmn-node" onclick="inspectBpmnNode('publication')" style="cursor: pointer;">
          <rect x="95" y="435" width="180" height="46" rx="6" fill="#ffffff" stroke="#cbd5e1" stroke-width="2" class="node-box" />
          <text x="185" y="453" font-size="10.5" font-weight="700" fill="#0f172a" text-anchor="middle">6. YouTube Resumable Upload</text>
          <text x="185" y="468" font-size="8" fill="#64748b" text-anchor="middle">Video insert call + VTT captions</text>
        </g>

        <!-- Task: canonical_transcription -->
        <g id="node-canonical_transcription" class="bpmn-node" onclick="inspectBpmnNode('canonical_transcription')" style="cursor: pointer;">
          <rect x="320" y="435" width="200" height="46" rx="6" fill="#ffffff" stroke="#cbd5e1" stroke-width="2" class="node-box" />
          <text x="420" y="453" font-size="10.5" font-weight="700" fill="#0f172a" text-anchor="middle">7. Canonical Enqueue</text>
          <text x="420" y="468" font-size="8" fill="#64748b" text-anchor="middle">zdots transcription pipeline</text>
        </g>

        <!-- End Event: end -->
        <g id="node-end" class="bpmn-node" onclick="inspectBpmnNode('end')" style="cursor: pointer;">
          <circle cx="580" cy="458" r="18" fill="#f0fdf4" stroke="#15803d" stroke-width="3" class="node-box" />
          <circle cx="580" cy="458" r="13" fill="#15803d" />
          <text x="580" y="492" font-size="9" font-weight="700" fill="#15803d" text-anchor="middle">Complete</text>
        </g>
      </svg>
    SVG
  end
end
