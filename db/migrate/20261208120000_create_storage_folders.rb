# frozen_string_literal: true

class CreateStorageFolders < Code0::ZeroTrack::Database::Migration[1.1]
  def change
    # Folders form a per-project tree like Linux directories. A file keeps its database id (the FILE
    # handle) when it is renamed or moved, as only its folder reference changes; paths are never stored.
    create_table :storage_folders do |t|
      t.references :project, null: false, foreign_key: { to_table: :namespace_projects, on_delete: :cascade },
                             index: false
      # null = directly in the project root. Deleting a folder deletes its subtree.
      t.references :parent, null: true, foreign_key: { to_table: :storage_folders, on_delete: :cascade },
                            index: false
      t.references :created_by, null: true, foreign_key: { to_table: :users, on_delete: :nullify }

      t.string :name, null: false, limit: 255

      t.timestamps_with_timezone
    end

    # One name per folder; NULLS NOT DISTINCT makes the root level (parent_id IS NULL) unique as well.
    add_index :storage_folders, %i[project_id parent_id name], unique: true, nulls_not_distinct: true
    add_index :storage_folders, :parent_id

    # Files deleted together with their folder by the database are swept by StorageObjects::CleanupJob,
    # which purges blobs whose storage object is gone.
    add_reference :storage_objects, :folder, null: true,
                                             foreign_key: { to_table: :storage_folders, on_delete: :cascade },
                                             index: false

    # What happens when the name is taken by the time the upload commits: rename = 0, replace = 1, fail = 2.
    add_column :storage_objects, :conflict_strategy, :integer, null: false, default: 0

    reversible do |dir|
      # File names were not unique before; suffix duplicates so the unique index below can be created.
      dir.up do
        execute <<~SQL.squish
          DO $$
          DECLARE
            duplicate RECORD;
            candidate TEXT;
            suffix TEXT;
            attempt BIGINT;
          BEGIN
            FOR duplicate IN
              SELECT * FROM (
                SELECT id, project_id, file_name,
                       ROW_NUMBER() OVER (PARTITION BY project_id, file_name ORDER BY id) AS position
                FROM storage_objects WHERE status = 1
              ) AS ranked WHERE position > 1 ORDER BY id
            LOOP
              attempt := 0;
              LOOP
                suffix := ' (' || duplicate.id || CASE WHEN attempt = 0 THEN '' ELSE '-' || attempt END || ')';
                candidate := LEFT(duplicate.file_name, 255 - LENGTH(suffix)) || suffix;
                EXIT WHEN NOT EXISTS (
                  SELECT 1 FROM storage_objects WHERE project_id = duplicate.project_id
                    AND status = 1 AND file_name = candidate
                );
                attempt := attempt + 1;
              END LOOP;
              UPDATE storage_objects SET file_name = candidate WHERE id = duplicate.id;
            END LOOP;
          END $$;
        SQL
      end
    end

    # Only committed files own their name: the name of a pending upload is resolved when it commits (see
    # StorageObjects::CompleteUploadService), so a pending upload never blocks or replaces anything early.
    add_index :storage_objects, %i[project_id folder_id file_name],
              unique: true, nulls_not_distinct: true, where: 'status = 1',
              name: 'index_storage_objects_on_folder_and_file_name'
    add_index :storage_objects, :folder_id
  end
end
