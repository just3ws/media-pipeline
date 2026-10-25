# frozen_string_literal: true

require "json"
require "yaml"

class SoundAboveCurriculumService
  DATA_PATH = Rails.root.join("data/sound_above_sequence.json")
  EPISODES_DIR = Rails.root.join("data/episodes")

  def self.sequence
    @sequence ||= begin
      if File.exist?(DATA_PATH)
        JSON.parse(File.read(DATA_PATH))
      else
        { "episodes" => [] }
      end
    end
  end

  def self.episodes
    sequence["episodes"] || []
  end

  def self.dossiers
    @dossiers ||= begin
      dossiers_map = {}
      if Dir.exist?(EPISODES_DIR)
        Dir.glob(File.join(EPISODES_DIR, "*.yml")).each do |yml_path|
          data = YAML.safe_load(File.read(yml_path), permitted_classes: [Date, Time]) rescue {}
          ep_key = data["episode"].to_s
          dossiers_map[ep_key] = data
          if data["errata_slug"].present?
            dossiers_map[data["errata_slug"].to_s] = data
          end
        end
      end
      dossiers_map
    end
  end

  def self.find_episode(num_or_slug)
    key = num_or_slug.to_s
    episodes.find { |e| e["number"].to_s == key || e["slug"] == key }
  end

  def self.teleprompter_acts_for(num_or_slug)
    key = num_or_slug.to_s
    ep = find_episode(key) || {}
    dossier = dossiers[key] || (ep["slug"].present? ? dossiers[ep["slug"]] : {}) || {}
    custom = dossier["teleprompter_script"] || {}

    ep_num = ep["number"] || key
    interviewee = ep["interviewee"] || "Featured Guest"
    conference = ep["conference"] || "Archive Recording"
    era_name = ep["era_name"] || "The Software Craftsmanship Era"
    chicago_ctx = ep["chicago_context"] || ""
    inquiry = ep["sound_above_inquiry"] || ""
    ai_parallel = ep["ai_era_parallel"] || ""
    resolved_yt = ep["resolved_youtube_id"] || ep["youtube_video_id"] || ""

    act1 = custom["act_1"] || (key == "0" ?
      "Welcome to The Sound Above: Minus Zero. I am Mike Hall. In October 2026, I walked out underneath 345,000-volt transmission lines in Northern Illinois with a smartphone to record some thoughts on software craftsmanship and identity. When I checked the footage back at my desk, the audio sounded completely destroyed: deafening 60 Hz electromagnetic hum, corona arcing, and an apparent three-and-a-half-minute clock drift. Trashing the footage and reshooting is the standard advice. But working through that recording became a living case study in what happens when we lean on modern AI models, and why the bottleneck in engineering is never generation: it is verification." :
      "Welcome back to The Sound Above. I am Mike Hall. Today we enter #{era_name}. Before automated code synthesis and agent workflows, developers met face to face to establish standards of craftsmanship. Today we rewatch Episode #{ep_num}: #{interviewee} from #{conference}.")

    act2 = custom["act_2"] || chicago_ctx
    act3 = custom["act_3"] || "#{inquiry} What principles guided #{interviewee} when this conversation was recorded? How do those lessons inform the software systems we design today?"
    act4 = custom["act_4"] || "Roll archive footage (YouTube ID: #{resolved_yt}). Watch for the unvarnished hallway exchanges, the emphasis on craft over speed, and the sheer enthusiasm of engineers taking responsibility for their software."
    act5 = custom["act_5"] || "#{ai_parallel} When implementation is cheap, verification and clarity become everything. We cannot accept the mirage of competence. Let us examine the terminal contracts directly."
    next_ep = (ep_num.to_i % 35) + 1
    act6 = custom["act_6"] || "Thank you for joining today's session. Full transcripts, provenance notes, and companion research are available at just3ws.com. To help underwrite our independent compute, hosting, and digital archive preservation, support us on Patreon at patreon.com/whoistechcmty. In our next broadcast, we explore Episode #{next_ep}. Until next time, keep your feedback loops fast and your code humane."

    [
      { act: 1, title: "Cold Open & Personal Grounding", scene: "01. Starting Soon -> 02. Monologue", timing: "00:00 - 03:00", prompt: act1.to_s.strip },
      { act: 2, title: "Setting the Historical Scene", scene: "02. Monologue / Full Camera", timing: "03:00 - 08:00", prompt: act2.to_s.strip },
      { act: 3, title: "The Core Inquiry: The Sound Above", scene: "02. Monologue -> 04. Split Screen", timing: "08:00 - 14:00", prompt: act3.to_s.strip },
      { act: 4, title: "Hallway Rewatch & Video Reaction", scene: "04. Split Screen -> 03. Hallway Tape Full", timing: "14:00 - 24:00", prompt: act4.to_s.strip },
      { act: 5, title: "The Modern Parallel: AI Era Grounding", scene: "02. Monologue / Full Camera", timing: "24:00 - 28:00", prompt: act5.to_s.strip },
      { act: 6, title: "Outro, Provenance & Patreon Closing", scene: "02. Monologue -> 05. Credits Crawl", timing: "28:00 - 30:00", prompt: act6.to_s.strip }
    ]
  end
end
