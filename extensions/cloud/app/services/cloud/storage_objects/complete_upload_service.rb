# frozen_string_literal: true

module CLOUD
  module StorageObjects
    # Cloud licenses are per-namespace, so the storage quota enforced on upload completion is the
    # one carried by the namespace's license (see CLOUD::Namespace#storage_available_bytes). The
    # core edition imposes no quota.
    module CompleteUploadService
      include Sagittarius::Override

      protected

      override :enforce_storage_quota
      def enforce_storage_quota(size)
        # Known race: the quota is checked per object and not namespace-wide locked, so concurrent
        # uploads can overshoot it by at most their own sizes. Acceptable, as the quota is a soft
        # limit and uploads are bounded by the per-file maximum.
        return if size <= storage_object.project.namespace.storage_available_bytes

        ServiceResponse.error(message: 'Namespace storage quota exceeded', error_code: :quota_exceeded)
      end
    end
  end
end
