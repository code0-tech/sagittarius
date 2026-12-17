# frozen_string_literal: true

module StorageObjects
  # Moves and/or renames a file by path, like `mv`: a destination that is an existing folder (or ends with
  # "/") moves the file into it keeping its name, any other destination is the new full path. Missing
  # folders are created. The id of the file, and so every FILE value pointing to it, stays the same.
  #
  # When the destination name is taken by another file, `conflict_strategy` decides: fail (default),
  # rename (`report (1).pdf`) or replace (the other file is deleted). A folder is never replaced.
  class MoveService
    include Sagittarius::Database::Transactional

    attr_reader :current_authentication, :storage_object, :destination_path, :conflict_strategy

    def initialize(current_authentication, storage_object, destination_path:, conflict_strategy: :fail)
      @current_authentication = current_authentication
      @storage_object = storage_object
      @destination_path = destination_path
      @conflict_strategy = (conflict_strategy || :fail).to_sym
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

      path = StorageEntries::Path.parse(destination_path)
      return invalid_path_response if path.nil?

      transactional do |t|
        folder, name = resolve_destination(path)
        t.rollback_and_return!(invalid_path_response) if folder == :file

        name = settle_conflict(folder, name)
        t.rollback_and_return!(name) if name.is_a?(ServiceResponse)

        response = UpdateService.new(current_authentication, storage_object, folder: folder, file_name: name)
                                .execute
        t.rollback_and_return!(response) if response.error?

        response
      end
    end

    private

    def project
      storage_object.project
    end

    def resolve_destination(path)
      created_by = current_authentication.user
      return [path.ensure_folder(project, created_by: created_by), storage_object.file_name] if path.root?

      entry = path.find_entry(project)
      return [entry, storage_object.file_name] if entry.is_a?(StorageFolder)
      return [path.ensure_folder(project, created_by: created_by), storage_object.file_name] if path.directory?

      [path.parent.ensure_folder(project, created_by: created_by), path.name]
    end

    # The name to move to, or an error response.
    def settle_conflict(folder, name)
      if StorageFolder.exists?(project: project, parent: folder, name: name)
        return conflict_strategy == :rename ? available_name(folder, name) : StorageEntries::ErrorResponse.name_taken
      end

      existing = StorageObject.status_committed.where.not(id: storage_object.id)
                              .find_by(project: project, folder: folder, file_name: name)
      return name if existing.nil?

      case conflict_strategy
      when :rename then available_name(folder, name)
      when :replace
        existing.destroy!
        name
      else StorageEntries::ErrorResponse.name_taken
      end
    end

    def available_name(folder, name)
      StorageEntries::Naming.available_name(project_id: project.id, folder_id: folder&.id, name: name)
    end

    def invalid_path_response
      ServiceResponse.error(message: 'The path is not valid or runs through a file',
                            error_code: :invalid_storage_path)
    end
  end
end
