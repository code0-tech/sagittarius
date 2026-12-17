# frozen_string_literal: true

module StorageFolders
  # Lists a folder of a project's file tree (nil = the root): its files, paged by id, and its subfolders,
  # or with `recursive` everything below it. `pattern` is a glob on file names (`*`, `?`, `[abc]`, `[!abc]`).
  #
  # The payload is `{ files:, folders:, next_cursor:, paths: }`, where `paths` maps folder ids to their
  # paths (to build file paths without further queries). Folders are only part of the first page.
  class ListService
    DEFAULT_LIMIT = 100
    MAX_LIMIT = 1000

    attr_reader :current_authentication, :project, :folder, :recursive, :pattern, :limit, :cursor

    def initialize(current_authentication, project:, folder: nil, recursive: false, pattern: nil, limit: nil,
                   cursor: nil)
      @current_authentication = current_authentication
      @project = project
      @folder = folder
      @recursive = recursive
      @pattern = pattern.presence
      @limit = limit.to_i.positive? ? [limit.to_i, MAX_LIMIT].min : DEFAULT_LIMIT
      @cursor = cursor.presence
    end

    def execute
      # Without read access the project must look exactly like a non-existent one. A nil project also
      # falls through here, as an ability check on a nil subject is always denied.
      unless Ability.allowed?(current_authentication, :read_storage_object, project)
        return ServiceResponse.error(message: 'Project not found', error_code: :project_not_found)
      end

      after_id = decode_cursor
      return ServiceResponse.error(message: 'Invalid cursor', error_code: :invalid_cursor) if after_id == :invalid

      folder_ids = listed_folder_ids
      files = file_scope(folder_ids).where(id: (after_id + 1)..).order(:id).limit(limit + 1).to_a
      next_cursor = encode_cursor(files[limit - 1].id) if files.size > limit

      paths = StorageFolder.path_map(project.id)
      folders = after_id.zero? ? subfolders(folder_ids).sort_by { |subfolder| paths[subfolder.id] } : []

      ServiceResponse.success(
        message: 'Folder listed',
        payload: { files: files.first(limit), folders: folders, next_cursor: next_cursor, paths: paths }
      )
    end

    private

    # Ids of the folders whose files are listed; nil stands for the root.
    def listed_folder_ids
      return [folder&.id] unless recursive
      return [nil] + project.storage_folders.pluck(:id) if folder.nil?

      folder.subtree_ids
    end

    def file_scope(folder_ids)
      scope = project.storage_objects.status_committed.where(folder_id: folder_ids)
      scope = scope.where('expires_at IS NULL OR expires_at > ?', Time.current)
      scope = scope.where('file_name ~ ?', StorageEntries::Glob.to_regex(pattern)) if pattern
      scope
    end

    def subfolders(folder_ids)
      scope = recursive ? project.storage_folders.where(id: folder_ids.compact) : project.storage_folders
      scope = scope.where(parent_id: folder&.id) unless recursive
      scope = scope.where.not(id: folder.id) if folder
      scope.to_a
    end

    def decode_cursor
      return 0 if cursor.nil?

      id = Integer(Base64.urlsafe_decode64(cursor).delete_prefix('id:'), 10)
      id.positive? ? id : :invalid
    rescue ArgumentError
      :invalid
    end

    def encode_cursor(id)
      Base64.urlsafe_encode64("id:#{id}", padding: false)
    end
  end
end
