# frozen_string_literal: true

require_relative "pipeline_config_service"

# Single source of truth for Ramblin' & AImblin' episode studio configuration:
# series identity, canonical storage roots, policy identifiers, and narration
# defaults. Eliminates duplicated path/policy literals across episode_* services.
module EpisodeConfig
  REPO_ROOT = File.expand_path("../..", __dir__)
  STORAGE_DIR = File.join(REPO_ROOT, "storage")
  SCHEMAS_DIR = File.join(REPO_ROOT, "docs", "schemas")

  SERIES_SLUG = "ramblin-aimblin"
  SITE_URL_HOST = "www.just3ws.com"
  PLAYLIST_ID = "PLBL0frEzrqqQ"
  TIMEZONE = "America/Chicago"

  STORAGE_PATHS = {
    source_catalog: File.join(STORAGE_DIR, "episode-source-catalog.json"),
    source_catalog_lock: File.join(STORAGE_DIR, ".episode-source-catalog.lock"),
    source_content: File.join(STORAGE_DIR, "episode-source-content"),
    source_draws: File.join(STORAGE_DIR, "episode-source-draws.jsonl"),
    research_runs: File.join(STORAGE_DIR, "episode-research-runs"),
    package_drafts: File.join(STORAGE_DIR, "episode-package-drafts"),
    daily_cycles: File.join(STORAGE_DIR, "episode-daily-cycles"),
    render_inputs: File.join(STORAGE_DIR, "episode-render-inputs"),
    render_bundles: File.join(STORAGE_DIR, "episode-render-bundles"),
    render_holds: File.join(STORAGE_DIR, "episode-render-holds"),
    pd_assets: File.join(STORAGE_DIR, "episode-pd-assets"),
    pair_preflights: File.join(STORAGE_DIR, "episode-pair-preflights"),
    pair_releases: File.join(STORAGE_DIR, "episode_pair_releases")
  }.freeze

  POLICIES = {
    source_review: "ramblin-aimblin-source-review-v1",
    artifact_review: "ramblin-aimblin-artifact-review-v1",
    claim_verification: "ramblin-aimblin-verbatim-claims-v1",
    pipeline_release: "ramblin-aimblin-pipeline-release-v1",
    public_source_review: "public-source-review-v1"
  }.freeze

  MIKE_VOICE_ID = "mike:chatterbox"
  MIKE_VOICE_MODEL = "mlx-community/chatterbox-turbo-fp16"
  MIKE_VOICE_REF_DEFAULT = File.expand_path(
    "~/ai/media-pipeline/just3ws-mike/the-sound-above/assets/voice-corpus/h2n-calm-reflective-ref.wav"
  )

  ALLOWED_VOICES = [
    "en-us",
    "macos:Zoe (Premium)",
    "macos:Samantha",
    "macos:Daniel (English (UK))",
    MIKE_VOICE_ID
  ].freeze

  module_function

  def storage_path(key)
    STORAGE_PATHS.fetch(key)
  end

  def schema_path(filename)
    File.join(SCHEMAS_DIR, filename)
  end

  def policy_id(key)
    POLICIES.fetch(key)
  end

  def default_narration_voice
    PipelineConfigService.env_val("EPISODE_NARRATION_VOICE") || "macos:Zoe (Premium)"
  end
end
