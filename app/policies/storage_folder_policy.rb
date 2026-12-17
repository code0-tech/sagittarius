# frozen_string_literal: true

# Folders are project-scoped like the files in them: access is decided by access to the owning project.
# Folders reuse the file abilities (creating a folder needs create_storage_object, renaming or moving it
# update_storage_object and deleting it, including all contents, delete_storage_object).
class StorageFolderPolicy < BasePolicy
  delegate { subject.project }
end
