# frozen_string_literal: true

module Mutations
  module StorageObjects
    class Update < BaseMutation
      description 'Rename a stored file, move it to another folder or change its expiry.'

      field :storage_object, Types::StorageObjectType, null: true, description: 'The updated storage object.'

      argument :id, Types::GlobalIdType[::StorageObject], required: true,
                                                          description: 'GlobalID of the storage object to update.'

      argument :expires_at, Types::TimeType, required: false,
                                             description: 'New expiry of the file. Pass null to keep it forever.'
      argument :file_name, String, required: false, description: 'New file name.'
      argument :folder_id, Types::GlobalIdType[::StorageFolder], required: false,
                                                                 description: 'Folder to move the file to. Pass ' \
                                                                              'null to move it to the root.'

      def resolve(id:, **args)
        storage_object = SagittariusSchema.object_from_id(id)

        unless storage_object.is_a?(::StorageObject)
          return { storage_object: nil, errors: [create_error(:storage_object_not_found, 'Invalid storage object')] }
        end

        params = args.slice(:file_name, :expires_at)
        if args.key?(:folder_id)
          params[:folder] = args[:folder_id] && SagittariusSchema.object_from_id(args[:folder_id])
          if args[:folder_id] && !params[:folder].is_a?(::StorageFolder)
            return { storage_object: nil, errors: [create_error(:storage_folder_not_found, 'Invalid folder')] }
          end
        end

        ::StorageObjects::UpdateService.new(current_authentication, storage_object, **params)
                                       .execute
                                       .to_mutation_response(success_key: :storage_object)
      end
    end
  end
end
