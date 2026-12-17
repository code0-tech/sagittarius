# frozen_string_literal: true

FactoryBot.define do
  factory :storage_folder do
    project factory: %i[namespace_project]
    sequence(:name) { |n| "folder-#{n}" }
  end
end
