# frozen_string_literal: true

module StorageObjects
  # Receives the bytes for a pending StorageObject, enforces the namespace size/quota limits and commits
  # it. The upload is authorized by the signed token that was issued for the object, so no further
  # authentication happens here. The object is locked and must still be pending, which makes an upload
  # URL single-use even under concurrent requests.
  class CompleteUploadService
    include Sagittarius::Database::Transactional

    attr_reader :storage_object, :io

    def initialize(storage_object, io:)
      @storage_object = storage_object
      @io = io
    end

    def execute
      transactional do |t|
        storage_object.with_lock do
          next not_found_response unless storage_object.status_pending?

          size = io.size
          if size > max_file_size_bytes
            next ServiceResponse.error(message: 'File exceeds the maximum allowed size',
                                       error_code: :file_too_large)
          end

          quota_error = enforce_storage_quota(size)
          next quota_error if quota_error

          commit(size, t)
        end
      end
    end

    protected

    # The core edition imposes no namespace storage quota; the cloud extension enforces the
    # per-license quota (see CLOUD::StorageObjects::CompleteUploadService).
    def enforce_storage_quota(_size)
      nil
    end

    private

    def max_file_size_bytes
      ApplicationSetting.current[:storage_max_file_size_bytes]
    end

    def commit(size, transaction)
      storage_object.assign_attributes(status: :committed, byte_size: size, checksum: compute_checksum)

      conflict = settle_name
      transaction.rollback_and_return!(conflict) if conflict

      unless save_committed
        transaction.rollback_and_return!(
          StorageEntries::ErrorResponse.for(storage_object, error_code: :invalid_storage_object,
                                                            message: 'Storage object is invalid')
        )
      end

      # The blob carries the name and type fixed when the upload was prepared, never request headers.
      storage_object.blob.attach(io: io, filename: storage_object.file_name,
                                 content_type: storage_object.content_type, identify: false)

      audit(size)

      ServiceResponse.success(message: 'Successfully stored', payload: storage_object)
    end

    # A pending upload does not own its name; settle it now according to the conflict strategy chosen when
    # the upload was prepared. Returns an error response, or nil when the name is settled.
    def settle_name
      StorageEntryName.lock_name(project_id: storage_object.project_id, folder_id: storage_object.folder_id,
                                 name: storage_object.file_name)
      folder_taken = StorageFolder.exists?(project_id: storage_object.project_id,
                                           parent_id: storage_object.folder_id, name: storage_object.file_name)
      existing = StorageObject.status_committed.find_by(project_id: storage_object.project_id,
                                                        folder_id: storage_object.folder_id,
                                                        file_name: storage_object.file_name)
      return nil unless folder_taken || existing

      if storage_object.on_conflict_rename?
        storage_object.file_name = available_name
        return nil
      end

      # A folder is never replaced by a file.
      return StorageEntries::ErrorResponse.name_taken if folder_taken || storage_object.on_conflict_fail?

      # Replace: the existing file goes away (its blob is purged later), references to it stop resolving.
      @replaced = existing
      existing.destroy!
      nil
    end

    # A concurrent commit of the same name passes the checks above and only fails on the unique index; a
    # renaming upload then takes the next free name.
    def save_committed
      3.times do
        return StorageObject.transaction(requires_new: true) { storage_object.save }
      rescue ActiveRecord::RecordNotUnique
        break unless storage_object.on_conflict_rename?

        storage_object.file_name = available_name
      end

      storage_object.errors.add(:file_name, :taken)
      false
    end

    def available_name
      StorageEntries::Naming.available_name(project_id: storage_object.project_id,
                                            folder_id: storage_object.folder_id, name: storage_object.file_name)
    end

    def not_found_response
      ServiceResponse.error(message: 'Storage object not found', error_code: :storage_object_not_found)
    end

    # Runtime uploads have no user to attribute an audit event to (an event needs an author), so only
    # user uploads are audited.
    def audit(size)
      return if storage_object.created_by.nil?

      AuditService.audit(
        :storage_object_created,
        author_id: storage_object.created_by.id,
        entity: storage_object,
        details: { file_name: storage_object.file_name, byte_size: size, replaced_id: @replaced&.id }.compact,
        target: storage_object.project
      )
    end

    # Hash the upload ourselves so the stored checksum is content-addressable
    # (sha256) rather than ActiveStorage's internal MD5.
    def compute_checksum
      digest = Digest::SHA256.new
      io.rewind
      while (chunk = io.read(1.megabyte))
        digest.update(chunk)
      end
      io.rewind
      "sha256:#{digest.hexdigest}"
    end
  end
end

StorageObjects::CompleteUploadService.prepend_extensions
