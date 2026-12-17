# frozen_string_literal: true

module StorageObjects
  # Renames a stored file, moves it to another folder and/or changes its expiry. Passing `expires_at: nil`
  # removes the expiry, so the file lives forever again; passing `folder: nil` moves it to the project root
  # (leaving a key out keeps the value). The content and the id of a file never change after its upload.
  class UpdateService
    include Sagittarius::Database::Transactional

    attr_reader :current_authentication, :storage_object, :params

    def initialize(current_authentication, storage_object, **params)
      @current_authentication = current_authentication
      @storage_object = storage_object
      @params = params.slice(:file_name, :expires_at, :folder)
    end

    def execute
      # Without read access the file must look exactly like a non-existent one. A nil storage object also
      # falls through here, as an ability check on a nil subject is always denied.
      unless Ability.allowed?(current_authentication, :read_storage_object, storage_object)
        return ServiceResponse.error(message: 'Storage object not found', error_code: :storage_object_not_found)
      end

      unless Ability.allowed?(current_authentication, :update_storage_object, storage_object)
        return ServiceResponse.error(message: 'Missing permissions', error_code: :missing_permission)
      end

      if params[:folder].present? && params[:folder].project_id != storage_object.project_id
        return ServiceResponse.error(message: 'Storage folder not found', error_code: :storage_folder_not_found)
      end

      # An expiry in the past would hand the file straight to the cleanup job.
      if params[:expires_at].present? && params[:expires_at] <= Time.current
        return ServiceResponse.error(message: 'expires_at must lie in the future', error_code: :expires_at_in_past)
      end

      transactional do |t|
        storage_object.assign_attributes(params)
        changes = storage_object.changes.transform_values(&:last)

        unless save
          t.rollback_and_return!(
            StorageEntries::ErrorResponse.for(storage_object, error_code: :invalid_storage_object,
                                                              message: 'Storage object is invalid')
          )
        end

        StorageEntries::Audit.call(
          :storage_object_updated,
          current_authentication,
          entity: storage_object,
          details: changes,
          target: storage_object.project
        )

        ServiceResponse.success(message: 'Successfully updated', payload: storage_object)
      end
    end

    private

    # A concurrent rename or move to the same name passes validation and only fails on the unique index.
    def save
      storage_object.save
    rescue ActiveRecord::RecordNotUnique
      storage_object.errors.add(:file_name, :taken)
      false
    end
  end
end
