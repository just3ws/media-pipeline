# frozen_string_literal: true

# Configure Mission Control Jobs for local media-pipeline operator
# Disable HTTP basic authentication for localhost single-operator environment
MissionControl::Jobs.http_basic_auth_enabled = false
