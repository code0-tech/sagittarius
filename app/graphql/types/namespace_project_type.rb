# frozen_string_literal: true

module Types
  class NamespaceProjectType < Types::BaseObject
    include Types::Concerns::HasRuntimeUsageField
    include Types::Concerns::HasAiUsageField

    description 'Represents a namespace project'

    authorize :read_namespace_project

    field :description, String, null: false, description: 'Description of the project'

    field :name, String, null: false, description: 'Name of the project'

    field :slug, String, null: false, description: 'Slug of the project used in URLs to identify flows'

    field :runtime_assignments, Types::NamespaceProjectRuntimeAssignmentType.connection_type,
          null: false,
          description: 'Runtime assignments of this project.'
    field :runtimes, Types::RuntimeType.connection_type, null: false, description: 'Runtimes assigned to this project'

    field :roles, Types::NamespaceRoleType.connection_type, null: false,
                                                            description: 'Roles assigned to this project',
                                                            method: :assigned_roles

    field :namespace, Types::NamespaceType, null: false,
                                            description: 'The namespace where this project belongs to'

    field :primary_runtime, Types::RuntimeType, null: true, description: 'The primary runtime for the project'

    field :flow, Types::FlowType, null: true, description: 'Fetches an flow given by its ID' do
      argument :id, Types::GlobalIdType[::Flow], required: true, description: 'Id of the flow'
    end

    field :flows, Types::FlowType.connection_type, null: true, description: 'Fetches all flows in this project'

    # rubocop:disable GraphQL/ExtractType -- the single and connection lookups of the same resource
    field :storage_object, Types::StorageObjectType, null: true, description: 'Query a stored file by its id' do
      argument :id, Types::GlobalIdType[::StorageObject], required: true,
                                                          description: 'GlobalID of the target storage object'
    end
    field :storage_objects, Types::StorageObjectType.connection_type,
          null: false,
          description: 'Stored files directly in a folder of the project (the project root by default)' do
      argument :folder_id, Types::GlobalIdType[::StorageFolder], required: false,
                                                                 description: 'Folder to list, the root when omitted'
    end

    field :storage_folder, Types::StorageFolderType, null: true, description: 'Query a folder by its id' do
      argument :id, Types::GlobalIdType[::StorageFolder], required: true,
                                                          description: 'GlobalID of the target storage folder'
    end
    field :storage_folders, Types::StorageFolderType.connection_type,
          null: false,
          description: 'Folders directly in a folder of the project (the project root by default)' do
      argument :parent_id, Types::GlobalIdType[::StorageFolder], required: false,
                                                                 description: 'Folder to list, the root when omitted'
      argument :recursive, Boolean, required: false, default_value: false,
                                    description: 'Include all descendant folders'
    end
    # rubocop:enable GraphQL/ExtractType

    expose_abilities %i[
      create_flow
      create_storage_object
      assign_project_runtimes
      delete_namespace_project
      update_namespace_project
    ]

    runtime_usage_field description: 'Execution usage of this project, bucketed by day, week or month'
    ai_usage_field description: 'AI generation usage of this project, bucketed by day, week or month'

    id_field NamespaceProject
    timestamps

    def flow(id:)
      object.flows.find(id.model_id)
    end

    def storage_object(id:)
      object.storage_objects.find_by(id: id.model_id)
    end

    def storage_objects(folder_id: nil)
      object.storage_objects.where(folder_id: folder_id&.model_id).order(:id)
    end

    def storage_folder(id:)
      object.storage_folders.find_by(id: id.model_id)
    end

    def storage_folders(parent_id: nil, recursive: false)
      folders = object.storage_folders.includes(:parent).order(:id)
      return folders.where(parent_id: parent_id&.model_id) unless recursive
      return folders if parent_id.nil?

      parent = folders.find_by(id: parent_id.model_id)
      return folders.none unless parent

      folders.where(id: parent.subtree_ids).where.not(id: parent.id)
    end
  end
end
