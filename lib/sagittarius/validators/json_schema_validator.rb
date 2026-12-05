# frozen_string_literal: true

# Heavily inspired by the implementation of GitLab
# (https://gitlab.com/gitlab-org/gitlab/-/blob/d81c871959acc16f2433b44363a2dfa91ed0e362/app/validators/json_schema_validator.rb)
# which is licensed under a modified version of the MIT license which can be found at
# https://gitlab.com/gitlab-org/gitlab/-/blob/d81c871959acc16f2433b44363a2dfa91ed0e362/LICENSE
#
# The code might have been modified to accommodate for the needs of this project
module Sagittarius
  module Validators
    class JsonSchemaValidator < ActiveModel::EachValidator
      class FilenameError < StandardError
      end
      BASE_DIRECTORY = %w[app models json_schemas].freeze

      def initialize(options)
        raise ArgumentError, "Expected 'filename' as an argument" unless options[:filename]

        @base_directory = options.delete(:base_directory) || BASE_DIRECTORY

        super
      end

      def validate_each(record, attribute, value)
        value = JSON.parse(JSON.dump(value)) if options[:hash_conversion] == true
        value = JSON.parse(value.to_s) if options[:parse_json] == true && !value.nil?

        errors = JSONSchemer.schema(schema_path).validate(value).pluck('error').compact

        record.errors.add(attribute, errors.join(', ')) unless errors.empty?
      end

      private

      attr_reader :base_directory

      def schema_path
        @schema_path ||= Rails.root.join(*base_directory, filename_with_extension)
      end

      def filename_with_extension
        "#{options[:filename]}.json"
      end
    end
  end
end
