# frozen_string_literal: true

module StorageEntries
  # Picks free names in a folder of a project's file tree.
  module Naming
    module_function

    # `name`, or the first free `base (n).ext` when a file or folder of that name already exists.
    def available_name(project_id:, folder_id:, name:)
      return name unless StorageEntryName.taken?(project_id: project_id, folder_id: folder_id, name: name)

      extension = File.extname(name)
      # Leave room for the suffix even when almost the whole name is an extension.
      extension = '' if extension.length > StorageEntryName::MAX_LENGTH - 16
      base = name.delete_suffix(extension)

      (1..).each do |n|
        suffix = " (#{n})#{extension}"
        candidate = "#{base.first(StorageEntryName::MAX_LENGTH - suffix.length)}#{suffix}"
        StorageEntryName.lock_name(project_id: project_id, folder_id: folder_id, name: candidate)
        return candidate unless StorageEntryName.taken?(project_id: project_id, folder_id: folder_id, name: candidate)
      end
    end
  end
end
