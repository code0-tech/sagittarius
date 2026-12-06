# frozen_string_literal: true

module CLOUD
  module Types
    module NamespaceType
      extend ActiveSupport::Concern

      prepended do
        field :licenses, ::Types::LicenseType.connection_type,
              null: false,
              description: '(Cloud only) Licenses of the namespace'

        field :current_license, ::Types::LicenseType,
              null: true,
              description: '(Cloud only) Currently active license of the namespace'

        field :storage_available_bytes, ::Types::BigIntType,
              null: false,
              description: '(Cloud only) Remaining storage available, in bytes'
        field :storage_quota_bytes, ::Types::BigIntType,
              null: false,
              description: '(Cloud only) Total storage the namespace may use, in bytes'
        field :storage_used_bytes, ::Types::BigIntType,
              null: false,
              description: '(Cloud only) Committed storage currently used, in bytes'

        expose_abilities %i[
          create_license
          read_namespace_ownership
        ]
      end
    end
  end
end
