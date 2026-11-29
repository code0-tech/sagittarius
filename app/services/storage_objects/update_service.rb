# frozen_string_literal: true

module StorageObjects
  # Renames a stored file and/or changes its expiry. Passing `expires_at: nil` removes the expiry, so the
  # file lives forever again. The content of a file never changes after its upload.
  class UpdateService
    include Sagittarius::Database::Transactional

    attr_reader :current_authentication, :storage_object, :params

    def initialize(current_authentication, storage_object, **params)
      @current_authentication = current_authentication
      @storage_object = storage_object
      @params = params.slice(:file_name, :expires_at)
    end

    def execute
      if storage_object.nil?
        return ServiceResponse.error(message: 'Storage object not found', error_code: :storage_object_not_found)
      end

      # Without read access the file must look exactly like a non-existent one.
      unless Ability.allowed?(current_authentication, :read_storage_object, storage_object)
        return ServiceResponse.error(message: 'Storage object not found', error_code: :storage_object_not_found)
      end

      unless Ability.allowed?(current_authentication, :update_storage_object, storage_object)
        return ServiceResponse.error(message: 'Missing permissions', error_code: :missing_permission)
      end

      # An expiry in the past would hand the file straight to the cleanup job.
      if params[:expires_at].present? && params[:expires_at] <= Time.current
        return ServiceResponse.error(message: 'expires_at must lie in the future', error_code: :expires_at_in_past)
      end

      transactional do |t|
        storage_object.assign_attributes(params)

        unless storage_object.save
          t.rollback_and_return! ServiceResponse.error(
            message: 'Storage object is invalid',
            error_code: :invalid_storage_object,
            details: storage_object.errors
          )
        end

        AuditService.audit(
          :storage_object_updated,
          author_id: current_authentication.user.id,
          entity: storage_object,
          details: params,
          target: storage_object.project
        )

        ServiceResponse.success(message: 'Successfully updated', payload: storage_object)
      end
    end
  end
end
