# frozen_string_literal: true

# Shared naming rules of the entries in a project's file tree (StorageFolder and StorageObject), following
# Linux: a name is a single path segment (no "/", not "." or ".."), and files and folders share one name
# space per folder, so no two entries of the same folder carry the same name.
#
# Separate unique indexes cannot prevent a concurrent file and folder taking the same name. Both
# writers acquire the same transaction-scoped lock before checking the two tables.
#
# Only committed files own their name: a pending upload resolves its final name when it commits (see
# StorageObjects::CompleteUploadService), so pending files are neither checked nor counted.
module StorageEntryName
  extend ActiveSupport::Concern

  MAX_LENGTH = 255
  RESERVED_NAMES = %w[. ..].freeze

  # Whether the string is usable as a single path segment.
  def self.valid?(name)
    name.is_a?(String) && name.present? && name.length <= MAX_LENGTH && name.exclude?('/') &&
      name.exclude?("\0") && RESERVED_NAMES.exclude?(name)
  end

  def self.lock_name(project_id:, folder_id:, name:)
    key = Digest::SHA256.digest("storage-entry:#{project_id}:#{folder_id}:#{name}").unpack1('q>')
    ApplicationRecord.connection_pool.with_connection do |connection|
      connection.execute("SELECT pg_advisory_xact_lock(#{key})") if connection.transaction_open?
    end
  end

  # Whether any file or folder in the given folder (nil = project root) is called `name`, apart from
  # `except` (the entry being renamed or moved).
  def self.taken?(project_id:, folder_id:, name:, except: nil)
    folders = StorageFolder.where(project_id: project_id, parent_id: folder_id, name: name)
    files = StorageObject.status_committed.where(project_id: project_id, folder_id: folder_id, file_name: name)

    folders = folders.where.not(id: except.id) if except.is_a?(StorageFolder) && except.persisted?
    files = files.where.not(id: except.id) if except.is_a?(StorageObject) && except.persisted?

    folders.exists? || files.exists?
  end

  class_methods do
    # Declares which attributes hold the entry's name and its folder id.
    def storage_entry_name(name_attribute, folder:)
      validate do
        name = public_send(name_attribute)

        unless StorageEntryName.valid?(name)
          errors.add(name_attribute, :invalid, message: 'must be a single path segment (no "/", not "." or "..")')
          next
        end
        next if is_a?(StorageObject) && status_pending?

        key = { project_id: project_id, folder_id: public_send(folder), name: name }
        StorageEntryName.lock_name(**key)
        errors.add(name_attribute, :taken) if StorageEntryName.taken?(**key, except: self)
      end
    end
  end
end
