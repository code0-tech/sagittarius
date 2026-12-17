# frozen_string_literal: true

module StorageFolders
  # Renames a folder and/or moves it to another parent (`parent: nil` moves it to the project root; leaving
  # the key out keeps the parent). Only the folder row changes: the files below keep their ids and blobs.
  class UpdateService
    include Sagittarius::Database::Transactional

    attr_reader :current_authentication, :folder, :params

    def initialize(current_authentication, folder, **params)
      @current_authentication = current_authentication
      @folder = folder
      @params = params.slice(:name, :parent)
    end

    def execute
      # Without read access the folder must look exactly like a non-existent one. A nil folder also
      # falls through here, as an ability check on a nil subject is always denied.
      unless Ability.allowed?(current_authentication, :read_storage_object, folder)
        return ServiceResponse.error(message: 'Storage folder not found', error_code: :storage_folder_not_found)
      end

      unless Ability.allowed?(current_authentication, :update_storage_object, folder)
        return ServiceResponse.error(message: 'Missing permissions', error_code: :missing_permission)
      end

      if params[:parent].present? && params[:parent].project_id != folder.project_id
        return ServiceResponse.error(message: 'Storage folder not found', error_code: :storage_folder_not_found)
      end

      transactional do |t|
        # Serialize reparenting so two concurrent moves cannot create a cycle.
        folder.project.lock! if params.key?(:parent)
        folder.reload
        folder.assign_attributes(params)
        changes = folder.changes.transform_values(&:last)

        unless save
          t.rollback_and_return!(
            StorageEntries::ErrorResponse.for(folder, error_code: :invalid_storage_folder,
                                                      message: 'Storage folder is invalid')
          )
        end

        StorageEntries::Audit.call(
          :storage_folder_updated,
          current_authentication,
          entity: folder,
          details: changes,
          target: folder.project
        )

        ServiceResponse.success(message: 'Folder updated', payload: folder)
      end
    end

    private

    def save
      folder.save
    rescue ActiveRecord::RecordNotUnique
      folder.errors.add(:name, :taken)
      false
    end
  end
end
