# frozen_string_literal: true

module CLOUD
  module Namespace
    extend ActiveSupport::Concern
    include Code0::ZeroTrack::Memoize

    # Quota for a namespace whose license does not restrict storage (or that has no license).
    FREE_STORAGE_QUOTA_BYTES = 1.gigabyte

    prepended do
      has_many :licenses, inverse_of: :namespace
      has_many :usage_limit_notifications, inverse_of: :namespace
    end

    def current_license
      memoize(:current_license) do
        ::License.current_for_namespace(self)
      end
    end

    # Only committed objects count against the quota; pending uploads do not.
    def storage_used_bytes
      storage_objects.status_committed.sum(:byte_size)
    end

    # The quota comes from the namespace's active license; a namespace without a license (or whose
    # license does not restrict storage) gets the free tier.
    def storage_quota_bytes
      license = current_license
      return FREE_STORAGE_QUOTA_BYTES unless license&.restricted?(:storage_bytes)

      license.restrictions[:storage_bytes]
    end

    def storage_available_bytes
      [storage_quota_bytes - storage_used_bytes, 0].max
    end
  end
end
