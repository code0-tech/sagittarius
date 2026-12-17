# frozen_string_literal: true

module StorageFolders
  # Deletes a folder together with everything below it (like `rm -r`): all subfolders and all files in
  # them. FILE values that still point to one of those files resolve to "not found" afterwards. Without
  # `recursive` only an empty folder is deleted (like `rmdir`).
  class DeleteService
    include Sagittarius::Database::Transactional

    attr_reader :current_authentication, :folder, :recursive, :deleted_files, :deleted_folders

    def initialize(current_authentication, folder, recursive: true)
      @current_authentication = current_authentication
      @folder = folder
      @recursive = recursive
    end

    def execute
      # Without read access the folder must look exactly like a non-existent one. A nil folder also
      # falls through here, as an ability check on a nil subject is always denied.
      unless Ability.allowed?(current_authentication, :read_storage_object, folder)
        return ServiceResponse.error(message: 'Storage folder not found', error_code: :storage_folder_not_found)
      end

      unless Ability.allowed?(current_authentication, :delete_storage_object, folder)
        return ServiceResponse.error(message: 'Missing permissions', error_code: :missing_permission)
      end

      transactional do
        project = folder.project
        path = folder.path
        subtree_ids = folder.subtree_ids
        files = StorageObject.where(folder_id: subtree_ids)

        if !recursive && (subtree_ids.size > 1 || files.exists?)
          next ServiceResponse.error(message: 'The folder is not empty', error_code: :storage_folder_not_empty)
        end

        @deleted_files = files.status_committed.count
        @deleted_folders = subtree_ids.size

        # Destroying the records enqueues the purge of their blobs (has_one_attached :blob defaults to
        # purge_later). The subfolders are removed by the database when the folder row goes.
        files.find_each(&:destroy!)
        folder.destroy!

        StorageEntries::Audit.call(
          :storage_folder_deleted,
          current_authentication,
          entity: folder,
          details: { path: path, deleted_files: deleted_files, deleted_folders: deleted_folders },
          target: project
        )

        ServiceResponse.success(message: 'Folder deleted', payload: folder)
      end
    end
  end
end
