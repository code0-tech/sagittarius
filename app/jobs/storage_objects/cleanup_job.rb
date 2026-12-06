# frozen_string_literal: true

module StorageObjects
  # Reaps storage objects that should no longer exist:
  #   * pending uploads that were never finalized within StorageObject::PENDING_TTL
  #   * committed objects whose expires_at has passed
  # Destroying the record purges its blob (has_one_attached :blob defaults to purge_later), so
  # storage does not grow unbounded. It also sweeps blobs orphaned by a cascading project or
  # namespace deletion, which removes the storage_objects rows in the database without running the
  # delete services.
  class CleanupJob < ApplicationJob
    def perform
      StorageObject.stale_pending.find_each(&:destroy!)
      StorageObject.expired.find_each(&:destroy!)

      purge_orphaned_blobs
    end

    private

    # A namespace or project deletion cascades to the storage_objects rows in the database and never
    # runs the delete services, leaving the ActiveStorage blobs behind. Purge any attachment whose
    # storage object is already gone.
    def purge_orphaned_blobs
      ActiveStorage::Attachment
        .where(record_type: 'StorageObject', name: 'blob')
        .where.not(record_id: StorageObject.select(:id))
        .find_each(&:purge)
    end
  end
end
