# frozen_string_literal: true

module StorageFolders
  # Creates a folder in a project's file tree, inside `parent` or (nil) in the project root.
  class CreateService
    include Sagittarius::Database::Transactional

    attr_reader :current_authentication, :project, :parent, :name

    def initialize(current_authentication, project:, name:, parent: nil)
      @current_authentication = current_authentication
      @project = project
      @parent = parent
      @name = name
    end

    def execute
      # Without read access the project must look exactly like a non-existent one. A nil project also
      # falls through here, as an ability check on a nil subject is always denied.
      unless Ability.allowed?(current_authentication, :read_storage_object, project)
        return ServiceResponse.error(message: 'Project not found', error_code: :project_not_found)
      end

      unless Ability.allowed?(current_authentication, :create_storage_object, project)
        return ServiceResponse.error(message: 'Missing permissions', error_code: :missing_permission)
      end

      if parent.present? && parent.project_id != project.id
        return ServiceResponse.error(message: 'Storage folder not found', error_code: :storage_folder_not_found)
      end

      transactional do |t|
        folder = StorageFolder.new(project: project, parent: parent, name: name,
                                   created_by: current_authentication.user)

        unless save(folder)
          t.rollback_and_return!(
            StorageEntries::ErrorResponse.for(folder, error_code: :invalid_storage_folder,
                                                      message: 'Storage folder is invalid')
          )
        end

        StorageEntries::Audit.call(
          :storage_folder_created,
          current_authentication,
          entity: folder,
          details: { name: folder.name, parent_id: folder.parent_id },
          target: project
        )

        ServiceResponse.success(message: 'Folder created', payload: folder)
      end
    end

    private

    # A concurrent create of the same name passes validation and only fails on the unique index.
    def save(folder)
      folder.save
    rescue ActiveRecord::RecordNotUnique
      folder.errors.add(:name, :taken)
      false
    end
  end
end
