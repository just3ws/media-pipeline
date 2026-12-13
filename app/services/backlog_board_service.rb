# frozen_string_literal: true

require "yaml"

# Parses MrLesk/Backlog.md task files directly from disk for the /backlog UI
# without spawning subprocesses on page load.
class BacklogBoardService
  STATUS_ORDER = ["In Progress", "To Do", "Done"].freeze
  PRIORITY_RANK = { "high" => 0, "medium" => 1, "low" => 2 }.freeze

  def initialize(backlog_root: Rails.root.join("backlog"))
    @backlog_root = Pathname.new(backlog_root)
  end

  def call(label_filter: nil)
    tasks = load_tasks
    if label_filter.present?
      tasks = tasks.select { |t| t[:labels].include?(label_filter.to_s) }
    end

    grouped = STATUS_ORDER.index_with { [] }
    tasks.each do |task|
      bucket = grouped.key?(task[:status]) ? task[:status] : "To Do"
      grouped[bucket] << task
    end

    {
      total: tasks.size,
      counts: grouped.transform_values(&:size),
      columns: grouped,
      labels: tasks.flat_map { |t| t[:labels] }.uniq.sort
    }
  end

  private

  def load_tasks
    files = Dir.glob(@backlog_root.join("tasks", "*.md").to_s) +
            Dir.glob(@backlog_root.join("completed", "*.md").to_s)

    files.filter_map { |path| parse_task(path) }.sort_by do |t|
      [
        PRIORITY_RANK.fetch(t[:priority].to_s.downcase, 3),
        t[:ordinal].to_i,
        t[:id].to_s
      ]
    end
  end

  def parse_task(path)
    content = File.read(path)
    match = content.match(/\A---\s*\n(.*?)\n---\s*\n(.*)\z/m)
    return nil unless match

    meta = YAML.safe_load(match[1], permitted_classes: [Date, Time]) || {}
    body = match[2]

    ac_items = body.scan(/^- \[([ xX])\] (.+)$/).map do |checked, text|
      { done: checked.downcase == "x", text: text.strip }
    end

    desc_match = body.match(/## Description\s*\n+<!-- SECTION:DESCRIPTION:BEGIN -->\s*\n(.*?)\n<!-- SECTION:DESCRIPTION:END -->/m)
    description = desc_match ? desc_match[1].strip : ""

    {
      id: meta["id"].to_s,
      title: meta["title"].to_s,
      status: normalize_status(meta["status"], path),
      priority: meta["priority"].to_s.downcase.presence || "medium",
      labels: Array(meta["labels"]).map(&:to_s),
      ordinal: meta["ordinal"] || 999_999,
      due_date: meta["due_date"]&.to_s,
      description: description,
      ac_items: ac_items,
      ac_done: ac_items.count { |i| i[:done] },
      ac_total: ac_items.size,
      file: File.basename(path)
    }
  rescue StandardError
    nil
  end

  def normalize_status(raw, path)
    return "Done" if path.include?("/completed/")

    val = raw.to_s.strip
    return val if STATUS_ORDER.include?(val)

    "To Do"
  end
end
