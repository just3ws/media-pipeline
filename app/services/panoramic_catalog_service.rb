# frozen_string_literal: true

require "json"
require "open3"
require "yaml"

class PanoramicCatalogService
  CATALOG_PATH = Rails.root.join("config/panoramic_catalog.yml")
  IDENTIFIER_PATTERN = /\A[a-z][a-z0-9_-]*(?:\/[a-z0-9][a-z0-9._-]*)+\z/
  GITHUB_URL_PATTERN = %r{\Ahttps://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/blob/([A-Za-z0-9._-]+)/(.+)#L(\d+)(?:-L(\d+))?\z}

  class InvalidCatalog < StandardError; end

  attr_reader :catalog

  def self.load(path: CATALOG_PATH)
    new(YAML.safe_load_file(path, aliases: false))
  end

  def initialize(catalog)
    @catalog = catalog.deep_stringify_keys
    validate!
  end

  def as_json
    registry = catalog.deep_dup
    %w[communities domains assets].each do |collection|
      registry[collection] = registry.fetch(collection).map do |resource|
        states = resource.fetch("responsibilities").transform_values do |value|
          case value.to_s.downcase
          when "", "unassigned" then "unassigned"
          when "unknown", "unspecified" then "unknown"
          else "assigned"
          end
        end
        source_evidence = resource.fetch("sources", []).map { |source| source_evidence_for(source) }
        resource.merge("responsibility_states" => states, "source_evidence" => source_evidence)
      end
    end
    registry.merge(
      "outcome_contract" => PanoramicOutcomeContractService.load.as_json,
      "source_revision_report" => source_revision_report
    )
  end

  def to_json(*args)
    JSON.pretty_generate(as_json, *args)
  end

  def validate!
    validate_root!
    resources = all_resources
    validate_unique_ids!(resources)
    validate_communities_and_domains!(resources)
    validate_assets!(resources)
    validate_relations!(resources)
    validate_flow_contracts!
    PanoramicOutcomeContractService.load
    self
  end

  private

  def validate_root!
    raise InvalidCatalog, "schema_version must be 1" unless catalog["schema_version"] == 1
    raise InvalidCatalog, "registry_id is required" if catalog["registry_id"].blank?
    raise InvalidCatalog, "reviewed_source_revision is required" if catalog["reviewed_source_revision"].blank?
    unless catalog["reviewed_source_revision"].match?(/\A[0-9a-f]{40}\z/) &&
        %w[reviewed_local_pending_publication published].include?(catalog["source_revision_state"])
      raise InvalidCatalog, "source revision status is invalid"
    end
    raise InvalidCatalog, "GitHub line anchors must pin the reviewed source revision" unless
      catalog["github_source_ref"] == catalog["reviewed_source_revision"]
    if catalog["source_revision_state"] == "published" &&
        catalog["published_source_revision"] != catalog["reviewed_source_revision"]
      raise InvalidCatalog, "published source revision must match reviewed source revision"
    end
    unless catalog["deployed_source_revision"] == "unknown" ||
        catalog["deployed_source_revision"].to_s.match?(/\A[0-9a-f]{40}\z/)
      raise InvalidCatalog, "deployed source revision must be an exact SHA or explicitly unknown"
    end

    %w[communities domains asset_types lifecycles responsibility_roles relation_types assets relations].each do |key|
      raise InvalidCatalog, "#{key} must be an array" unless catalog[key].is_a?(Array)
    end
  end

  def all_resources
    catalog.values_at("communities", "domains", "assets").flatten
  end

  def validate_unique_ids!(resources)
    ids = resources.map { |resource| resource.fetch("id") }
    raise InvalidCatalog, "resource IDs must be unique" unless ids.uniq.length == ids.length
    raise InvalidCatalog, "resource IDs must be canonical" unless ids.all? { |id| id.match?(IDENTIFIER_PATTERN) }
  end

  def validate_communities_and_domains!(resources)
    community_ids = catalog.fetch("communities").map { |community| community.fetch("id") }
    catalog.fetch("domains").each do |domain|
      raise InvalidCatalog, "unknown community for #{domain.fetch('id')}" unless community_ids.include?(domain["community_id"])
      validate_lifecycle!(domain)
      validate_responsibilities!(domain)
    end
    resources.select { |resource| resource.key?("lifecycle") }.each { |resource| validate_lifecycle!(resource) }
  end

  def validate_assets!(resources)
    domain_ids = catalog.fetch("domains").map { |domain| domain.fetch("id") }
    allowed_types = catalog.fetch("asset_types")

    catalog.fetch("assets").each do |asset|
      raise InvalidCatalog, "unknown asset type for #{asset.fetch('id')}" unless allowed_types.include?(asset["type"])
      raise InvalidCatalog, "unknown domain for #{asset.fetch('id')}" unless domain_ids.include?(asset["domain_id"])
      raise InvalidCatalog, "attributes must separate curated and harvested values for #{asset.fetch('id')}" unless
        asset.dig("attributes", "curated").is_a?(Hash) && asset.dig("attributes", "harvested").is_a?(Hash)

      validate_responsibilities!(asset)
      validate_sources!(asset)
    end
  end

  def validate_lifecycle!(resource)
    return if catalog.fetch("lifecycles").include?(resource["lifecycle"])

    raise InvalidCatalog, "invalid lifecycle for #{resource.fetch('id')}"
  end

  def validate_responsibilities!(resource)
    roles = catalog.fetch("responsibility_roles")
    values = resource.fetch("responsibilities")
    unknown_roles = values.keys - roles
    raise InvalidCatalog, "unknown responsibility role(s) for #{resource.fetch('id')}: #{unknown_roles.join(', ')}" if unknown_roles.any?
    raise InvalidCatalog, "owner responsibility is required for #{resource.fetch('id')}" if values["owner"].blank?
  end

  def validate_sources!(asset)
    raise InvalidCatalog, "source reference required for #{asset.fetch('id')}" if asset.fetch("sources", []).empty?

    asset.fetch("sources").each do |source|
      path = source.fetch("path")
      start_line = Integer(source.fetch("start_line"))
      end_line = Integer(source.fetch("end_line"))
      match = source.fetch("url").match(GITHUB_URL_PATTERN)
      unless match && match[1] == source.fetch("repo") && match[2] == catalog.fetch("github_source_ref") && match[3] == path &&
          Integer(match[4]) == start_line && Integer(match[5] || match[4]) == end_line && start_line.positive? && end_line >= start_line
        raise InvalidCatalog, "source URL and line range must match #{source.fetch('repo')}/#{path}"
      end

      raise InvalidCatalog, "source path must be repository-relative: #{path}" if
        Pathname.new(path).absolute? || Pathname.new(path).each_filename.include?("..")
    end
  rescue KeyError, ArgumentError, TypeError => error
    raise InvalidCatalog, "invalid source reference for #{asset.fetch('id')}: #{error.message}"
  end

  def validate_relations!(resources)
    ids = resources.map { |resource| resource.fetch("id") }
    relation_types = catalog.fetch("relation_types")
    catalog.fetch("relations").each do |relation|
      unless ids.include?(relation["from"]) && ids.include?(relation["to"]) && relation_types.include?(relation["type"])
        raise InvalidCatalog, "invalid relation: #{relation.inspect}"
      end
    end
  end

  def validate_flow_contracts!
    catalog.fetch("assets").select { |asset| asset["type"] == "workflow_contract" }.each do |asset|
      flow_id = asset.dig("attributes", "harvested", "flow_id")
      definition = PanoramicFlowRegistry.fetch(flow_id)
      expected_version = Integer(asset.dig("attributes", "harvested", "contract_version"))
      expected_workflow_id = asset.dig("attributes", "harvested", "workflow_id")
      unless definition.contract_version == expected_version && definition.workflow_id == expected_workflow_id
        raise InvalidCatalog, "contract version drift for #{asset.fetch('id')}"
      end
      expected_path = "config/panoramic_flows/#{flow_id}.yml"
      unless asset.fetch("sources", []).any? { |source| source["path"] == expected_path }
        raise InvalidCatalog, "source path drift for #{asset.fetch('id')}"
      end
    rescue PanoramicFlowRegistry::UnknownFlow
      raise InvalidCatalog, "workflow contract is missing from source: #{flow_id}"
    end
  end

  def source_revision_report
    deployed_revision = runtime_deployed_source_revision
    {
      "reviewed_source_revision" => catalog.fetch("reviewed_source_revision"),
      "published_source_revision" => catalog["published_source_revision"],
      "published_state" => catalog.fetch("source_revision_state"),
      "deployed_source_revision" => deployed_revision,
      "deployment_relation" => deployment_relation(deployed_revision),
      "asset_source_states" => catalog.fetch("assets").to_h do |asset|
        [asset.fetch("id"), asset.fetch("sources", []).map { |source| source_evidence_for(source) }]
      end
    }
  end

  def source_evidence_for(source)
    path = source.fetch("path")
    revision = catalog.fetch("reviewed_source_revision")
    reviewed_text, _, reviewed_status = Open3.capture3("git", "-C", Rails.root.to_s, "show", "#{revision}:#{path}")
    local_path = Rails.root.join(path)
    immutable_state = reviewed_status.success? ? "present_at_reviewed_revision" : "missing_at_reviewed_revision"
    reviewed_line_range_state = if !reviewed_status.success?
      "unavailable"
    elsif Integer(source.fetch("end_line")) > reviewed_text.lines.length
      "out_of_bounds"
    else
      "valid"
    end
    local_state = if !local_path.file?
      "missing_locally"
    elsif Integer(source.fetch("end_line")) > File.foreach(local_path).count
      "line_range_out_of_bounds"
    else
      _, _, diff_status = Open3.capture3("git", "-C", Rails.root.to_s, "diff", "--quiet", revision, "--", path)
      diff_status.success? ? "matches_reviewed_revision" : "changed_since_review"
    end
    {
      "path" => path,
      "start_line" => Integer(source.fetch("start_line")),
      "end_line" => Integer(source.fetch("end_line")),
      "url" => source.fetch("url"),
      "immutable_state" => immutable_state,
      "reviewed_line_range_state" => reviewed_line_range_state,
      "local_state" => local_state,
      "publication_state" => catalog.fetch("source_revision_state"),
      "deployment_relation" => deployment_relation(runtime_deployed_source_revision),
      "reviewed_line_count" => reviewed_text.lines.length,
      "local_line_count" => local_path.file? ? File.foreach(local_path).count : nil
    }
  end

  def runtime_deployed_source_revision
    ENV["APP_REVISION"].presence ||
      (Rails.env.test? ? nil : PanoramicTrailService.current_code_revision) ||
      catalog.fetch("deployed_source_revision")
  end

  def deployment_relation(deployed)
    return "unknown" if deployed == "unknown"
    return "matches_reviewed" if deployed == catalog.fetch("reviewed_source_revision")

    "differs_from_reviewed"
  end
end
