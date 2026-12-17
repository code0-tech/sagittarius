# frozen_string_literal: true

module Mutations
  module StorageFolders
    class Update < BaseMutation
      description 'Rename a folder or move it to another parent folder.'

      field :storage_folder, Types::StorageFolderType, null: true, description: 'The updated folder.'

      argument :id, Types::GlobalIdType[::StorageFolder], required: true,
                                                          description: 'GlobalID of the folder to update.'

      argument :name, String, required: false, description: 'New name of the folder.'
      argument :parent_id, Types::GlobalIdType[::StorageFolder], required: false,
                                                                 description: 'New parent folder. Pass null to ' \
                                                                              'move the folder to the root.'

      def resolve(id:, **args)
        folder = SagittariusSchema.object_from_id(id)

        unless folder.is_a?(::StorageFolder)
          return { storage_folder: nil, errors: [create_error(:storage_folder_not_found, 'Invalid folder')] }
        end

        params = args.slice(:name)
        if args.key?(:parent_id)
          params[:parent] = args[:parent_id] && SagittariusSchema.object_from_id(args[:parent_id])
          if args[:parent_id] && !params[:parent].is_a?(::StorageFolder)
            return { storage_folder: nil, errors: [create_error(:storage_folder_not_found, 'Invalid parent folder')] }
          end
        end

        ::StorageFolders::UpdateService.new(current_authentication, folder, **params)
                                       .execute
                                       .to_mutation_response(success_key: :storage_folder)
      end
    end
  end
end
