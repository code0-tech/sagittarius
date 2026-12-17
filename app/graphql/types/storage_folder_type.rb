# frozen_string_literal: true

module Types
  class StorageFolderType < Types::BaseObject
    description 'A folder of a project file tree'

    authorize :read_storage_object

    field :name, String, null: false, description: 'Name of the folder'
    field :path, String, null: false, description: 'Absolute path of the folder within the project, e.g. /a/b'
    field :project, Types::NamespaceProjectType, null: false, description: 'The project that owns the folder'

    field :parent, Types::StorageFolderType, null: true,
                                             description: 'The folder containing this folder, null in the root'

    field :ancestors, [Types::StorageFolderType], null: false,
                                                  description: 'The folders from the root down to this folder ' \
                                                               '(excluding it)'

    # rubocop:disable GraphQL/ExtractType -- the contents of the folder, like on NamespaceProject
    field :storage_folders, Types::StorageFolderType.connection_type, null: false,
                                                                      method: :children,
                                                                      description: 'Direct subfolders'

    field :storage_objects, Types::StorageObjectType.connection_type, null: false,
                                                                      description: 'Files directly in this folder'
    # rubocop:enable GraphQL/ExtractType

    expose_abilities %i[create_storage_object delete_storage_object update_storage_object]

    id_field StorageFolder
    timestamps
  end
end
