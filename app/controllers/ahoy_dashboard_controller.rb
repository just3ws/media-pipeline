# frozen_string_literal: true

class AhoyDashboardController < ApplicationController
  def index
    @total_visits = Ahoy::Visit.count
    @total_events = Ahoy::Event.count
    @unique_visitors = Ahoy::Visit.distinct.count(:visitor_token)
    @visits_today = Ahoy::Visit.where("started_at >= ?", Time.current.beginning_of_day).count
    @visits_7d = Ahoy::Visit.where("started_at >= ?", 7.days.ago).count

    # Trend charts (using group by date in PostgreSQL)
    @visits_timeline = Ahoy::Visit.where("started_at >= ?", 30.days.ago)
                                  .group("DATE(started_at)")
                                  .count
                                  .transform_keys { |k| k.to_s }

    @events_timeline = Ahoy::Event.where("time >= ?", 30.days.ago)
                                  .group("DATE(time)")
                                  .count
                                  .transform_keys { |k| k.to_s }

    # Breakdown distributions
    @browsers = Ahoy::Visit.where.not(browser: [nil, ""]).group(:browser).order("count_all DESC").limit(6).count
    @os_systems = Ahoy::Visit.where.not(os: [nil, ""]).group(:os).order("count_all DESC").limit(6).count
    @devices = Ahoy::Visit.where.not(device_type: [nil, ""]).group(:device_type).count
    @top_sources = Ahoy::Visit.where.not(referring_domain: [nil, ""]).group(:referring_domain).order("count_all DESC").limit(8).count
    @top_pages = Ahoy::Visit.where.not(landing_page: [nil, ""]).group(:landing_page).order("count_all DESC").limit(8).count
    @top_events = Ahoy::Event.group(:name).order("count_all DESC").limit(8).count

    @jaeger_url = PipelineConfigService.jaeger_url
    @filter_trace_id = params[:trace_id].presence
    @filter_visit_token = params[:visit_token].presence
    @trace_correlated_visits = Ahoy::Visit.where.not(trace_id: [nil, ""]).count
    @trace_correlated_events = Ahoy::Event.where.not(trace_id: [nil, ""]).count

    # Recent Feeds (optionally filtered by trace_id or visit_token for Jaeger <-> Ahoy mapping)
    visits_scope = Ahoy::Visit.order(started_at: :desc)
    visits_scope = visits_scope.where(trace_id: @filter_trace_id) if @filter_trace_id
    visits_scope = visits_scope.where(visit_token: @filter_visit_token) if @filter_visit_token
    @recent_visits = visits_scope.limit(15)

    events_scope = Ahoy::Event.includes(:visit).order(time: :desc)
    events_scope = events_scope.where(trace_id: @filter_trace_id) if @filter_trace_id
    if @filter_visit_token
      events_scope = events_scope.joins(:visit).where(ahoy_visits: { visit_token: @filter_visit_token })
    end
    @recent_events = events_scope.limit(15)
  end
end
