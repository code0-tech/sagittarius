# frozen_string_literal: true

module StorageObjects
  # Authorizes an upload and reserves it as a pending StorageObject. The file name, folder, content type,
  # expiry, origin, conflict strategy and execution identifier are fixed here; CompleteUploadService later
  # fills in the bytes and settles the final name.
  #
  # Files are project-scoped (like flows). Users upload as `user_upload`, runtimes (authenticated through
  # the gRPC handler) as `execution_output`, and only into projects they are assigned to.
  #
  # The target folder is `folder`, or the folder at `folder_path` (created like `mkdir -p`), or the project
  # root. The file name may itself be a path like `scans/2026/report.pdf`, resolved against that folder, or
  # against the root when it starts with "/"; missing folders are created on the way.
  #
  # A pending upload does not own its name yet: what happens when the name is taken is decided when it
  # commits, by `conflict_strategy` (rename = `report (1).pdf`, replace, fail). Conflicts that are already
  # certain (fail on a taken name, replace of a folder) are rejected here before any byte is transferred.
  class PrepareUploadService
    attr_reader :current_authentication, :project, :folder, :folder_path, :file_name, :content_type,
                :expires_at, :execution_identifier, :conflict_strategy

    def initialize(current_authentication, project:, file_name:, content_type:, folder: nil, folder_path: nil,
                   expires_at: nil, execution_identifier: nil, conflict_strategy: :rename)
      @current_authentication = current_authentication
      @project = project
      @folder = folder
      @folder_path = folder_path.presence
      @file_name = file_name
      @content_type = content_type
      @expires_at = expires_at
      @execution_identifier = execution_identifier.presence
      @conflict_strategy = conflict_strategy || :rename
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

      if folder.present? && folder.project_id != project.id
        return ServiceResponse.error(message: 'Storage folder not found', error_code: :storage_folder_not_found)
      end

      if expires_at.present? && !expires_at.future?
        return ServiceResponse.error(message: 'Expiry must be in the future', error_code: :expires_at_in_past)
      end

      target_folder, name = resolve_target
      return target_folder if target_folder.is_a?(ServiceResponse)

      conflict = early_conflict(target_folder, name)
      return conflict if conflict

      storage_object = build_storage_object(target_folder, name)
      unless storage_object.save
        return ServiceResponse.error(message: 'Storage object is invalid',
                                     error_code: :invalid_storage_object, details: storage_object.errors)
      end

      ServiceResponse.success(message: 'Upload prepared', payload: storage_object)
    end

    private

    # [folder, name] of the upload, creating missing folders, or an error response.
    def resolve_target
      base = folder
      if folder_path
        base_path = StorageEntries::Path.parse(folder_path)
        return invalid_path_response if base_path.nil?

        base = base_path.ensure_folder(project, created_by: current_authentication.user)
        return invalid_path_response if base == :file
      end

      path = StorageEntries::Path.parse(file_name)
      return invalid_path_response if path.nil? || path.root? || path.directory?

      parent = path.parent.ensure_folder(project, created_by: current_authentication.user,
                                                  from: file_name.to_s.start_with?('/') ? nil : base)
      return invalid_path_response if parent == :file

      [parent, path.name]
    end

    def early_conflict(target_folder, name)
      return nil if conflict_strategy.to_sym == :rename

      folder_taken = StorageFolder.exists?(project: project, parent: target_folder, name: name)
      file_taken = StorageObject.status_committed.exists?(project: project, folder: target_folder, file_name: name)

      return StorageEntries::ErrorResponse.name_taken if folder_taken
      return StorageEntries::ErrorResponse.name_taken if file_taken && conflict_strategy.to_sym == :fail

      nil
    end

    def build_storage_object(target_folder, name)
      StorageObject.new(
        project: project,
        folder: target_folder,
        created_by: current_authentication.user,
        file_name: name,
        content_type: content_type.presence || 'application/octet-stream',
        byte_size: 0,
        origin: current_authentication.runtime? ? :execution_output : :user_upload,
        execution_identifier: execution_identifier,
        status: :pending,
        expires_at: expires_at,
        conflict_strategy: conflict_strategy
      )
    end

    def invalid_path_response
      ServiceResponse.error(message: 'The path is not valid or runs through a file',
                            error_code: :invalid_storage_path)
    end
  end
end
