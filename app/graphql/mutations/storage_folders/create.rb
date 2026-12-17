# frozen_string_literal: true

module Mutations
  module StorageFolders
    class Create < BaseMutation
      description 'Create a folder in the file tree of a project.'

      field :storage_folder, Types::StorageFolderType, null: true, description: 'The created folder.'

      argument :name, String, required: true, description: 'Name of the folder.'
      argument :parent_id, Types::GlobalIdType[::StorageFolder], required: false,
                                                                 description: 'Parent folder, the root when omitted.'
      argument :project_id, Types::GlobalIdType[::NamespaceProject], required: true,
                                                                     description: 'Project to create the folder in.'

      def resolve(project_id:, name:, parent_id: nil)
        project = SagittariusSchema.object_from_id(project_id)

        unless project.is_a?(::NamespaceProject)
          return { storage_folder: nil, errors: [create_error(:project_not_found, 'Invalid project')] }
        end

        parent = nil
        if parent_id.present?
          parent = SagittariusSchema.object_from_id(parent_id)
          unless parent.is_a?(::StorageFolder)
            return { storage_folder: nil, errors: [create_error(:storage_folder_not_found, 'Invalid folder')] }
          end
        end

        ::StorageFolders::CreateService.new(current_authentication, project: project, parent: parent, name: name)
                                       .execute
                                       .to_mutation_response(success_key: :storage_folder)
      end
    end
  end
end
