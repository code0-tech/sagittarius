# frozen_string_literal: true

# A folder of a project's file tree, modelled after Linux directories: a folder is an entry with a name
# inside its parent (nil = project root), and files and folders share one name space per folder. Paths
# are derived from the parent chain and never stored, so renaming or moving a folder is a single row
# update and never touches the files or their blobs.
class StorageFolder < ApplicationRecord
  include StorageEntryName

  belongs_to :project, class_name: 'NamespaceProject', inverse_of: :storage_folders
  belongs_to :parent, class_name: 'StorageFolder', optional: true, inverse_of: :children
  belongs_to :created_by, class_name: 'User', optional: true, inverse_of: :storage_folders

  # Subfolders and files are removed by the database (on_delete: cascade) when a folder is deleted; the
  # blobs of the files are purged by StorageFolders::DeleteService (or swept by StorageObjects::CleanupJob).
  has_many :children, class_name: 'StorageFolder', foreign_key: :parent_id, inverse_of: :parent
  has_many :storage_objects, foreign_key: :folder_id, inverse_of: :folder

  storage_entry_name :name, folder: :parent_id
  validate :parent_in_same_project
  validate :parent_not_in_own_subtree

  scope :in_folder, ->(folder) { where(parent_id: folder&.id) }

  delegate :namespace, to: :project

  # Ids of this folder and all folders below it.
  def subtree_ids
    self.class.subtree_ids(id)
  end

  # The folders from the project root down to (excluding) this one.
  def ancestors
    ids = self.class.connection.select_values(self.class.sanitize_sql([<<~SQL.squish, parent_id]))
      WITH RECURSIVE chain(id, parent_id, depth) AS (
        SELECT id, parent_id, 0 FROM storage_folders WHERE id = ?
        UNION ALL
        SELECT f.id, f.parent_id, chain.depth + 1 FROM storage_folders f JOIN chain ON f.id = chain.parent_id
      )
      SELECT id FROM chain ORDER BY depth DESC
    SQL
    folders = self.class.where(id: ids).index_by(&:id)
    ids.map { |id| folders[id] }
  end

  # Absolute path within the project, e.g. "/exports/2026".
  def path
    "/#{(ancestors + [self]).map(&:name).join('/')}"
  end

  # `path` can be handed in to avoid the lookup, see `path_map`.
  def to_grpc(path: self.path)
    Tucana::Shared::FolderMetadata.new(id: id, name: name, path: path)
  end

  # Paths of all folders of a project by id, built from one query (for listings).
  def self.path_map(project_id)
    rows = where(project_id: project_id).pluck(:id, :parent_id, :name).to_h { |id, parent, name| [id, [parent, name]] }
    paths = {}
    resolve = lambda do |id|
      paths[id] ||= begin
        parent_id, name = rows.fetch(id)
        parent_id.nil? ? "/#{name}" : "#{resolve.call(parent_id)}/#{name}"
      end
    end
    rows.each_key { |id| resolve.call(id) }
    paths
  end

  def self.subtree_ids(*root_ids)
    connection.select_values(sanitize_sql([<<~SQL.squish, root_ids.flatten]))
      WITH RECURSIVE subtree(id) AS (
        SELECT id FROM storage_folders WHERE id IN (?)
        UNION ALL
        SELECT f.id FROM storage_folders f JOIN subtree ON f.parent_id = subtree.id
      )
      SELECT id FROM subtree
    SQL
  end

  private

  def parent_in_same_project
    return if parent.nil? || parent.project_id == project_id

    errors.add(:parent, :invalid)
  end

  # Moving a folder into itself or one of its own subfolders would detach that subtree from the root.
  def parent_not_in_own_subtree
    return if new_record? || parent_id.nil? || !parent_id_changed?
    return unless subtree_ids.include?(parent_id)

    errors.add(:parent, :inclusion, message: 'must not be the folder itself or one of its subfolders')
  end
end
