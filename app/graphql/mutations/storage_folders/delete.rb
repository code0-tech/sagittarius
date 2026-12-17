# frozen_string_literal: true

module Mutations
  module StorageFolders
    class Delete < BaseMutation
      description 'Delete a folder together with all folders and files inside it.'

      field :storage_folder, Types::StorageFolderType, null: true, description: 'The deleted folder.'

      argument :id, Types::GlobalIdType[::StorageFolder], required: true,
                                                          description: 'GlobalID of the folder to delete.'

      def resolve(id:)
        folder = SagittariusSchema.object_from_id(id)

        unless folder.is_a?(::StorageFolder)
          return { storage_folder: nil, errors: [create_error(:storage_folder_not_found, 'Invalid folder')] }
        end

        ::StorageFolders::DeleteService.new(current_authentication, folder)
                                       .execute
                                       .to_mutation_response(success_key: :storage_folder)
      end
    end
  end
end
