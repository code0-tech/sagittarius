# frozen_string_literal: true

module StorageFolders
  # Moves and/or renames a folder by path, like `mv`: a destination that is an existing folder (or ends
  # with "/") moves the folder into it keeping its name, any other destination is the new full path.
  # Missing parent folders are created. Everything inside keeps its ids. A taken name is an error.
  class MoveService
    include Sagittarius::Database::Transactional

    attr_reader :current_authentication, :folder, :destination_path

    def initialize(current_authentication, folder, destination_path:)
      @current_authentication = current_authentication
      @folder = folder
      @destination_path = destination_path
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

      path = StorageEntries::Path.parse(destination_path)
      return invalid_path_response if path.nil?

      transactional do |t|
        parent, name = resolve_destination(path)
        t.rollback_and_return!(invalid_path_response) if parent == :file

        response = UpdateService.new(current_authentication, folder, parent: parent, name: name).execute
        t.rollback_and_return!(response) if response.error?

        response
      end
    end

    private

    def resolve_destination(path)
      project = folder.project
      created_by = current_authentication.user
      return [nil, folder.name] if path.root?

      entry = path.find_entry(project)
      return [entry, folder.name] if entry.is_a?(StorageFolder) && entry != folder
      return [path.ensure_folder(project, created_by: created_by), folder.name] if path.directory?

      [path.parent.ensure_folder(project, created_by: created_by), path.name]
    end

    def invalid_path_response
      ServiceResponse.error(message: 'The path is not valid or runs through a file',
                            error_code: :invalid_storage_path)
    end
  end
end
